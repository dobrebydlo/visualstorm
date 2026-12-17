# Corporate proxy

The usual setup on Windows with WSL is two local proxies that sign in to the corporate one for you: [Px](https://github.com/genotrance/px) in Windows and [Cntlm](https://cntlm.sourceforge.net/) in Ubuntu. Programs use them without a password.

```mermaid
flowchart LR
    subgraph W[Windows]
        V[VS Code window] --> P[Px, 127.0.0.1:3128]
    end
    subgraph L[WSL]
        E[Extensions, git, wget] --> C[Cntlm, 127.0.0.1:3128]
    end
    P --> X[Corporate proxy]
    C --> X
```

## Install

3128 is the default port of both programs. Check yours: `px.ini` in Windows, the `Listen` line in `/etc/cntlm.conf` in Ubuntu.

**The ports are the same:**

```bash
scripts/install.sh --proxy http://127.0.0.1:3128
```

**The ports differ:**

```bash
scripts/install.sh --proxy http://127.0.0.1:3128 --wsl-proxy http://127.0.0.1:3129
```

The installer remembers the addresses for updates. They stay on your computer and do not get into the repository.

To stop using the proxy, run the installer with `--forget` and your other options. If you used `--wsl-proxy`, also delete `~/.vscode-server/data/Machine/settings.json`.

## Why two addresses

By default extensions in WSL take the proxy address from the Windows settings but connect from inside WSL. There `127.0.0.1` is Ubuntu, not Windows. With equal ports the same address leads to Px in Windows and to Cntlm in WSL, and everything works. With different ports the connection fails, so `--wsl-proxy` writes a separate address to `~/.vscode-server/data/Machine/settings.json`.

Use `127.0.0.1`, not `localhost`: with WSL 2 the name may lead to the other proxy.

## Outside VS Code

| Program | Where to set the proxy |
| --- | --- |
| git | `git config --global http.proxy http://127.0.0.1:3128` |
| wget, curl, the VS Code server download | `http_proxy` and `https_proxy` in `~/.profile`, plus `no_proxy=localhost,127.0.0.1` |
| `docker pull` | The Docker service configuration, see the [documentation](https://docs.docker.com/engine/daemon/proxy/) |
| Programs inside containers | `127.0.0.1` there is the container itself. Cntlm must listen on an address the container can reach |

## If something does not download

1. Check the proxy itself. In Ubuntu:

   ```bash
   curl -x http://127.0.0.1:3128 -I https://github.com
   ```

   In PowerShell:

   ```powershell
   curl.exe -x http://127.0.0.1:3128 -I https://github.com
   ```

2. A certificate error means that the proxy replaces certificates. Add the corporate certificate to Ubuntu: put the `.crt` file in `/usr/local/share/ca-certificates` and run `sudo update-ca-certificates`. Do not turn off `http.proxyStrictSSL`.
3. PHPantom downloads its server from `github.com`. If that is blocked, see [features.md](features.md#php-what-phpantom-does).
