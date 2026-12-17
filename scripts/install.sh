#!/usr/bin/env bash
# Installs the PhpStorm-like VS Code profile on Linux, macOS and Windows with WSL.
# Inside WSL it starts install.ps1: the editor itself and its settings live in Windows.
# install.ps1 then calls this script back with --wsl-part to install the extensions that run next to the code.
set -euo pipefail
export NODE_NO_WARNINGS=1 # the code command prints warnings that only its developers need
# The code command knows only the authorities built into it. This adds the ones the system trusts.
if [ -z "${NODE_EXTRA_CA_CERTS:-}" ] && [ -f /etc/ssl/certs/ca-certificates.crt ]; then
    export NODE_EXTRA_CA_CERTS=/etc/ssl/certs/ca-certificates.crt
fi

# For this version and newer every extension has a suitable release, VS Code picks it by itself.
MIN_VERSION="1.89.0"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
config="$here/../config"
dry_run=0 optional=0 export_mode=0 code_bin="" ai="copilot" mode="" ghe_url="" proxy="" wsl_proxy="" wsl_part=0 manual=0

usage() {
    cat <<'TXT'
install.sh [--ai LIST] [--mode NAME] [--ghe-url URL] [--proxy URL] [--wsl-proxy URL] [--optional] [--code PATH]
           [--forget] [--manual] [--dry-run] [--export]

The options are remembered, so an update needs none. An option given again replaces the remembered one.

  --ai        AI assistants, comma separated: copilot (default), claude, local (Twinny and Ollama), none;
              copilot and local cannot be combined
  --mode      personal preferences on top of the common profile, a folder in config/modes: alex
  --ghe-url   address of your company on GHE.com, such as https://octocorp.ghe.com;
              only for Copilot accounts that live there, accounts on github.com do not need it
  --proxy     proxy for VS Code and for the downloads of this script, such as http://127.0.0.1:3128
  --wsl-proxy Windows only: proxy inside WSL; taken from HTTPS_PROXY or HTTP_PROXY if not given
  --optional  also install the extensions marked optional
  --dry-run   show the actions without changing anything
  --export    copy the current VS Code settings to export to compare them with the repository
  --code      path to the code command if it was not found automatically
  --manual    Windows only: do not run PowerShell scripts, print the steps for the Windows part instead
  --forget    ignore the remembered options and start from the defaults
TXT
}

# Options of the previous installation, one "name=value" per line. The file is read as text, never executed.
saved="${XDG_CONFIG_HOME:-$HOME/.config}/visualstorm/install.conf"
use_saved=1
for arg in "$@"; do
    case "$arg" in --forget | --wsl-part) use_saved=0 ;; esac # install.ps1 passes everything to --wsl-part itself
done
if [ "$use_saved" = 1 ] && [ -f "$saved" ]; then
    while IFS='=' read -r name value; do
        case "$name" in
            ai) ai="$value" ;;
            mode) mode="$value" ;;
            ghe-url) ghe_url="$value" ;;
            proxy) proxy="$value" ;;
            wsl-proxy) wsl_proxy="$value" ;;
            optional) optional="$value" ;;
            code) code_bin="$value" ;;
        esac
    done <"$saved"
fi
ghe_url_given=0

while [ $# -gt 0 ]; do
    case "$1" in
        --ai) ai="${2:?--ai needs a list}"; shift ;;
        --mode) mode="${2:?--mode needs a name}"; shift ;;
        --ghe-url) ghe_url="${2:?--ghe-url needs an address}"; ghe_url_given=1; shift ;;
        --proxy) proxy="${2:?--proxy needs an address}"; shift ;;
        --wsl-proxy) wsl_proxy="${2:?--wsl-proxy needs an address}"; shift ;;
        --wsl-part) wsl_part=1 ;; # internal, used by install.ps1
        --optional) optional=1 ;;
        --dry-run) dry_run=1 ;;
        --export) export_mode=1 ;;
        --forget) ;; # handled above
        --manual) manual=1 ;;
        --code) code_bin="${2:?--code needs a path}"; shift ;;
        -h | --help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done

say() { printf '==> %s\n' "$*"; }
die() { printf 'Error: %s\n' "$*" >&2; exit 1; }
run() { if [ "$dry_run" = 1 ]; then printf '    [dry-run] %s\n' "$*"; else "$@"; fi; }

case "$(uname -s)" in
    Darwin) os=mac ;;
    Linux) if grep -qi microsoft /proc/version; then os=wsl; else os=linux; fi ;;
    *) die "$(uname -s) is not supported; on Windows use install.ps1" ;;
esac

ai="$(printf '%s' "$ai" | tr '[:upper:]' '[:lower:]')"
has_ai() { case ",$ai," in *",$1,"*) return 0 ;; *) return 1 ;; esac; }
for name in $(printf '%s' "$ai" | tr ',' ' '); do
    case "$name" in copilot | claude | local | none) ;; *) die "unknown AI assistant: $name" ;; esac
done
# The Windows PATH may be hidden in WSL, so fall back to the full path.
find_powershell() {
    command -v powershell.exe || printf '%s' /mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe
}

case "$os" in
    mac) user_dir="$HOME/Library/Application Support/Code/User" ;;
    *) user_dir="${XDG_CONFIG_HOME:-$HOME/.config}/Code/User" ;;
esac

# Prints the value of a string setting from the text of settings.json.
setting() { sed -nE "s/.*\"$1\"[[:space:]]*:[[:space:]]*\[?[[:space:]]*\"([^\"]*)\"[[:space:]]*[],}].*/\1/p" <<<"$2"; }

# The company's addresses are carried over from the current VS Code settings, which are about to be replaced.
# Given and remembered options are more important. With --forget nothing is carried over.
if [ "$use_saved" = 1 ] && [ "$export_mode" = 0 ] && { [ -z "$proxy" ] || [ -z "$ghe_url" ]; }; then
    current="$user_dir/settings.json"
    if [ "$os" = wsl ]; then
        # shellcheck disable=SC2016 # the variable is for PowerShell
        appdata="$(cd /mnt/c && "$(find_powershell)" -NoProfile -Command '[Console]::Write($env:APPDATA)' </dev/null || true)"
        current=""
        [ -z "$appdata" ] || current="$(wslpath -u "$appdata")/Code/User/settings.json"
    fi
    if [ -n "$current" ] && [ -f "$current" ]; then
        # One line without commented-out settings. The closing brace lets the last setting match.
        text="$(sed -E '/^[[:space:]]*\/\//d' "$current" | tr '\r\n' '  ') }"
        if [ -z "$proxy" ]; then
            old="$(setting 'http\.proxy' "$text")"
            if [ -n "$old" ] && grep -Eq '^https?://[A-Za-z0-9.-]+(:[0-9]+)?/?$' <<<"$old"; then
                proxy="$old"
                say "proxy taken from the current settings: $proxy"
            elif [ -n "$old" ]; then
                say "http.proxy was not carried over: it contains a password or has an unsupported format"
            fi
        fi
        if [ -z "$ghe_url" ] && has_ai copilot; then
            old="$(setting 'github-enterprise\.uris' "$text")"
            [ -n "$old" ] || old="$(setting 'github-enterprise\.uri' "$text")"
            old="${old%/}"
            if [ -z "$old" ]; then
                : # not configured
            elif [ "$(setting authProvider "$text")" = github-enterprise ] && grep -Eq '^https://[A-Za-z0-9.-]+$' <<<"$old"; then
                ghe_url="$old"
                say "GitHub Enterprise address taken from the current settings: $ghe_url"
            else
                say "github-enterprise.uri was not carried over: Copilot does not use it, or the format is unsupported"
            fi
        fi
    fi
fi

# VS Code in Windows uses the system proxy by itself, extensions in WSL do not.
# If this terminal goes through a proxy, they should too.
if [ "$use_saved" = 1 ] && [ "$os" = wsl ] && [ "$export_mode" = 0 ] && [ -z "$wsl_proxy" ]; then
    old="${https_proxy:-${HTTPS_PROXY:-${http_proxy:-${HTTP_PROXY:-}}}}"
    if [ -z "$old" ] || [ "${old%/}" = "${proxy%/}" ]; then
        : # no proxy, or --proxy covers both sides
    elif grep -Eq '^https?://[A-Za-z0-9.-]+(:[0-9]+)?/?$' <<<"$old"; then
        wsl_proxy="$old"
        say "proxy for WSL taken from the environment: $wsl_proxy"
    else
        say "the proxy from the environment was not used: it contains a password or has an unsupported format"
    fi
fi

if has_ai copilot && has_ai local; then
    die "copilot and local cannot be combined: both use Ctrl+I and suggest code as you type"
fi
# A remembered address loses its meaning when Copilot is no longer selected.
[ "$ghe_url_given" = 1 ] || has_ai copilot || ghe_url=""
ghe_url="${ghe_url%/}"
if [ -n "$ghe_url" ]; then
    grep -Eq '^https://[A-Za-z0-9.-]+$' <<<"$ghe_url" || die "not a valid address: $ghe_url"
    has_ai copilot || die "--ghe-url makes sense only with --ai copilot"
fi

for url in "$proxy" "$wsl_proxy"; do
    [ -z "$url" ] || grep -Eq '^https?://[A-Za-z0-9.-]+(:[0-9]+)?/?$' <<<"$url" ||
        die "not a valid proxy address (a password does not belong here): $url"
done
[ -z "$wsl_proxy" ] || [ "$os" = wsl ] || die "--wsl-proxy makes sense only in WSL"

if [ -n "$mode" ]; then
    case "$mode" in *[!A-Za-z0-9_-]*) die "not a valid mode name: $mode" ;; esac
    [ -d "$config/modes/$mode" ] || die "unknown mode: $mode"
fi

if [ "$wsl_part" = 0 ] && [ "$export_mode" = 0 ]; then
    options="ai=$ai"
    [ -z "$mode" ] || options="$options
mode=$mode"
    [ -z "$ghe_url" ] || options="$options
ghe-url=$ghe_url"
    [ -z "$proxy" ] || options="$options
proxy=$proxy"
    [ -z "$wsl_proxy" ] || options="$options
wsl-proxy=$wsl_proxy"
    [ "$optional" != 1 ] || options="$options
optional=1"
    [ -z "$code_bin" ] || options="$options
code=$code_bin"
    say "options: $(printf '%s' "$options" | tr '\n' ' ')"
    if [ "$dry_run" = 0 ]; then
        mkdir -p "$(dirname "$saved")"
        printf '%s\n' "$options" >"$saved"
    fi
fi

[ "$manual" = 0 ] || [ "$os" = wsl ] || die "--manual makes sense only in WSL"

# Runs install.ps1 with the given arguments.
# For Windows the Linux folder is a network path, and unsigned scripts from the network are often forbidden.
# So the script runs from a copy on the Windows disk and reads everything else from the repository.
run_powershell_part() {
    local powershell temp copy status=0
    powershell="$(find_powershell)"
    [ -x "$powershell" ] || die "powershell.exe was not found, run install.ps1 in Windows"
    # shellcheck disable=SC2016 # the variable is for PowerShell
    temp="$(cd /mnt/c && "$powershell" -NoProfile -Command '[Console]::Write($env:TEMP)' </dev/null)"
    [ -n "$temp" ] || die "the Windows temporary folder was not found"
    copy="$(wslpath -u "$temp")/visualstorm-install-$$.ps1"
    cp "$here/install.ps1" "$copy"
    # Windows programs complain about a Linux working directory.
    (cd /mnt/c && "$powershell" -NoProfile -ExecutionPolicy Bypass -File "$(wslpath -w "$copy")" \
        -Repo "$(wslpath -w "$here/..")" "$@") || status=$?
    rm -f "$copy"
    return "$status"
}

# The exit code of wget: 5 means that the certificate was not verified. Any other answer does not matter here.
certificate_ok() {
    local address="${wsl_proxy:-$proxy}" status=0
    [ -z "$address" ] || local -x https_proxy="$address"
    wget -q --spider --tries=1 --timeout=20 "$@" https://update.code.visualstudio.com/ || status=$?
    [ "$status" != 5 ]
}

# Prints the certificates that update.code.visualstudio.com, or the proxy in its place, sends to WSL.
received_chain() {
    local address="${wsl_proxy:-${proxy:-${https_proxy:-${HTTPS_PROXY:-}}}}" site=update.code.visualstudio.com
    address="${address#*://}"
    address="${address##*@}"
    address="${address%%/*}"
    openssl s_client ${address:+-proxy "$address"} -connect "$site:443" -servername "$site" -showcerts </dev/null 2>/dev/null |
        sed -n '/-----BEGIN CERTIFICATE-----/,/-----END CERTIFICATE-----/p'
}

# A company proxy may replace certificates with its own. Windows trusts them, Ubuntu does not know them,
# and then VS Code cannot download its server. This copies the missing authorities from Windows.
trust_windows_authorities() {
    command -v wget >/dev/null || { say "wget is missing in WSL, VS Code needs it to download its server"; return 0; }
    certificate_ok && return 0
    say "WSL does not trust the certificate of update.code.visualstudio.com, probably the company proxy replaces it"

    local folder file answer="" store=/usr/local/share/ca-certificates
    folder="$(mktemp -d)"
    received_chain >"$folder/chain.pem" || true
    [ -s "$folder/chain.pem" ] || die "the certificate could not be received for checking, see docs/proxy.md"
    run_powershell_part -CaFolder "$(wslpath -w "$folder")" ||
        die "Windows did not confirm the certificate, the details are above. See docs/proxy.md"
    cat /etc/ssl/certs/ca-certificates.crt "$folder"/visualstorm-ca-*.crt >"$folder/all.pem"
    certificate_ok --ca-certificate="$folder/all.pem" ||
        die "the certificates that Windows trusts do not help. Ask your administrator for the certificate of the proxy, see docs/proxy.md"

    say "Windows trusts these authorities, and with them the check passes:"
    for file in "$folder"/visualstorm-ca-*.crt; do
        openssl x509 -in "$file" -noout -subject -fingerprint -sha256 | sed 's/^/      /'
    done
    if [ "$dry_run" = 1 ]; then
        say "the installation will offer to add them to Ubuntu"
        rm -rf "$folder"
        return 0
    fi
    if { : </dev/tty; } 2>/dev/null; then
        printf 'Add them to the trusted certificates of this Ubuntu? sudo will ask for your password. [y/N] '
        read -r answer </dev/tty || answer=""
    fi
    case "$answer" in
        y | Y | yes) ;;
        *) die "not added. To do it yourself: sudo cp $folder/visualstorm-ca-*.crt $store/ && sudo update-ca-certificates" ;;
    esac
    if ! { sudo mkdir -p "$store" && sudo cp "$folder"/visualstorm-ca-*.crt "$store/" && sudo update-ca-certificates; }; then
        die "the certificates were not added, they are in $folder"
    fi
    rm -rf "$folder"
    certificate_ok || die "the certificates were added, but the check still fails"
}

if [ "$os" = wsl ] && [ "$wsl_part" = 0 ] && [ "$manual" = 0 ]; then
    # Company policy has priority over -ExecutionPolicy. This shows the policy that is really in effect.
    policy="$(cd /mnt/c && "$(find_powershell)" -NoProfile -ExecutionPolicy Bypass -Command Get-ExecutionPolicy </dev/null | tr -d '\r')" || policy=""
    case "$policy" in
        AllSigned | Restricted)
            say "your company's PowerShell policy ($policy) does not allow this script, so the Windows part is up to you"
            manual=1 ;;
    esac
fi

if [ "$os" = wsl ] && [ "$wsl_part" = 0 ] && [ "$manual" = 0 ]; then
    [ "$export_mode" = 1 ] || trust_windows_authorities
    set -- -Ai "$ai"
    [ -z "$mode" ] || set -- "$@" -Mode "$mode"
    [ -z "$ghe_url" ] || set -- "$@" -GheUrl "$ghe_url"
    [ -z "$proxy" ] || set -- "$@" -Proxy "$proxy"
    [ -z "$wsl_proxy" ] || set -- "$@" -WslProxy "$wsl_proxy"
    [ "$optional" = 0 ] || set -- "$@" -Optional
    [ "$dry_run" = 0 ] || set -- "$@" -DryRun
    [ "$export_mode" = 0 ] || set -- "$@" -Export
    status=0
    run_powershell_part "$@" || status=$?
    [ "$status" = 0 ] || say "if Windows blocked the script, run this command again with --manual"
    exit "$status"
fi

find_code() {
    local candidate
    if [ "$os" = wsl ]; then
        # Use the Windows version: it is the one that installs extensions into WSL.
        for candidate in \
            "/mnt/c/Program Files/Microsoft VS Code/bin/code" \
            /mnt/c/Users/*/AppData/Local/Programs/"Microsoft VS Code"/bin/code; do
            [ -f "$candidate" ] && { printf '%s' "$candidate"; return; }
        done
    fi
    command -v code 2>/dev/null && return
    candidate="/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"
    [ -x "$candidate" ] && printf '%s' "$candidate"
    return 0
}

# True if version $1 is not lower than $2.
version_ok() {
    awk -v a="$1" -v b="$2" 'BEGIN {
        split(a, x, "."); split(b, y, ".")
        for (i = 1; i <= 3; i++) { if (x[i]+0 > y[i]+0) exit 0; if (x[i]+0 < y[i]+0) exit 1 }
        exit 0
    }'
}

# Identifiers of extensions with the given marks: extensions "ui workspace"
extensions() {
    awk -v want=" $* " '{ sub(/#.*/, "") } NF >= 2 && index(want, " " $1 " ") { print $2 }' \
        "$config/extensions.txt"
}

# Copies a file and keeps the previous version next to it. Identical files are left alone.
install_file() {
    local from="$1" to="$2"
    if [ -f "$to" ] && cmp -s "$from" "$to"; then
        say "unchanged: $to"
        return
    fi
    if [ -f "$to" ]; then
        run cp -p "$to" "$to.bak-$(date +%Y%m%d-%H%M%S)"
    fi
    run mkdir -p "$(dirname "$to")"
    run cp "$from" "$to"
    say "written: $to"
}

# Prints a config file with the selected mode inserted at the @mode line.
# The first and last lines of a mode file are its outer brackets, they are dropped.
render_mode() {
    local part=""
    [ -z "$mode" ] || part="$config/modes/$mode/$1"
    awk -v part="$part" '
        /^  \/\/ @mode/ {
            found = 1
            if (part == "") next
            while ((getline line < part) > 0) { if (n++ > 1) print previous; previous = line }
            next
        }
        { print }
        END { if (!found) exit 1 }
    ' "$config/$1" || die "the @mode line was not found in $1"
}

# Prints settings.json adjusted to the selected mode and AI assistants.
render_settings() {
    local disable=false
    has_ai copilot || disable=true
    render_mode settings.json | awk -v disable="$disable" -v url="$ghe_url" -v proxy="$proxy" '
        /^  "chat\.disableAIFeatures": false,$/ {
            print "  \"chat.disableAIFeatures\": " disable ","
            if (url != "") {
                print "  \"github-enterprise.uris\": [\"" url "\"],"
                print "  \"github.copilot.advanced\": { \"authProvider\": \"github-enterprise\" },"
            }
            if (proxy != "") print "  \"http.proxy\": \"" proxy "\","
            found = 1; next
        }
        { print }
        END { if (!found) exit 1 }
    ' || die "chat.disableAIFeatures was not found in settings.json"
}

if [ "$export_mode" = 1 ]; then
    run mkdir -p "$here/../export"
    for name in settings.json keybindings.json; do
        [ -f "$user_dir/$name" ] || die "file not found: $user_dir/$name"
        run cp "$user_dir/$name" "$here/../export/$name"
    done
    say "copied to export; move what you want to keep into config by hand"
    exit 0
fi

# Prepares the files for the Windows part and prints what to do with them.
print_manual_steps() {
    local folder="$here/../manual" distro="${WSL_DISTRO_NAME:-Ubuntu}" id
    if [ "$dry_run" = 0 ]; then
        mkdir -p "$folder"
        render_settings >"$folder/settings.json"
        render_mode keybindings.json >"$folder/keybindings.json"
        folder="$(wslpath -w "$folder")"
    fi
    cat <<TXT

Do this in Windows:

1. Check the version of VS Code: Help > About. $MIN_VERSION or newer is required.
   Otherwise ask your administrator or see https://code.visualstudio.com/download
2. Open VS Code, press Ctrl+Shift+X and install these extensions, searching by name:
TXT
    for id in $(extensions "windows ui"); do printf '     %s\n' "$id"; done
    cat <<TXT
3. Close VS Code. Press Win+R and open this folder:
     %APPDATA%\\Code\\User
   Rename settings.json and keybindings.json there, if they exist, to keep them.
4. Press Win+R, open the next folder and copy both files from it to the first one:
     $folder
5. Create a shortcut on the desktop (right click > New > Shortcut) with this target.
   Use the path where VS Code is installed:
     "%ProgramFiles%\\Microsoft VS Code\\Code.exe" --remote wsl+$distro

TXT
}

if [ "$manual" = 1 ]; then
    print_manual_steps
    if [ -z "$code_bin" ] && [ -z "$(find_code)" ]; then
        say "after these steps run the same command again to install the extensions for WSL"
        exit 1
    fi
    say "the WSL part is installed now, the steps above can be done afterwards"
fi

# Inside WSL this script gets --wsl-proxy, or --proxy if there is no separate one.
effective_proxy="${wsl_proxy:-$proxy}"
if [ -n "$effective_proxy" ]; then
    export http_proxy="$effective_proxy" https_proxy="$effective_proxy"
    export HTTP_PROXY="$effective_proxy" HTTPS_PROXY="$effective_proxy"
    export no_proxy="${no_proxy:-localhost,127.0.0.1}"
fi

[ -n "$code_bin" ] || code_bin="$(find_code)"
if [ -z "$code_bin" ]; then
    case "$os" in
        mac) die "VS Code was not found. Install it: brew install --cask visual-studio-code" ;;
        wsl) die "VS Code was not found in Windows" ;;
        linux) die "VS Code was not found. Install the package from https://code.visualstudio.com/download" ;;
    esac
fi
say "VS Code: $code_bin"

if [ "$os" = wsl ]; then
    # wsl.conf may contain appendWindowsPath=false, and then WSL has no code command.
    if ! command -v code >/dev/null 2>&1; then
        run mkdir -p "$HOME/.local/bin"
        run ln -sfn "$code_bin" "$HOME/.local/bin/code"
        say "the code command was added to ~/.local/bin"
    fi
    if [ -n "$wsl_proxy" ]; then
        # By default extensions in WSL take the proxy address from Windows. This file overrides it.
        machine="$HOME/.vscode-server/data/Machine/settings.json"
        rendered="$(mktemp)"
        trap 'rm -f "$rendered"' EXIT
        printf '{\n  "http.useLocalProxyConfiguration": false,\n  "http.proxy": "%s"\n}\n' "$wsl_proxy" >"$rendered"
        if [ -s "$machine" ] && ! grep -q '"http.proxy"' "$machine" && grep -q '"' "$machine"; then
            say "$machine has other settings, add these lines to it yourself:"
            cat "$rendered"
        else
            install_file "$rendered" "$machine"
        fi
    fi
    kinds="workspace"
else
    version="$("$code_bin" --version | head -n 1)"
    version_ok "$version" "$MIN_VERSION" || die "VS Code $MIN_VERSION or newer is required, $version is installed"
    rendered="$(mktemp -d)"
    trap 'rm -rf "$rendered"' EXIT
    render_settings >"$rendered/settings.json"
    render_mode keybindings.json >"$rendered/keybindings.json"
    install_file "$rendered/settings.json" "$user_dir/settings.json"
    install_file "$rendered/keybindings.json" "$user_dir/keybindings.json"
    kinds="ui workspace"
fi
has_ai claude && kinds="$kinds claude"
has_ai local && kinds="$kinds local"
[ "$optional" = 1 ] && kinds="$kinds optional"

# The PHP language server runs next to the code, so its settings are here on every system.
install_file "$config/phpantom.toml" "${XDG_CONFIG_HOME:-$HOME/.config}/phpantom_lsp/.phpantom.toml"

failed=""
set --
for id in $(extensions "$kinds"); do set -- "$@" "$id"; done
# Our own extension, see extension/. It is not in the marketplace.
set -- "$@" "$(cd "$here/../extension" && pwd)/visualstorm.vsix"
for id in "$@"; do
    say "extension $id"
    # The marketplace request fails now and then, so try up to three times.
    for attempt in 1 2 3; do
        # </dev/null: otherwise code in WSL may consume the standard input of this script.
        run "$code_bin" --install-extension "$id" --force </dev/null && break
        if [ "$attempt" = 3 ]; then failed="$failed $id"; else sleep 2; fi
    done
done

[ -z "$failed" ] || die "failed to install:$failed"
say "done"
[ "$manual" = 0 ] || say "now do the Windows part, the steps are printed above"
