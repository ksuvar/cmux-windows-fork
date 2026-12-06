# Auto-updater for the unofficial cmux-tui Windows build.
#   update.ps1             check for a newer release and install it silently
#   update.ps1 -Register   create the daily scheduled task (run by the installer)
#   update.ps1 -Unregister remove it (run by the uninstaller)
param([switch]$Register, [switch]$Unregister)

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

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $headers = @{ 'User-Agent' = 'cmux-tui-windows-updater'; 'Accept' = 'application/vnd.github+json' }
    $release = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" -Headers $headers

    $installed = ''
    $versionFile = Join-Path $AppDir 'VERSION.txt'
    if (Test-Path $versionFile) { $installed = (Get-Content $versionFile -Raw).Trim() }
    if ($release.tag_name -eq $installed) { Write-Log "up to date ($installed)"; exit 0 }

    # Never kill a running session to update; try again next time.
    if (Get-Process -Name 'cmux-tui' -ErrorAction SilentlyContinue) {
        Write-Log "update $($release.tag_name) available, cmux-tui is running, will retry later"
        exit 0
    }

    $setup = $release.assets | Where-Object name -eq 'cmux-tui-windows-x64-setup.exe'
    $sums = $release.assets | Where-Object name -eq 'SHA256SUMS.txt'
    if (-not $setup -or -not $sums) { throw "release $($release.tag_name) is missing the installer or SHA256SUMS.txt" }

    $tmp = Join-Path ([IO.Path]::GetTempPath()) "cmux-tui-update-$([guid]::NewGuid())"
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        $exe = Join-Path $tmp $setup.name
        Invoke-WebRequest $setup.browser_download_url -OutFile $exe -UseBasicParsing -Headers $headers
        $expected = ((Invoke-WebRequest $sums.browser_download_url -UseBasicParsing -Headers $headers).Content -split "`n" |
            Where-Object { $_ -match [regex]::Escape($setup.name) } | Select-Object -First 1) -replace '\s.*$', ''
        $actual = (Get-FileHash $exe -Algorithm SHA256).Hash
        if (-not $expected -or $actual -ne $expected.ToUpper()) { throw "checksum mismatch for $($setup.name)" }

        $p = Start-Process $exe -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -Wait -PassThru
        if ($p.ExitCode -ne 0) { throw "installer exited with code $($p.ExitCode)" }
        Write-Log "updated $installed -> $($release.tag_name)"
    } finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
} catch {
    Write-Log "update failed: $($_.Exception.Message)"
    exit 1
}
