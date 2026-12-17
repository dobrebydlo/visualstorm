// Everything that does not need VS Code: looking at the project, at Docker and at git.
'use strict';
const { execFile } = require('child_process');
const fs = require('fs');
const path = require('path');

const COMPOSE_DIRS = ['.dev', '.'];
const COMPOSE_NAMES = ['docker-compose.yml', 'docker-compose.yaml', 'compose.yml', 'compose.yaml'];

function run(command, args, cwd) {
    return new Promise((resolve, reject) => {
        execFile(command, args, { cwd, timeout: 20000, maxBuffer: 32 * 1024 * 1024 }, (error, stdout, stderr) => {
            if (error) reject(new Error(String(stderr || error.message).trim()));
            else resolve(stdout);
        });
    });
}

const exists = (...parts) => fs.existsSync(path.join(...parts));

// Path of the compose file relative to the project, or undefined.
function findCompose(root) {
    for (const dir of COMPOSE_DIRS) {
        for (const name of COMPOSE_NAMES) {
            if (exists(root, dir, name)) return path.join(dir, name);
        }
    }
}

function isCandidate(root) {
    return (exists(root, 'composer.json') || exists(root, 'package.json')) && findCompose(root) !== undefined;
}

// Where the project is inside a container, judging by its bind mounts. The closest mount wins.
function pathInContainer(root, mounts) {
    let best;
    for (const mount of mounts || []) {
        if (mount.Type !== 'bind') continue;
        const relative = path.relative(mount.Source, root);
        if (relative === '..' || relative.startsWith('../') || path.isAbsolute(relative)) continue;
        if (!best || mount.Source.length > best.source.length) {
            best = { source: mount.Source, target: path.posix.join(mount.Destination, relative) };
        }
    }
    return best && best.target;
}

// Background containers usually have the same image and the same mount as the main one.
const isWorker = (name) => /queue|worker|horizon|schedul|cron|supervisor|consumer/i.test(name);

// Running containers that have the project mounted, the most suitable ones first.
async function findContainers(root) {
    const real = fs.realpathSync(root);
    const ids = (await run('docker', ['ps', '-q'])).split('\n').filter(Boolean);
    if (!ids.length) return [];
    const found = [];
    for (const info of JSON.parse(await run('docker', ['inspect', ...ids]))) {
        const target = pathInContainer(real, info.Mounts);
        if (!target) continue;
        const name = info.Name.replace(/^\//, '');
        const probe = 'for t in php node bash; do command -v $t >/dev/null 2>&1 && echo $t; done; true';
        const tools = await run('docker', ['exec', name, 'sh', '-c', probe]).catch(() => '');
        const has = new Set(tools.split('\n').filter(Boolean));
        const service = (info.Config.Labels || {})['com.docker.compose.service'] || name;
        found.push({ name, service, path: target, php: has.has('php'), node: has.has('node'), shell: has.has('bash') ? 'bash' : 'sh' });
    }
    return found.sort((a, b) => isWorker(a.service) - isWorker(b.service) || a.name.localeCompare(b.name));
}

const LARASTAN = ['vendor/larastan/larastan', 'vendor/nunomaduro/larastan'];
const PHPSTAN_CONFIGS = ['phpstan.neon', 'phpstan.neon.dist', 'phpstan.dist.neon'];
const LOCAL_PHPSTAN = '.vscode/phpstan.neon';

// Whether a PHPStan config connects Larastan, itself or through the files it includes.
function connectsLarastan(root, file, seen = new Set()) {
    if (seen.has(file) || !fs.existsSync(file)) return false;
    seen.add(file);
    const text = fs.readFileSync(file, 'utf8').replace(/(^|\s)#.*$/gm, '$1');
    for (const [name] of text.matchAll(/[^\s'"[\],]+\.neon(?:\.dist)?(?=$|[\s'"\],])/gm)) {
        if (/larastan/i.test(name)) return true;
        const included = name.replace(/%(?:currentWorkingDirectory|rootDir)%/g, root);
        if (connectsLarastan(root, path.resolve(path.dirname(file), included), seen)) return true;
    }
    return false;
}

// Which config PHPStan should use. If Larastan is installed but not connected, the config is a local one
// that connects it: "content" is its text. Connecting Larastan twice is an error in PHPStan.
function phpstanConfig(root) {
    if (!exists(root, 'vendor/bin/phpstan')) return undefined;
    const own = PHPSTAN_CONFIGS.find((name) => exists(root, name));
    const larastan = LARASTAN.find((name) => exists(root, name, 'extension.neon'));
    if (!larastan) return own && { file: own, larastan: false };
    // This package connects all installed extensions by itself.
    const automatic = exists(root, 'vendor/phpstan/extension-installer');
    if (own && (automatic || connectsLarastan(root, path.join(root, own)))) return { file: own, larastan: true };

    const lines = ['# Created by VisualStorm for the editor: connects Larastan. Not in git.'];
    const includes = [];
    if (!automatic) includes.push(`../${larastan}/extension.neon`);
    if (own) includes.push(`../${own}`); // the later file wins
    if (includes.length) lines.push('includes:', ...includes.map((name) => `    - ${name}`));
    if (!own) {
        const paths = ['app', 'src'].filter((name) => exists(root, name));
        if (!paths.length) return undefined;
        lines.push('parameters:', '    level: 5', '    paths:', ...paths.map((name) => `        - ../${name}`));
    }
    return { file: LOCAL_PHPSTAN, larastan: true, content: lines.join('\n') + '\n' };
}

// VS Code settings for the chosen containers. Either of them may be missing.
function buildSettings(root, php, node) {
    const settings = { 'editor.formatOnSave': false };
    if (php) {
        if (exists(root, 'vendor/bin/pint')) {
            settings['laravel-pint.runInDocker'] = true;
            settings['laravel-pint.dockerContainerName'] = php.name;
            settings['laravel-pint.dockerContainerRootPath'] = php.path;
        }
        if (exists(root, 'artisan')) {
            settings['Laravel.phpEnvironment'] = 'docker';
            settings['Laravel.phpCommand'] = ['docker', 'exec', '-w', php.path, php.name, 'php'];
        }
        const config = phpstanConfig(root);
        if (config) {
            settings['phpstan.dockerContainerName'] = php.name;
            settings['phpstan.rootDir'] = '${workspaceFolder}';
            settings['phpstan.configFile'] = '${workspaceFolder}/' + config.file;
            settings['phpstan.binPath'] = '${workspaceFolder}/vendor/bin/phpstan';
            settings['phpstan.paths'] = { '${workspaceFolder}': php.path };
            settings['phpstan.memoryLimit'] = '2G';
        }
    }
    const profiles = {};
    for (const [container, icon] of [[php, 'server'], [node, 'browser']]) {
        if (!container || profiles[container.name]) continue;
        profiles[container.name] = {
            path: 'docker',
            args: ['exec', '-it', '-w', container.path, container.name, container.shell],
            icon,
        };
    }
    settings['terminal.integrated.profiles.linux'] = profiles;
    return settings;
}

function buildTasks(root, php, node) {
    const inside = (container, ...command) => ({
        type: 'process',
        command: 'docker',
        args: ['exec', '-t', '-w', container.path, container.name, ...command],
        problemMatcher: [],
    });
    const tasks = [];
    if (php) {
        if (exists(root, 'vendor/bin/pint')) {
            // git is usually missing in the container, so the list of files is built outside of it.
            // The container arguments are passed as $0 and $1 to avoid quoting them.
            const script = "{ git diff -z --relative --name-only --diff-filter=ACMR HEAD -- '*.php';"
                + " git ls-files -z -o --exclude-standard -- '*.php'; }"
                + ' | xargs -0 -r docker exec -w "$0" "$1" vendor/bin/pint';
            tasks.push({ label: 'pint (changed files)', type: 'process', command: 'bash', args: ['-c', script, php.path, php.name], problemMatcher: [] });
        }
        if (exists(root, 'vendor/bin/phpstan')) {
            const config = phpstanConfig(root);
            const options = config && config.content ? ['-c', config.file] : [];
            tasks.push({ label: 'phpstan', ...inside(php, 'vendor/bin/phpstan', 'analyse', ...options, '--memory-limit=2G') });
        }
        if (exists(root, 'artisan')) {
            tasks.push({ label: 'tests', ...inside(php, 'php', 'artisan', 'test'), group: 'test' });
        } else if (exists(root, 'vendor/bin/phpunit')) {
            tasks.push({ label: 'tests', ...inside(php, 'vendor/bin/phpunit'), group: 'test' });
        }
    }
    if (node) {
        let scripts = {};
        try {
            scripts = JSON.parse(fs.readFileSync(path.join(root, 'package.json'), 'utf8')).scripts || {};
        } catch { /* no scripts, no tasks */ }
        for (const name of Object.keys(scripts)) {
            tasks.push({ label: `npm: ${name}`, ...inside(node, 'npm', 'run', name) });
        }
    }
    return tasks;
}

const isTracked = (root, file) => run('git', ['ls-files', '--error-unmatch', file], root).then(() => true, () => false);

// Hides files from git on this computer only, the project's .gitignore is not changed.
async function hideFromGit(root, files) {
    let exclude;
    try {
        exclude = path.resolve(root, (await run('git', ['rev-parse', '--git-path', 'info/exclude'], root)).trim());
    } catch {
        return; // not a git repository
    }
    const prefix = (await run('git', ['rev-parse', '--show-prefix'], root)).trim();
    const lines = [];
    for (const file of files) {
        const ignored = await run('git', ['check-ignore', '-q', file], root).then(() => true, () => false);
        if (!ignored && !(await isTracked(root, file))) lines.push(`/${prefix}${file}`);
    }
    if (!lines.length) return;
    fs.mkdirSync(path.dirname(exclude), { recursive: true });
    const before = fs.existsSync(exclude) ? fs.readFileSync(exclude, 'utf8') : '';
    fs.appendFileSync(exclude, (before && !before.endsWith('\n') ? '\n' : '') + '# VisualStorm: local VS Code settings\n' + lines.join('\n') + '\n');
}

module.exports = { LOCAL_PHPSTAN, phpstanConfig, findCompose, isCandidate, pathInContainer, findContainers, buildSettings, buildTasks, isTracked, hideFromGit };
