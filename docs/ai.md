# AI assistants

The installer takes a list: `--ai copilot` (default), `claude`, `local`, or `none`. Combine them with commas, for example `--ai copilot,claude`. `copilot` and `local` cannot be combined: both use `Ctrl+I` and suggest code as you type. In PowerShell the option is `-Ai`.

| Option | What you get |
| --- | --- |
| `copilot` | GitHub Copilot: suggestions as you type, chat, agent. Built into VS Code, nothing to download |
| `claude` | The Claude Code extension |
| `local` | Twinny with local models, see [below](#local-models) |

Without `copilot` the installer sets `chat.disableAIFeatures` to `true`, which hides Copilot. The other assistants are not affected.

The installer remembers the choice. Run it again with another `--ai` to change it. It does not remove extensions installed earlier; do that in the Extensions panel. In particular, remove Twinny when you switch from `local` to `copilot`.

## GitHub Copilot Business and Enterprise

1. Install the profile with the default options. If your VS Code is so old that it has no Copilot inside, also install the **GitHub Copilot Chat** extension.
2. Click the account icon at the bottom left, or the Copilot icon in the title bar, and sign in with the **GitHub account your company gave the Copilot license to**. If you also have a personal account, check which one is used.
3. Open any file and start typing. A grey suggestion should appear, `Tab` accepts it.

**Your company has its own GitHub address**, like `https://octocorp.ghe.com`. If Copilot already works with it in your VS Code, the installer takes the address from your current settings, and you do not have to sign in again. Otherwise pass it:

```bash
scripts/install.sh --ghe-url https://octocorp.ghe.com
```

Accounts on github.com do not need this, including Enterprise Managed Users with names like `name_company`.

**Something is missing.** Your company decides which models, agent features and MCP servers are available. Settings on your computer cannot override that; ask your Copilot administrator.

**Project instructions.** Copilot reads `.github/copilot-instructions.md` and `AGENTS.md` from the project.

## Local models

For work without internet access. Install [Ollama](https://ollama.com/download), then download two small models, about 3 GB:

```bash
ollama pull qwen2.5-coder:1.5b-base
```

```bash
ollama pull qwen2.5-coder:3b
```

Open Twinny in the side bar and choose the first model for code completion (FIM) and the second for chat. `Alt+\` completes code, `Ctrl+I` changes the selection. These models fit a graphics card with 4 GB of memory: enough to finish a line or explain a piece of code, not for tasks across several files.

Sources: [Copilot with a GHE.com account](https://docs.github.com/copilot/how-tos/personal-settings/using-github-copilot-with-an-account-on-ghecom), [AI settings in enterprise environments](https://code.visualstudio.com/docs/enterprise/manage-ai-settings).
