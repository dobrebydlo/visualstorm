#!/usr/bin/env bash
# Downloads the latest version and installs it with the remembered options.
# Any options are passed on to install.sh, for example: update.sh --ai claude
set -euo pipefail

# The body is a function, so that bash reads all of it before git replaces this file.
main() {
    local here saved proxy name
    here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    saved="${XDG_CONFIG_HOME:-$HOME/.config}/visualstorm/install.conf"

    # Download through the proxy chosen at installation, unless the environment already has one.
    if [ -z "${https_proxy:-}${HTTPS_PROXY:-}" ] && [ -f "$saved" ]; then
        for name in wsl-proxy proxy; do
            proxy="$(sed -n "s/^$name=//p" "$saved")"
            [ -z "$proxy" ] || { export https_proxy="$proxy"; break; }
        done
    fi

    printf '==> Downloading the latest version\n'
    if ! git -C "$here" pull --ff-only; then
        printf 'Error: the download failed, nothing was installed. See the git message above.\n' >&2
        exit 1
    fi
    exec "$here/install.sh" "$@"
}

main "$@"
exit
