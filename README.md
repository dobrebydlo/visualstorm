# VisualStorm: VS Code for PhpStorm users

One command installs an IntelliJ keymap, a JetBrains-like theme, extensions for PHP, Laravel and Angular, and GitHub Copilot. PHP and Node run in Docker containers, so nothing has to be installed next to the editor.

- [What replaces what, and what is missing](docs/features.md)
- [Keyboard shortcuts](docs/hotkeys.md)
- [AI assistants, including Copilot Enterprise](docs/ai.md)
- [Corporate proxy](docs/proxy.md)
- [Working with WSL files, and why changes used to get lost](docs/wsl.md)

## Install

**The installer replaces your VS Code `settings.json` and `keybindings.json`.** The previous files stay next to the new ones as `.bak-<date>`.

1. Windows only: you need WSL 2 with Ubuntu. Run everything below in the Ubuntu terminal. Linux and macOS: install [VS Code](https://code.visualstudio.com/download) 1.138 or newer first.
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

On Windows the script also installs or updates VS Code itself. If Windows asks for administrator rights, that is the VS Code installer.

| Option | Meaning |
| --- | --- |
| `--ai LIST` | AI assistants: `copilot` (default), `claude`, `local`, `none`. See [ai.md](docs/ai.md) |
| `--mode NAME` | Personal preferences on top of the common profile, see [Modes](#modes) |
| `--ghe-url URL` | Your company's address on GHE.com, if your Copilot account lives there |
| `--proxy URL`, `--wsl-proxy URL` | Corporate proxy, see [proxy.md](docs/proxy.md) |
| `--forget` | Ignore the options remembered from the last installation |
| `--optional` | Also Docker, GitLab, YAML, dotenv, Vue and Terraform support. Full list: [extensions.txt](config/extensions.txt) |

## First launch

1. Start the editor. On Windows use the **VS Code (WSL)** shortcut in the Start menu, not the regular one: it opens a window connected to WSL. Pin it to the taskbar if you like.
2. Sign in to Copilot with your work account, see [ai.md](docs/ai.md).
3. Copy `workspaces/laravel-angular.code-workspace` under your project's name and replace the paths and container names as described at the top of the file.
4. Choose **File > Open Workspace from File** and select the copy. Next time it is in the **Recent** list. The project's containers must be running.
5. Confirm that you trust the folder, otherwise the extensions will not start.
6. Open the Extensions panel (`Ctrl+Shift+X`), search for `@builtin php` and disable **PHP Language Features**. PHPantom recommends this; otherwise suggestions may appear twice.
7. Open a PHP file. On first start PHPantom downloads its server from GitHub, then indexes the project in the background. If you have Intelephense or another PHP language extension, disable it, otherwise everything appears twice.

You can also open any folder with **File > Open Folder**. Navigation and completion work, but Pint and PHPStan need the workspace file to find the container.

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

The Laravel Pint extension sets `editor.formatOnSave` to `true` in the user settings on its first start. The workspace template overrides that; for other projects, set it back to `false` once.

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
- `install.ps1` must work in Windows PowerShell 5.1, the `*.sh` scripts in the bash 3.2 that comes with macOS. They are safe to run again.

## License

[MIT](LICENSE)

---

Not affiliated with JetBrains, Microsoft or GitHub.
