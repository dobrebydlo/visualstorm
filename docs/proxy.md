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

Usually no options are needed:

- **Windows:** VS Code uses the proxy from the Windows settings and signs in to it with your account. The installer cannot sign in, so it tries `HTTPS_PROXY`, the Windows proxy and Px at `127.0.0.1:3128`, and takes the first one that works.
- **WSL:** the installer takes the address from `HTTPS_PROXY` or `HTTP_PROXY` of the terminal it runs in, upper or lower case. Check with `env | grep -i proxy`.
- **`http.proxy` already set in VS Code** is kept.

The installer prints the addresses it has found and remembers them for updates. An address with a password is not used: Px and Cntlm make it unnecessary.

If there are no such variables in Ubuntu, pass the address of Cntlm. 3128 is its default port, yours is in the `Listen` line of `/etc/cntlm.conf`:

```bash
scripts/install.sh --wsl-proxy http://127.0.0.1:3128
```

If the installer says that no working proxy was found (error 407 means that the proxy wants a sign-in), start Px and pass its address too. The port is in `px.ini`:

```bash
scripts/install.sh --proxy http://127.0.0.1:3128 --wsl-proxy http://127.0.0.1:3128
```

The addresses stay on your computer and do not get into the repository.

To stop using the proxy, run the installer with `--forget` and your other options, and delete `~/.vscode-server/data/Machine/settings.json`.

## Why two addresses

By default extensions in WSL take the proxy address from the Windows settings but connect from inside WSL. There `127.0.0.1` is Ubuntu, not Windows. So `--wsl-proxy` writes a separate address to `~/.vscode-server/data/Machine/settings.json`. With only `--proxy`, the same address is used on both sides, which works if Px and Cntlm listen on the same port.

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

2. A certificate error in WSL means that the proxy replaces certificates with its own. Windows trusts them, Ubuntu does not know them. The installer notices this, takes the missing authorities from Windows, shows their names and asks whether to add them to Ubuntu. Nothing is downloaded with `apt`.

   To do it by hand, put the certificate of your company's authority (a `.crt` file in text form, it starts with `-----BEGIN CERTIFICATE-----`) in `/usr/local/share/ca-certificates` and run:

   ```bash
   sudo update-ca-certificates
   ```

   Do not turn off `http.proxyStrictSSL`: without the check anyone on the way can replace what you download.
3. `self signed certificate in certificate chain` while installing extensions is the same replacement of certificates: the `code` command has its own list of authorities. The installer gives it the ones that Windows and Ubuntu trust. If you run `code --install-extension` in Ubuntu yourself, do the same:

   ```bash
   export NODE_EXTRA_CA_CERTS=/etc/ssl/certs/ca-certificates.crt
   ```

4. PHPantom downloads its server from `github.com`. If that is blocked, see [features.md](features.md#php-what-phpantom-does).
