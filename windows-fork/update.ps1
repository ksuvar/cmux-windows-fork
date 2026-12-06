# Auto-updater for the unofficial cmux-tui Windows build.
#   update.ps1             check for a newer release and install it silently (scheduled task)
#   update.ps1 -Launch     ask "update available?" if there is one, then start cmux-tui (shortcuts)
#   update.ps1 -Check      ask "update available?" or say it is up to date
#   update.ps1 -Register   create the daily scheduled task (run by the installer)
#   update.ps1 -Unregister remove it (run by the uninstaller)
param([switch]$Launch, [switch]$Check, [switch]$Register, [switch]$Unregister)

$ErrorActionPreference = 'Stop'
$Repo = 'ksuvar/cmux-windows-fork'
$TaskName = 'cmux-tui updater'
$AppDir = $PSScriptRoot
$Log = Join-Path $AppDir 'update.log'

function Write-Log($msg) {
    try { Add-Content -Path $Log -Value "$(Get-Date -Format s) $msg" } catch {}
}

if ($Unregister) {
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    exit 0
}

if ($Register) {
    # conhost --headless keeps PowerShell from flashing a console window.
    $action = New-ScheduledTaskAction -Execute "$env:WINDIR\System32\conhost.exe" `
        -Argument "--headless powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    $trigger = New-ScheduledTaskTrigger -Daily -At 12:00
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries `
        -DontStopIfGoingOnBatteries -RunOnlyIfNetworkAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 30)
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $settings `
        -Description 'Installs new releases of the unofficial cmux-tui Windows build.' -Force | Out-Null
    exit 0
}

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$headers = @{ 'User-Agent' = 'cmux-tui-windows-updater'; 'Accept' = 'application/vnd.github+json' }
$installed = ''
$versionFile = Join-Path $AppDir 'VERSION.txt'
if (Test-Path $versionFile) { $installed = (Get-Content $versionFile -Raw).Trim() }

function Get-LatestRelease {
    Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" -Headers $headers -TimeoutSec 8
}

function Install-Release($release, [switch]$ShowProgress) {
    $setup = $release.assets | Where-Object name -eq 'cmux-tui-windows-x64-setup.exe'
    $sums = $release.assets | Where-Object name -eq 'SHA256SUMS.txt'
    if (-not $setup -or -not $sums) { throw "release $($release.tag_name) is missing the installer or SHA256SUMS.txt" }

    $tmp = Join-Path ([IO.Path]::GetTempPath()) "cmux-tui-update-$([guid]::NewGuid())"
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        $exe = Join-Path $tmp $setup.name
        Invoke-WebRequest $setup.browser_download_url -OutFile $exe -UseBasicParsing -Headers $headers
        # Saved to a file: PowerShell 5.1 returns octet-stream downloads as bytes, not text.
        $sumsFile = Join-Path $tmp 'SHA256SUMS.txt'
        Invoke-WebRequest $sums.browser_download_url -OutFile $sumsFile -UseBasicParsing -Headers $headers
        $expected = (Get-Content $sumsFile | Where-Object { $_ -match [regex]::Escape($setup.name) } |
            Select-Object -First 1) -replace '\s.*$', ''
        $actual = (Get-FileHash $exe -Algorithm SHA256).Hash
        if (-not $expected -or $actual -ne $expected.ToUpper()) { throw "checksum mismatch for $($setup.name)" }

        $mode = if ($ShowProgress) { '/SILENT' } else { '/VERYSILENT' }
        $p = Start-Process $exe -ArgumentList $mode, '/SUPPRESSMSGBOXES', '/NORESTART' -Wait -PassThru
        if ($p.ExitCode -ne 0) { throw "installer exited with code $($p.ExitCode)" }
        Write-Log "updated $installed -> $($release.tag_name)"
    } finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# -Launch (desktop/Start menu shortcut): offer a pending update, then start cmux-tui.
# -Check ("Check for updates" shortcut): same dialog, but also says when it is up to date.
if ($Launch -or $Check) {
    Add-Type -AssemblyName System.Windows.Forms
    $title = 'cmux-tui'
    try {
        $release = Get-LatestRelease
        if ($release.tag_name -ne $installed) {
            if (Get-Process -Name 'cmux-tui' -ErrorAction SilentlyContinue) {
                if ($Check) { [Windows.Forms.MessageBox]::Show("Update $($release.tag_name) is available.`n`nClose all cmux-tui windows, then check again to install it.", $title) | Out-Null }
            } else {
                $answer = [Windows.Forms.MessageBox]::Show(
                    "An update is available.`n`nInstalled:  $installed`nNew:  $($release.tag_name)`n`nInstall it now?",
                    "$title - update available", 'YesNo', 'Information')
                if ($answer -eq 'Yes') { Install-Release $release -ShowProgress }
            }
        } elseif ($Check) {
            [Windows.Forms.MessageBox]::Show("cmux-tui is up to date ($installed).", $title) | Out-Null
        }
    } catch {
        Write-Log "update check failed: $($_.Exception.Message)"
        if ($Check) { [Windows.Forms.MessageBox]::Show("Could not check for updates:`n$($_.Exception.Message)", $title, 'OK', 'Warning') | Out-Null }
    }
    if ($Launch) { Start-Process (Join-Path $AppDir 'cmux-tui.exe') -WorkingDirectory $env:USERPROFILE }
    exit 0
}

# Scheduled background run: install silently, but never kill a running session.
try {
    $release = Get-LatestRelease
    if ($release.tag_name -eq $installed) { Write-Log "up to date ($installed)"; exit 0 }
    if (Get-Process -Name 'cmux-tui' -ErrorAction SilentlyContinue) {
        Write-Log "update $($release.tag_name) available, cmux-tui is running, will retry later"
        exit 0
    }
    Install-Release $release
} catch {
    Write-Log "update failed: $($_.Exception.Message)"
    exit 1
}
