# VisualStorm: VS Code for PhpStorm users

One command installs an IntelliJ keymap, a JetBrains-like theme, extensions for PHP, Laravel and Angular, and GitHub Copilot. PHP and Node run in Docker containers, so nothing has to be installed next to the editor.

- [What replaces what, and what is missing](docs/features.md)
- [Keyboard shortcuts](docs/hotkeys.md)
- [AI assistants, including Copilot Enterprise](docs/ai.md)
- [Installing in a company network: policies, certificates, proxy](docs/corporate.md)
- [Corporate proxy in detail](docs/proxy.md)
- [Working with WSL files, and why changes used to get lost](docs/wsl.md)

## Install

**In a company network** with a proxy and group policies, read [corporate.md](docs/corporate.md) first.

**The installer replaces your VS Code `settings.json` and `keybindings.json`.** The previous files stay next to the new ones as `.bak-<date>`. The GitHub Enterprise address used by Copilot is carried over, the [proxy](docs/proxy.md) is detected.

1. Windows only: you need WSL 2 with Ubuntu. Run everything below in the Ubuntu terminal. Linux and macOS: install [VS Code](https://code.visualstudio.com/download) 1.89 or newer first.
2. Download the repository:

   ```bash
   git clone https://github.com/dobrebydlo/visualstorm.git
   ```

   ```bash
   cd visualstorm
   ```

3. See what the script will do, without changing anything:

   ```bash
   scripts/install.sh --dry-run
   ```

4. Close VS Code and install:

   ```bash
   scripts/install.sh
   ```

On Windows the script uses the VS Code you already have, if it is 1.89 or newer, and does not update it. Otherwise it installs the edition for the current user, which needs no administrator rights. If your company forbids unsigned PowerShell scripts, it installs the WSL part and prints what to do in Windows by hand.

| Option | Meaning |
| --- | --- |
| `--ai LIST` | AI assistants: `copilot` (default), `claude`, `local`, `none`. See [ai.md](docs/ai.md) |
| `--mode NAME` | Personal preferences on top of the common profile, see [Modes](#modes) |
| `--ghe-url URL` | Your company's address on GHE.com, if your Copilot account lives there |
| `--proxy URL`, `--wsl-proxy URL` | Corporate proxy, if it was not detected, see [proxy.md](docs/proxy.md) |
| `--manual` | Windows only: print the steps for the Windows part instead of running a PowerShell script |
| `--forget` | Ignore the options remembered from the last installation |
| `--optional` | Also Docker, GitLab, YAML, dotenv, Vue and Terraform support. Full list: [extensions.txt](config/extensions.txt) |

## First launch

1. Start the editor. On Windows use the **VS Code (WSL)** shortcut in the Start menu, not the regular one: it opens a window connected to WSL, and the bottom left corner says `WSL: <distribution>`. Pin it to the taskbar if you like.
2. Sign in to Copilot with your work account, see [ai.md](docs/ai.md).
3. Choose **File > Open Folder** and open your project. Confirm that you trust it, otherwise the extensions will not start.
4. VS Code notices that the project runs in Docker and offers to set it up. Click **Set up**. If you closed the message, use the **Set up project** button at the bottom left. See [Projects](#projects).
5. Click **Reload window** when the setup is finished.
6. Open the Extensions panel (`Ctrl+Shift+X`), search for `@builtin php` and disable **PHP Language Features**. PHPantom recommends this; otherwise suggestions may appear twice. This is needed once, not for every project.
7. Open a PHP file. On first start PHPantom downloads its server from GitHub, then indexes the project in the background. If you have Intelephense or another PHP language extension, disable it, otherwise everything appears twice.

Next time the project is in the **Recent** list, already set up.

## Projects

The small [VisualStorm extension](extension/src) looks for a compose file in `.dev` or in the root of the project. It then finds the running containers that have the project folder mounted; shared services such as Traefik or PostgreSQL are skipped. If the containers are not running, it offers to start them. If several containers fit, it asks which one to use.

| What it sets up | When |
| --- | --- |
| Formatting with Pint | The project has `vendor/bin/pint` |
| PHPStan on save, with [Larastan](#larastan) if it is installed | It has `vendor/bin/phpstan` and a `phpstan.neon` or Larastan |
| The Laravel extension | It has `artisan` |
| A terminal inside each container, in the list next to the **+** of the terminal | Always |
| Tasks for Pint, PHPStan, tests and npm scripts, `Ctrl+Shift+A` > **Run Task** | There is no `.vscode/tasks.json` yet |

The result is in `.vscode/settings.json` and `.vscode/tasks.json` of the project. They are hidden from git on your computer only, through `.git/info/exclude`.

**A container was renamed, or Pint was added later:** run `Ctrl+Shift+A` > **VisualStorm: Set Up Project for Docker** again. Delete `.vscode/tasks.json` first if you want new tasks.

### Larastan

Larastan is an extension of PHPStan, not a separate program. If it is in `vendor`, the setup makes sure that PHPStan uses it:

- **`phpstan.neon` already connects it**, or the project has `phpstan/extension-installer`: the project's own settings are used.
- **It is installed but not connected:** the setup creates `.vscode/phpstan.neon`, which connects Larastan and then your `phpstan.neon`. The editor may then show other errors than your CI. To make them the same, connect Larastan in `phpstan.neon` and run the setup again.
- **There is no `phpstan.neon`:** the same file with level 5 for `app` and `src`.

Larastan was installed after the project was set up: run the setup again.

**Several repositories in one window:** copy `workspaces/laravel-angular.code-workspace`, change it as described at the top of the file and open it with **File > Open Workspace from File**.

### Two-minute check

| Do this | Expected result |
| --- | --- |
| Look at the bottom left corner (Windows) | It says `WSL: <distribution>`. If not, see [wsl.md](docs/wsl.md) |
| Break the indentation in a PHP file, press `Ctrl+Alt+L` | The file is formatted according to `pint.json` |
| `Ctrl+click` a class | Its file opens |
| Type the name of a class that is not imported, press `Alt+Enter` | The menu offers to import it |
| Click the crosshair button in the file tree header | The open file is selected in the tree |
| Run Pint on the open file in the terminal | The editor shows the new text without asking |

If formatting does nothing, open **View > Output** and choose **Laravel Pint**.

## Modes

The common profile stays close to the PhpStorm defaults. A mode adds one person's preferences on top of it:

```bash
scripts/install.sh --mode alex
```

| `alex` | Common profile |
| --- | --- |
| `Ctrl+W` closes the tab | Extends the selection, as in PhpStorm |
| `Ctrl+Tab`, `Ctrl+Shift+Tab` go to the adjacent tab | A list of recent files |
| Double `Shift` does nothing | Opens the file search |
| Brackets and quotes are not closed automatically, selected text is not wrapped in them | Both work |
| Long lines wrap | They do not |
| Compact tabs | Regular height |
| Copied code has no colors | Colors are kept |

**Add your own mode:** create `config/modes/<name>/settings.json` and `keybindings.json` after the example of [alex](config/modes/alex). The first and last lines must contain only the brackets, every entry ends with a comma, and a setting must not repeat one from the common file.

## Saving

Files are saved when you leave the editor (`files.autoSave`). Saving does not format them.

The Laravel Pint extension sets `editor.formatOnSave` to `true` in the user settings on its first start. The project setup overrides that; for other projects, set it back to `false` once.

## Day to day

**Update:** one command, from any folder:

```bash
~/visualstorm/scripts/update.sh
```

Use the path where you cloned the repository. The script downloads the latest version and runs the installer, which remembers the options of the last installation in `~/.config/visualstorm/install.conf` and prints them at the start. To change one, pass only that one, for example `--ai claude`. To return to the defaults, add `--forget`. `install.ps1` started directly from PowerShell does not use the remembered options. Your own changes to the VS Code settings move to `.bak-<date>`.

**Propose a setting to everyone:** add it to `config/settings.json`, or to your mode, and open a pull request. `install.sh --export` copies your current settings to `export`, which git ignores, so that you can compare them.

**Restore the shortcut (Windows):** run `install.ps1 -Shortcut`.

**Roll back:** open the settings folder (`%APPDATA%\Code\User` on Windows, `~/.config/Code/User` on Linux, `~/Library/Application Support/Code/User` on macOS), delete the new `settings.json` and `keybindings.json`, then remove the `.bak-<date>` suffix from the oldest backups.

## Contributing

- Everything is in English, including comments and script output.
- No secrets and no details of real projects. Copies of the workspace template are ignored by git.
- PHP, Composer, Node and npm are not installed next to the editor, only in containers.
- After a change in `extension/src` raise the version there, run `python3 extension/build.py` and commit the new `.vsix`.
- `install.ps1` must work in Windows PowerShell 5.1, the `*.sh` scripts in the bash 3.2 that comes with macOS. They are safe to run again.

## License

[MIT](LICENSE)

---

Not affiliated with JetBrains, Microsoft or GitHub.
