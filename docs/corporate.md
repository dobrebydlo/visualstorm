# Installing in a company network

For Windows with WSL where programs reach the internet through a company proxy, you have no administrator rights, and group policies limit what can be installed. The installer handles most of this by itself. This page explains what it does, what it may ask, and what to do when it stops.

## Before you start

1. **Local proxies are running.** Px in Windows and Cntlm in Ubuntu, or anything else that signs in to the company proxy for you. Check in the Ubuntu terminal:

   ```bash
   env | grep -i proxy
   ```

   There should be an address without a name and password, usually `http://127.0.0.1:3128`. If there is nothing, see [proxy.md](proxy.md).
2. **`git` and `wget` are in Ubuntu.** Nothing else is needed, and the installer never uses `apt`, so access to the Ubuntu servers is not required.

   ```bash
   command -v git wget
   ```

3. **VS Code 1.89 or newer is in Windows.** The edition for one user is fine. The installer does not update it.
4. **VS Code is closed.**

## Install

```bash
git clone https://github.com/dobrebydlo/visualstorm.git ~/visualstorm
```

```bash
~/visualstorm/scripts/install.sh
```

Look at the first lines. They show what was found: the GitHub Enterprise address from your current VS Code settings, the proxy for WSL, and the proxy for downloads in Windows.

A line like `http://... does not work: (407)` is not a failure if `Downloading through: ...` follows. The installer tries several proxies and takes the first one that works without a sign-in.

### The question about certificates

Many companies inspect traffic: the proxy replaces the certificates of sites with its own. Windows trusts them, Ubuntu does not. Then the installer prints the names of the missing authorities and asks:

```text
Add them to the trusted certificates of this Ubuntu? sudo will ask for your password. [y/N]
```

- **The names belong to your company or its security system:** answer `y`. Without this VS Code cannot work in WSL.
- **You do not recognize the names:** answer `n` and ask your administrator. Whoever owns these certificates can read your traffic.

All programs in this Ubuntu will trust the added authorities, not only VS Code. The question appears once.

## If it stops

After any fix run the same command again. It is safe to repeat, and the options are remembered.

| Message | Reason | What to do |
| --- | --- | --- |
| `install.ps1 cannot be loaded. The file is not digitally signed` | Old version of VisualStorm. Windows treats the Ubuntu folder as a network path and wants a signature | Run `~/visualstorm/scripts/update.sh`. The script now runs from a local copy |
| `your company's PowerShell policy ... does not allow this script` | Only signed scripts are allowed | Nothing is broken. The WSL part gets installed, do the printed steps in Windows by hand |
| Windows blocks the script in some other way | AppLocker or an antivirus | Run `~/visualstorm/scripts/install.sh --manual` and follow the printed steps |
| `No working proxy was found`, error 407 | The Windows proxy wants a sign-in, and Px was not found | Start Px. If its port is not 3128, add `--proxy http://127.0.0.1:PORT`, the port is in `px.ini` |
| `Windows did not allow the VS Code installer to run` | VS Code is missing or too old, and policy forbids installing it | Ask your administrator for VS Code 1.89 or newer |
| `Windows does not trust this chain` | Windows does not know the authority either. The lines above show who issued the certificate | Ask your administrator for the root certificate of the proxy, then add it [by hand](proxy.md#if-something-does-not-download) |
| `self signed certificate in certificate chain` while installing extensions | Old version of VisualStorm, or you answered `n` to the question about certificates | Run `~/visualstorm/scripts/update.sh` and answer `y` if you recognize the names |
| `Failed to install: ...` | The reason is above this line, next to each extension | If the site is blocked, see [below](#what-to-ask-your-administrator). If the extension itself is forbidden, ask to allow it |

Do not turn off certificate checks (`http.proxyStrictSSL`, `NODE_TLS_REJECT_UNAUTHORIZED`, `git config http.sslVerify false`) and do not look for ways around a policy. Every problem above has a solution without that.

## Check that it works

`Done` at the end means that everything is installed. Now check that it runs:

1. Start **VS Code (WSL)** from the Start menu. The bottom left corner must say `WSL: <distribution>`. The first start takes a few minutes: VS Code downloads its server to Ubuntu.

   **The corner shows only the `><` icon.** This is an ordinary Windows window, and the PHP extensions do not work in it. Most often it was opened with the regular **Visual Studio Code** shortcut. Press `F1` and run **WSL: Connect to WSL**, then pin the right shortcut to the taskbar. If there is no such command, the WSL extension was not installed, run the installer again. If the connection fails, look at `F1` > **WSL: Show Log**.
2. Open a project with **File > Open Folder**, click **Set up**, then **Reload window**.
3. Open a PHP file, wait a minute and `Ctrl+click` a class. If nothing happens, look at `F1` > **PHPantom: Show Output**. PHPantom downloads its server from GitHub on first start. If that is blocked, see [features.md](features.md#php-what-phpantom-does).
4. Start typing. Copilot should suggest the rest. It uses the account and the GitHub address you had before, see [ai.md](ai.md).

## What to ask your administrator

If a site is blocked, ask to allow these addresses:

| Address | What for |
| --- | --- |
| `update.code.visualstudio.com`, `vscode.download.prss.microsoft.com` | The VS Code server for WSL |
| `marketplace.visualstudio.com`, `*.gallerycdn.vsassets.io`, `*.gallery.vsassets.io` | Extensions |
| `github.com`, `api.github.com`, `*.githubusercontent.com` | VisualStorm and the PHPantom server |
| [The list for GitHub Copilot](https://docs.github.com/en/copilot/reference/copilot-allowlist-reference) | Copilot |

If your company approves extensions one by one, the list is in [extensions.txt](../config/extensions.txt). Their licenses are described in [features.md](features.md#licenses). VisualStorm's own extension is not in the marketplace, its source is in [extension/src](../extension/src).

## Updates

```bash
~/visualstorm/scripts/update.sh
```

It downloads through the same proxy and uses the same options.
