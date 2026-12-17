# What replaces what

| # | In PhpStorm | In VS Code | Coverage |
| --- | --- | --- | --- |
| 1 | Find and replace, regular expressions | Built in. `Ctrl+Shift+F` searches the project, or only the folder selected in the tree. `Ctrl+R` replaces in the file, `Ctrl+Shift+R` in the project. The `.*` button enables regular expressions | full |
| 2 | Formatting with Pint | Laravel Pint extension through the PHP container, `Ctrl+Alt+L` | full |
| 3 | `Ctrl+click` | PHPantom, Angular, TypeScript. The Laravel extension opens routes, config, views and translations | full |
| 4 | `Alt+Enter` | Import, shorten names, generate and extract code, see below | most actions |
| 5 | Select Opened File | Button above the tree, `Alt+F1` or `Ctrl+Alt+U` | full |
| 6 | Database client | Separate application, DBeaver | outside VS Code |
| 7 | Terminal | Built in. The **Terminal** button at the bottom left or `Alt+F12`. The workspace adds a profile for each container | full |
| 8 | Markdown | Built-in preview, including Mermaid. `Ctrl+Shift+V` | full |
| 9 | Completion and AI | PHPantom, Laravel and [GitHub Copilot](ai.md). Claude Code and local models are optional | full |
| 10 | Laravel Idea | Official Laravel extension: routes, config, translations, Eloquent, validation, Blade, artisan | partial, fewer code generators |
| 11 | JS, TS, npm, Angular | Built-in TypeScript, Angular Language Service, ESLint. npm scripts run as tasks in the container | full |
| 12 | WSL and Docker | WSL is the foundation of this setup, Docker comes with `-Optional` | full |
| 13 | Git | `Alt+9` panel with the commit graph, author and date at the end of the current line, file history in **Timeline** under the project tree. `Alt+Shift+B` shows author and date for the whole file, a right click on the line numbers does the same | full |
| 14 | WSL files | The editor runs inside WSL, see [wsl.md](wsl.md) | better than before |

## PHP: what PHPantom does

[PHPantom](https://github.com/PHPantom-dev/phpantom_lsp) is an open-source PHP language server (MIT license). It analyses the code by itself and needs no PHP on your computer.

| Action | How |
| --- | --- |
| Import a class | `Alt+Enter` > **Import**. Completion adds the import by itself |
| Import everything in the file | `Alt+Enter` > **Import all missing classes** |
| Shorten `\App\Models\User` to `User` with an import | `Alt+Enter` on the name |
| Remove unused imports, sort the rest | `Ctrl+Alt+L`, Pint does this |
| Rename a class, method or property across the project | `Shift+F6` |
| Find implementations | `Ctrl+Alt+B` |
| Implement interface methods, generate a constructor, getters and setters, create PHPDoc | `Alt+Enter` |
| Extract a variable, constant, method or interface | Select the code, `Alt+Enter` |

Changing a method's signature together with all its callers is still better in PhpStorm. For that, ask the AI agent and review the diff.

**Settings.** [phpantom.toml](../config/phpantom.toml) applies to every project; a `.phpantom.toml` in a project overrides it. PHPStan and Pint are turned off there on purpose: PHPantom would run them without a container. Separate extensions run them through Docker.

**Version and download.** On first start the extension downloads the server from GitHub Releases. The version is fixed in `settings.json` (`phpantom.releaseTag`), updates are off. If your network blocks the download, get the file another way and set its path in `phpantom.serverPath`.

PHPantom is young: 1.0 was released in November 2026. If something is wrong, look at `Ctrl+Shift+A` > **PHPantom: Show Output**.

## Licenses

Every extension installed by default is open source under the MIT license, except Microsoft's WSL extension, which is proprietary and free. Nothing here has a paid tier or asks to upgrade. The only subscription involved is GitHub Copilot.

Claude Code, installed only with `--ai claude`, is proprietary. Docker means the free Docker Engine, on Windows inside WSL; Docker Desktop is not needed.

## Running project tools

The workspace template defines tasks, `Ctrl+Shift+A` > **Run Task**: Pint for changed files, PHPStan, backend tests, and the frontend checks, ESLint and tests. The frontend tasks call the npm scripts `check`, `lint` and `test:unit:ci`; rename them to match your `package.json`. Everything runs in the containers. PHPStan also checks the project on save.

The **Laravel: Run Pint on Dirty Files** command will not work: it needs git, which PHP containers usually do not have. Use the **be: pint (changed files)** task instead.

## What was left out, and why

- **The [Jonathan Bossenger article, 2023](https://jonathanbossenger.com/2023/07/the-vscode-extensions-i-use-to-make-it-more-like-phpstorm/).** ESLint comes from it. PHP Sniffer is for WordPress standards, and this profile uses Pint. PHP Debug needs Xdebug in the container; if you have it, add `xdebug.php-debug` yourself.
- **Intelephense.** The server is proprietary, its license is personal, and renaming, finding implementations and code actions are paid.
- **Phpactor.** Open source, but it needs PHP next to the code.
- **GitLens.** Overloaded, with constant offers to buy the Pro version. VS Code itself and one small extension cover what is needed.
- **Continue** for local models. The project has ended and its repository is read-only.
- **Vitest and Playwright.** Their extensions need Node next to the code, and it exists only in the container. Tests run as tasks.
- **Prettier.** The profile expects ESLint to enforce the style.
