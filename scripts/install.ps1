#requires -Version 5.1
<#
.SYNOPSIS
    Installs the PhpStorm-like VS Code profile on Windows and the extensions inside WSL.
.DESCRIPTION
    1. Uses the installed VS Code. Installs it for the current user only if it is missing or too old.
    2. Backs up settings.json and keybindings.json next to the originals and installs the new ones.
    3. Installs extensions: appearance in Windows, the rest in WSL through install.sh.
    4. Adds the "VS Code (WSL)" shortcut to the Start menu.
.PARAMETER Ai
    AI assistants, comma separated: copilot (default), claude, local (Twinny and Ollama), none.
    copilot and local cannot be combined.
.PARAMETER Mode
    Personal preferences on top of the common profile, a folder in config\modes: alex.
.PARAMETER GheUrl
    Address of your company on GHE.com, such as https://octocorp.ghe.com. Only for Copilot accounts that live there.
    Accounts on github.com, including Enterprise Managed Users, do not need it.
.PARAMETER Proxy
    Proxy for VS Code and for the downloads of this script, such as http://127.0.0.1:3128.
.PARAMETER WslProxy
    Proxy inside WSL, if its address differs from -Proxy.
.PARAMETER CaFolder
    Only check whether Windows trusts the certificates from the file chain.pem in this folder,
    and save their authorities there. Used by install.sh.
.PARAMETER Repo
    Folder of the repository, if this script runs from a copy. Used by install.sh.
.PARAMETER Optional
    Also install the extensions marked optional.
.PARAMETER DryRun
    Show the actions without changing anything.
.PARAMETER Export
    Copy the current VS Code settings to export to compare them with the repository.
.PARAMETER Shortcut
    Only create the Start menu shortcut.
.PARAMETER Distro
    WSL distribution name. Taken from the script path by default, otherwise the default distribution.
#>
[CmdletBinding()]
param(
    [string[]]$Ai = @('copilot'),
    [string]$Mode,
    [string]$GheUrl,
    [string]$Proxy,
    [string]$WslProxy,
    [string]$CaFolder,
    [string]$Repo,
    [switch]$Optional,
    [switch]$DryRun,
    [switch]$Export,
    [switch]$Shortcut,
    [string]$Distro
)

$ErrorActionPreference = 'Stop'
$env:NODE_NO_WARNINGS = '1' # the code command prints warnings that only its developers need
# For this version and newer every extension has a suitable release, VS Code picks it by itself.
$MinVersion = [version]'1.89.0'

if (-not $Repo) { $Repo = Split-Path $PSScriptRoot -Parent }
$config = Join-Path $Repo 'config'
$userDir = Join-Path $env:APPDATA 'Code\User'

# With powershell -File the list arrives as one string.
$Ai = @(($Ai -join ',').ToLower() -split '[,\s]+' | Where-Object { $_ })
foreach ($name in $Ai) {
    if ('copilot', 'claude', 'local', 'none' -notcontains $name) { throw "Unknown AI assistant: $name" }
}
if ($Ai -contains 'copilot' -and $Ai -contains 'local') { throw 'copilot and local cannot be combined: both use Ctrl+I and suggest code as you type' }
$GheUrl = "$GheUrl".TrimEnd('/')
if ($GheUrl -and $GheUrl -notmatch '^https://[A-Za-z0-9.-]+$') { throw "Not a valid address: $GheUrl" }
if ($GheUrl -and $Ai -notcontains 'copilot') { throw '-GheUrl makes sense only with -Ai copilot' }

foreach ($url in $Proxy, $WslProxy) {
    if ($url -and $url -notmatch '^https?://[A-Za-z0-9.-]+(:[0-9]+)?/?$') {
        throw "Not a valid proxy address (a password does not belong here): $url"
    }
}
if ($Mode -and ($Mode -notmatch '^[A-Za-z0-9_-]+$' -or -not (Test-Path -LiteralPath (Join-Path $config "modes\$Mode")))) {
    throw "Unknown mode: $Mode"
}

function Say([string]$Text) { Write-Host "==> $Text" -ForegroundColor Cyan }

function Step([string]$Text, [scriptblock]$Action) {
    if ($DryRun) { Write-Host "    [dry-run] $Text" } else { Say $Text; & $Action }
}

# Tries to reach the VS Code sites without signing in to the proxy, as code.cmd does.
# Returns an empty string on success, otherwise the reason. An empty address means no proxy.
function Test-Proxy([string]$Address) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    foreach ($site in 'https://update.code.visualstudio.com/', 'https://marketplace.visualstudio.com/') {
        $request = [Net.WebRequest]::Create($site)
        $request.Method = 'HEAD'
        $request.Timeout = 10000
        $request.Proxy = if ($Address) { New-Object Net.WebProxy $Address } else { New-Object Net.WebProxy }
        try {
            $request.GetResponse().Close()
        } catch {
            $failure = $_.Exception.GetBaseException()
            # Any answer from the site itself means that the proxy let the request through.
            $answered = $failure -is [Net.WebException] -and $failure.Response -and [int]$failure.Response.StatusCode -ne 407
            if (-not $answered) { return $failure.Message }
        }
    }
    return ''
}

# Chooses a proxy for the downloads of this script. The VS Code window does not need it: it signs in by itself.
function Set-DownloadProxy {
    $site = [Uri]'https://update.code.visualstudio.com/'
    $system = [Net.WebRequest]::GetSystemWebProxy().GetProxy($site)
    $system = if ($system -and $system -ne $site) { $system.AbsoluteUri } else { '' }

    $candidates = if ($Proxy) { @($Proxy) } else {
        @($env:HTTPS_PROXY, $env:HTTP_PROXY, $system, 'http://127.0.0.1:3128') # the last one is the default address of Px
    }
    $tried = @()
    foreach ($address in $candidates) {
        if ($tried -contains "$address") { continue }
        $tried += "$address"
        $name = if ($address) { $address -replace '//[^/@]*@', '//' } else { 'no proxy' }
        $failure = Test-Proxy $address
        if ($failure) { Write-Host "    $name does not work: $failure"; continue }
        Say "Downloading through: $name"
        $env:HTTP_PROXY = $address
        $env:HTTPS_PROXY = $address
        if ($address) {
            $script:PSDefaultParameterValues = @{
                'Invoke-RestMethod:Proxy' = $address
                'Invoke-WebRequest:Proxy' = $address
            }
        }
        return
    }
    throw 'No working proxy was found. Start Px and pass its address: install.sh --proxy http://127.0.0.1:PORT (the port is in px.ini)'
}

# Returns the newest installation with a working code.cmd: leftovers of old installations do not have one.
function Find-Code {
    $roots = @(
        (Join-Path $env:ProgramFiles 'Microsoft VS Code'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Microsoft VS Code')
    )
    $found = foreach ($root in $roots) {
        $cmd = Join-Path $root 'bin\code.cmd'
        $exe = Join-Path $root 'Code.exe'
        if ((Test-Path -LiteralPath $cmd) -and (Test-Path -LiteralPath $exe)) {
            [pscustomobject]@{
                Cmd     = $cmd
                Exe     = $exe
                Version = [version](Get-Item -LiteralPath $exe).VersionInfo.ProductVersion
            }
        }
    }
    $found | Sort-Object Version -Descending | Select-Object -First 1
}

# Downloads the official installer, checks its hash and signature, and runs it.
# This is the edition for one user: it needs no administrator rights and does not touch the one for all users.
function Install-Code {
    if (Get-Process -Name Code -ErrorAction SilentlyContinue) {
        throw 'VS Code is running. Save your work, close it and run the script again.'
    }
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'x64' }
    $platform = "win32-$arch-user"
    $release = Invoke-RestMethod "https://update.code.visualstudio.com/api/update/$platform/stable/latest"
    $installer = Join-Path $env:TEMP "vscode-$($release.productVersion)-$platform.exe"

    Say "Downloading VS Code $($release.productVersion)"
    $ProgressPreference = 'SilentlyContinue' # PowerShell 5.1 downloads many times slower with the progress bar
    Invoke-WebRequest $release.url -OutFile $installer -UseBasicParsing

    if ((Get-FileHash -LiteralPath $installer -Algorithm SHA256).Hash -ne $release.sha256hash) {
        throw "Installer hash does not match: $installer"
    }
    $signature = Get-AuthenticodeSignature -LiteralPath $installer
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
        throw "Installer signature is not valid: $installer"
    }

    $start = @{
        FilePath     = $installer
        ArgumentList = '/VERYSILENT', '/NORESTART', '/MERGETASKS=!runcode'
        Wait         = $true
        PassThru     = $true
    }
    try {
        $process = Start-Process @start
    } catch {
        throw "Windows did not allow the VS Code installer to run: $($_.Exception.Message) Ask your administrator to install VS Code $MinVersion or newer."
    }
    if ($process.ExitCode -ne 0) { throw "The installer exited with code $($process.ExitCode)" }
    Remove-Item -LiteralPath $installer
}

# Copies a file and keeps the previous version next to it. Identical files are left alone.
function Install-File([string]$From, [string]$To) {
    if (Test-Path -LiteralPath $To) {
        if ((Get-FileHash -LiteralPath $From).Hash -eq (Get-FileHash -LiteralPath $To).Hash) {
            Say "Unchanged: $To"
            return
        }
        $backup = "$To.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
        Step "Backing up the previous file as $backup" { Copy-Item -LiteralPath $To -Destination $backup }
    }
    Step "Writing $To" {
        New-Item -ItemType Directory -Force -Path (Split-Path $To -Parent) | Out-Null
        Copy-Item -LiteralPath $From -Destination $To -Force
    }
}

# Returns a config file with the selected mode inserted at the @mode line.
# The first and last lines of a mode file are its outer brackets, they are dropped.
function Get-Config([string]$Name) {
    $found = $false
    $lines = foreach ($line in [IO.File]::ReadAllLines((Join-Path $config $Name))) {
        if ($line -notmatch '^  // @mode') { $line; continue }
        $found = $true
        if ($Mode) {
            $part = [IO.File]::ReadAllLines((Join-Path $config "modes\$Mode\$Name"))
            $part[1..($part.Count - 2)]
        }
    }
    if (-not $found) { throw "The @mode line was not found in $Name" }
    return ($lines -join "`n") + "`n"
}

# Returns settings.json adjusted to the selected mode and AI assistants.
function Get-Settings {
    $text = Get-Config 'settings.json'
    $line = '  "chat.disableAIFeatures": false,'
    if (-not $text.Contains($line)) { throw 'chat.disableAIFeatures was not found in settings.json' }
    $new = $line
    if ($Ai -notcontains 'copilot') { $new = '  "chat.disableAIFeatures": true,' }
    if ($GheUrl) {
        $new += "`n  `"github-enterprise.uris`": [`"$GheUrl`"],"
        $new += "`n  `"github.copilot.advanced`": { `"authProvider`": `"github-enterprise`" },"
    }
    if ($Proxy) { $new += "`n  `"http.proxy`": `"$Proxy`"," }
    return $text.Replace($line, $new)
}

function Install-Text([string]$Text, [string]$To) {
    $path = Join-Path $env:TEMP "visualstorm-$PID.json"
    [IO.File]::WriteAllText($path, $Text) # UTF-8 without BOM
    try { Install-File $path $To } finally { Remove-Item -LiteralPath $path }
}

function Get-ExtensionIds([string[]]$Kinds) {
    foreach ($line in Get-Content -LiteralPath (Join-Path $config 'extensions.txt') -Encoding UTF8) {
        $fields = @(($line -replace '#.*', '').Trim() -split '\s+')
        if ($fields.Count -ge 2 -and $Kinds -contains $fields[0]) { $fields[1] }
    }
}

# Splits a path like \\wsl$\Ubuntu\home\... into the distribution and the Linux path.
# Also understands a mapped drive (such as U:) that points there.
function Resolve-WslPath([string]$Path) {
    if ($Path -match '^([A-Za-z]):\\(.*)$') {
        $rest = $Matches[2]
        $drive = Get-PSDrive -Name $Matches[1] -ErrorAction SilentlyContinue
        if ($drive -and "$($drive.DisplayRoot)".StartsWith('\\')) {
            $Path = "$($drive.DisplayRoot)".TrimEnd("\", [char]0) + '\' + $rest
        }
    }
    if ($Path -match '^\\\\(?:wsl\$|wsl\.localhost)\\([^\\]+)\\(.*)$') {
        return [pscustomobject]@{ Distro = $Matches[1]; Linux = '/' + $Matches[2].Replace('\', '/') }
    }
}

# Creates a Start menu shortcut that opens an empty window already connected to WSL.
function Install-Shortcut([string]$Exe, [string]$DistroName) {
    $path = Join-Path ([Environment]::GetFolderPath('Programs')) 'VS Code (WSL).lnk'
    Step "Start menu shortcut: $path" {
        $link = (New-Object -ComObject WScript.Shell).CreateShortcut($path)
        $link.TargetPath = $Exe
        $link.Arguments = "--remote wsl+$DistroName"
        $link.WorkingDirectory = Split-Path $Exe -Parent
        $link.IconLocation = "$Exe,0"
        $link.Description = "VS Code connected to WSL: $DistroName"
        $link.Save()
    }
}

$script = Join-Path $Repo 'scripts\install.sh'
$wslPath = Resolve-WslPath $script
if ($wslPath -and -not $Distro) { $Distro = $wslPath.Distro }

if ($Shortcut) {
    $code = Find-Code
    if (-not $code) { throw 'VS Code was not found' }
    if (-not $Distro) { throw 'Specify the WSL distribution: -Distro NAME' }
    Install-Shortcut $code.Exe $Distro
    return
}

if ($Export) {
    $exportDir = Join-Path $Repo 'export'
    Step "Creating $exportDir" { New-Item -ItemType Directory -Force -Path $exportDir | Out-Null }
    foreach ($name in 'settings.json', 'keybindings.json') {
        $from = Join-Path $userDir $name
        Step "Copying $from to $exportDir" { Copy-Item -LiteralPath $from -Destination (Join-Path $exportDir $name) -Force }
    }
    Say 'Move what you want to keep into config by hand'
    return
}

# Reads chain.pem: the certificate of a site, then the intermediate ones the site or the proxy has sent.
# If Windows trusts the site, saves every authority up to the root, each to its own file.
function Export-Authorities([string]$Folder) {
    $pem = [IO.File]::ReadAllText((Join-Path $Folder 'chain.pem'))
    $pattern = '-----BEGIN CERTIFICATE-----([^-]+)-----END CERTIFICATE-----'
    $certificates = @(foreach ($match in [regex]::Matches($pem, $pattern)) {
        New-Object Security.Cryptography.X509Certificates.X509Certificate2 @(, [Convert]::FromBase64String($match.Groups[1].Value))
    })
    if (-not $certificates) { throw 'chain.pem has no certificates' }

    $chain = New-Object Security.Cryptography.X509Certificates.X509Chain
    $chain.ChainPolicy.RevocationMode = 'NoCheck'
    # Intermediate certificates are usually not in the Windows store, the site sends them.
    foreach ($certificate in $certificates) { [void]$chain.ChainPolicy.ExtraStore.Add($certificate) }
    $trusted = $chain.Build($certificates[0])
    if (-not $trusted) {
        Write-Host 'Windows does not trust this chain:'
        foreach ($element in $chain.ChainElements) {
            $status = @($element.ChainElementStatus | ForEach-Object { $_.Status }) -join ', '
            Write-Host "  $($element.Certificate.Subject)"
            Write-Host "    issued by: $($element.Certificate.Issuer)"
            if ($status) { Write-Host "    problem: $status" }
        }
        throw "Windows does not trust the certificate: $(@($chain.ChainStatus | ForEach-Object { $_.Status }) -join ', ')"
    }
    $number = 0
    foreach ($element in @($chain.ChainElements | Select-Object -Skip 1)) {
        $number++
        $body = [Convert]::ToBase64String($element.Certificate.RawData, 'InsertLineBreaks').Replace("`r", '')
        $text = "-----BEGIN CERTIFICATE-----`n$body`n-----END CERTIFICATE-----`n"
        [IO.File]::WriteAllText((Join-Path $Folder "visualstorm-ca-$number.crt"), $text)
    }
}

if ($CaFolder) {
    Export-Authorities $CaFolder
    return
}

if (-not $DryRun) { Set-DownloadProxy }

# 1. The editor itself
$code = Find-Code
if (-not $code -or $code.Version -lt $MinVersion) {
    $current = if ($code) { "$($code.Version) is installed" } else { 'it is not installed' }
    Say "VS Code $MinVersion or newer is required, $current"
    Step 'Downloading and installing the latest VS Code for the current user' { Install-Code }
    if (-not $DryRun) { $code = Find-Code }
    if (-not $code -and -not $DryRun) { throw 'VS Code was not found after installation' }
}
$codeCmd = if ($code) { $code.Cmd } else { 'code.cmd' }
Say "VS Code: $codeCmd$(if ($code) { ", version $($code.Version)" })"

# 2. Settings
Install-Text (Get-Settings) (Join-Path $userDir 'settings.json')
Install-Text (Get-Config 'keybindings.json') (Join-Path $userDir 'keybindings.json')

# The code command knows only the authorities built into it, not the ones of your company.
# This gives it the roots that Windows trusts, for the time of this script.
function New-RootsFile {
    $path = Join-Path $env:TEMP "visualstorm-roots-$PID.pem"
    $blocked = @(Get-ChildItem Cert:\LocalMachine\Disallowed, Cert:\CurrentUser\Disallowed -ErrorAction SilentlyContinue | ForEach-Object { $_.Thumbprint })
    $roots = Get-ChildItem Cert:\LocalMachine\Root, Cert:\CurrentUser\Root -ErrorAction SilentlyContinue |
        Where-Object { $blocked -notcontains $_.Thumbprint -and $_.NotAfter -gt (Get-Date) } |
        Sort-Object Thumbprint -Unique
    $text = foreach ($root in $roots) {
        '-----BEGIN CERTIFICATE-----'
        [Convert]::ToBase64String($root.RawData, 'InsertLineBreaks').Replace("`r", '')
        '-----END CERTIFICATE-----'
    }
    [IO.File]::WriteAllText($path, ($text -join "`n") + "`n")
    return $path
}

# 3. Extensions in Windows
$rootsFile = ''
if (-not $DryRun -and -not $env:NODE_EXTRA_CA_CERTS) {
    $rootsFile = New-RootsFile
    $env:NODE_EXTRA_CA_CERTS = $rootsFile
}
$failed = @()
foreach ($id in Get-ExtensionIds 'windows', 'ui') {
    Step "Extension $id" {
        # The marketplace request fails now and then, so try up to three times.
        foreach ($attempt in 1..3) {
            & $codeCmd --install-extension $id --force
            if ($LASTEXITCODE -eq 0) { break }
            Start-Sleep -Seconds 2
        }
        if ($LASTEXITCODE -ne 0) { $script:failed += $id }
    }
}

if ($rootsFile) {
    Remove-Item -LiteralPath $rootsFile -ErrorAction SilentlyContinue
    Remove-Item Env:NODE_EXTRA_CA_CERTS
}

# 4. Extensions in WSL
if ($wslPath) {
    $linuxScript = $wslPath.Linux
} else {
    # The repository is on a Windows drive: C:\x\y -> /mnt/c/x/y
    $linuxScript = '/mnt/' + $script.Substring(0, 1).ToLower() + $script.Substring(2).Replace('\', '/')
}
$wslArgs = @()
if ($Distro) { $wslArgs += '-d', $Distro }
$wslArgs += '--', 'bash', $linuxScript, '--wsl-part', '--ai', ($Ai -join ',')
if ($Proxy) { $wslArgs += '--proxy', $Proxy }
if ($WslProxy) { $wslArgs += '--wsl-proxy', $WslProxy }
if ($Optional) { $wslArgs += '--optional' }
if ($DryRun) { $wslArgs += '--dry-run' }

if (Get-Command wsl.exe -ErrorAction SilentlyContinue) {
    Say "Extensions in WSL: wsl.exe $wslArgs"
    $previous = [Console]::OutputEncoding
    try {
        [Console]::OutputEncoding = [Text.Encoding]::UTF8
        & wsl.exe @wslArgs
        if ($LASTEXITCODE -ne 0) { $failed += 'WSL (see the messages above)' }
    } finally {
        [Console]::OutputEncoding = $previous
    }
} else {
    Write-Warning 'WSL was not found, the PHP and frontend extensions were not installed.'
}

# 5. Shortcut
if ($code -and $Distro) {
    Install-Shortcut $code.Exe $Distro
} elseif (-not $Distro) {
    Write-Warning 'The shortcut was not created: run the script again with -Shortcut -Distro NAME.'
}

if ($failed) { throw "Failed to install: $($failed -join ', ')" }
Say 'Done'
