'use strict';
const vscode = require('vscode');
const fs = require('fs');
const path = require('path');
const project = require('./project');

const COMMAND = 'visualstorm.setUpProject';
const DONE = 'configured';
const NEVER = 'neverAsk';
let running = false;

// Set up by this extension, or by hand in the project's own settings.
function isConfigured(context) {
    if (context.workspaceState.get(DONE)) return true;
    const config = vscode.workspace.getConfiguration();
    return ['laravel-pint.dockerContainerName', 'phpstan.dockerContainerName', 'Laravel.phpCommand'].some((key) => {
        const value = config.inspect(key);
        return value && (value.workspaceValue !== undefined || value.workspaceFolderValue !== undefined);
    });
}

async function choose(containers, tool) {
    const suitable = containers.filter((container) => container[tool]);
    if (suitable.length < 2) return suitable[0];
    const picked = await vscode.window.showQuickPick(
        suitable.map((container) => ({ label: container.name, description: container.path, container })),
        { title: `Which container runs ${tool === 'php' ? 'PHP' : 'Node'}?`, ignoreFocusOut: true },
    );
    if (!picked) throw new vscode.CancellationError();
    return picked.container;
}

// Offers to start the containers and waits for them.
async function startContainers(root) {
    const compose = project.findCompose(root);
    if (!compose) {
        vscode.window.showWarningMessage('No running container has this project mounted, and there is no compose file in the project or in .dev.');
        return [];
    }
    const start = 'Start containers';
    const answer = await vscode.window.showInformationMessage(`The project's containers are not running. Start them from ${compose}?`, start);
    if (answer !== start) return [];
    const terminal = vscode.window.createTerminal({ name: 'containers', cwd: root });
    terminal.show();
    terminal.sendText(`docker compose -f ${compose} up -d`);
    return vscode.window.withProgress(
        { location: vscode.ProgressLocation.Notification, title: 'Waiting for the containers…', cancellable: true },
        async (_progress, token) => {
            while (!token.isCancellationRequested) {
                await new Promise((resolve) => setTimeout(resolve, 3000));
                const containers = await project.findContainers(root);
                if (containers.some((container) => container.php || container.node)) return containers;
            }
            return [];
        },
    );
}

async function setUp(context, root) {
    let containers = await project.findContainers(root);
    if (!containers.some((container) => container.php || container.node)) containers = await startContainers(root);

    const has = (file) => fs.existsSync(path.join(root, file));
    const php = has('composer.json') ? await choose(containers, 'php') : undefined;
    const node = has('package.json') ? (php && php.node ? php : await choose(containers, 'node')) : undefined;
    if (!php && !node) return false;

    if (await project.isTracked(root, '.vscode/settings.json')) {
        const proceed = 'Change it';
        const answer = await vscode.window.showWarningMessage(
            '.vscode/settings.json is committed to this repository, so the change will be visible in git.', { modal: true }, proceed);
        if (answer !== proceed) return false;
    }
    await project.hideFromGit(root, ['.vscode/settings.json', '.vscode/tasks.json', project.LOCAL_PHPSTAN]);

    const phpstan = php && project.phpstanConfig(root);
    if (phpstan && phpstan.content) {
        fs.mkdirSync(path.join(root, '.vscode'), { recursive: true });
        fs.writeFileSync(path.join(root, phpstan.file), phpstan.content);
    }

    const config = vscode.workspace.getConfiguration();
    const skipped = [];
    for (const [key, value] of Object.entries(project.buildSettings(root, php, node))) {
        let next = value;
        if (key.startsWith('terminal.')) next = { ...config.inspect(key)?.workspaceValue, ...value };
        try {
            await config.update(key, next, vscode.ConfigurationTarget.Workspace);
        } catch {
            skipped.push(key); // the extension this setting belongs to is not installed
        }
    }

    const tasksFile = path.join(root, '.vscode', 'tasks.json');
    const tasks = project.buildTasks(root, php, node);
    if (tasks.length && !fs.existsSync(tasksFile)) {
        fs.mkdirSync(path.dirname(tasksFile), { recursive: true });
        fs.writeFileSync(tasksFile, JSON.stringify({ version: '2.0.0', tasks }, null, 2) + '\n');
    }
    await context.workspaceState.update(DONE, true);

    const parts = [php && `PHP in ${php.name} (${php.path})`, node && `Node in ${node.name} (${node.path})`].filter(Boolean);
    const larastan = phpstan && phpstan.larastan
        ? ` PHPStan runs with Larastan${phpstan.content ? ', connected for the editor only' : ''}.` : '';
    const missing = skipped.length ? ` Skipped, extension not installed: ${skipped.join(', ')}.` : '';
    const reload = 'Reload window';
    vscode.window.showInformationMessage(`Project set up: ${parts.join(', ')}.${larastan}${missing}`, reload).then((answer) => {
        if (answer === reload) vscode.commands.executeCommand('workbench.action.reloadWindow');
    });
    return true;
}

function activate(context) {
    const button = vscode.window.createStatusBarItem('visualstorm.setUp', vscode.StatusBarAlignment.Left, 99999);
    button.name = 'VisualStorm: set up project';
    button.text = '$(wand) Set up project';
    button.tooltip = 'Find the project\'s containers and set up Pint, PHPStan, Laravel and terminals';
    button.command = COMMAND;

    const command = vscode.commands.registerCommand(COMMAND, async () => {
        const folders = vscode.workspace.workspaceFolders || [];
        if (folders.length !== 1 || folders[0].uri.scheme !== 'file') {
            vscode.window.showWarningMessage('Open one project folder first. For several folders use the workspace template from the visualstorm repository.');
            return;
        }
        if (running) return;
        running = true;
        try {
            if (await setUp(context, folders[0].uri.fsPath)) button.hide();
        } catch (error) {
            if (!(error instanceof vscode.CancellationError)) vscode.window.showErrorMessage(`Project setup failed: ${error.message}`);
        } finally {
            running = false;
        }
    });
    context.subscriptions.push(button, command);

    const folders = vscode.workspace.workspaceFolders || [];
    if (folders.length !== 1 || folders[0].uri.scheme !== 'file') return;
    if (!project.isCandidate(folders[0].uri.fsPath) || isConfigured(context)) return;
    button.show();
    if (context.workspaceState.get(NEVER)) return;
    const yes = 'Set up';
    const never = 'Don\'t ask again';
    vscode.window.showInformationMessage('This project runs in Docker. Set up Pint, PHPStan, Laravel and terminals for its containers?', yes, never).then((answer) => {
        if (answer === yes) vscode.commands.executeCommand(COMMAND);
        if (answer === never) context.workspaceState.update(NEVER, true);
    });
}

module.exports = { activate, deactivate() {} };
