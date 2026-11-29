param(
    [ValidateSet('im_select', 'winime', 'wsl_winime')][string]$Driver,
    [int]$Attempt = 1
)
$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
$output = Join-Path $root '.dev/native'
New-Item -ItemType Directory -Force $output | Out-Null
$report = Join-Path $output "$Driver-$Attempt.json"
Start-Transcript -Path (Join-Path $output "$Driver-$Attempt-launcher.log") -Force | Out-Null
try {
    $env:IMSELECT_TRACE = Join-Path $output "$Driver-$Attempt-trace.jsonl"
    Write-Host "$(Get-Date -Format o) start driver=$Driver attempt=$Attempt launcher=$PID session=$((Get-Process -Id $PID).SessionId)"
    Write-Host "OS: $([Environment]::OSVersion.VersionString); PowerShell: $($PSVersionTable.PSVersion)"
    Get-WinUserLanguageList | Format-List
    Get-WinDefaultInputMethodOverride | Format-List
    if ($env:IMSELECT_TEST_TIP) { Write-Host "Expected input profile: $env:IMSELECT_TEST_TIP" }
    Get-Process -Name ctfmon, TextInputHost, conhost, WindowsTerminal -ErrorAction SilentlyContinue |
        Select-Object Id, ProcessName, SessionId, MainWindowHandle, MainWindowTitle | Format-Table -AutoSize
    if (Test-Path $report) { Remove-Item $report }
    $control = Join-Path $root 'tests/native/windows-control.ps1'
    $title = "imselect-native-$Driver-$Attempt"
    $env:IMSELECT_TEST_DRIVER = $Driver
    $env:IMSELECT_TEST_OBSERVER = ConvertTo-Json -Compress @('powershell.exe', '-NoProfile', '-NonInteractive', '-File', $control, $Driver)
    $env:IMSELECT_TEST_REPORT = $report
    if ($Driver -eq 'wsl_winime') {
        # The Linux Neovim and Windows PowerShell communicate through genuine WSL interop.
        $linuxRoot = & wsl.exe -d imselect-test --exec wslpath -a $root.Replace('\', '/')
        if ($LASTEXITCODE -ne 0 -or -not $linuxRoot) { throw 'Cannot translate the checkout path into WSL' }
        $linuxRoot = $linuxRoot.Trim()
        $linuxReport = & wsl.exe -d imselect-test --exec wslpath -a $report.Replace('\', '/')
        if ($LASTEXITCODE -ne 0) { throw 'Cannot translate the checkout path into WSL' }
        $linuxReport = $linuxReport.Trim()
        $env:WSLENV = 'IMSELECT_TEST_DRIVER:IMSELECT_TEST_OBSERVER:IMSELECT_TEST_REPORT:IMSELECT_TRACE/p:IMSELECT_TEST_TIP'
        $env:IMSELECT_TEST_REPORT = $linuxReport
        $process = Start-Process -PassThru wsl.exe -ArgumentList @('-d', 'imselect-test', '--cd', "`"$linuxRoot`"", '--', 'nvim', '-n', '-i', 'NONE', '-u', 'NONE', '--cmd', "`"set title titlestring=$title`"", '-c', '"luafile tests/native/state.lua"')
    } else {
        $process = Start-Process -PassThru (Get-Command nvim).Source -ArgumentList @('-n', '-i', 'NONE', '-u', 'NONE', '--cmd', "`"set title titlestring=$title`"", '-c', '"luafile tests/native/state.lua"')
    }
    Write-Host "$(Get-Date -Format o) launched pid=$($process.Id) title=$title trace=$env:IMSELECT_TRACE"
    try {
        $shell = New-Object -ComObject WScript.Shell
        $focused = $false
        for ($focusAttempt = 0; $focusAttempt -lt 20; $focusAttempt++) {
            $activated = $shell.AppActivate($title)
            Write-Host "$(Get-Date -Format o) focus attempt=$focusAttempt activated=$activated exited=$($process.HasExited)"
            if ($activated) { $focused = $true; break }
            if ($process.HasExited) { break }
            Start-Sleep -Milliseconds 100
        }
        if (-not $focused) { throw 'Runner cannot focus a real terminal; an interactive desktop is required' }
        if (-not $process.WaitForExit(120000)) { throw 'Native driver test timed out' }
        Write-Host "$(Get-Date -Format o) exited code=$($process.ExitCode)"
        if (-not (Test-Path $report)) { throw 'Native test produced no result' }
        $result = Get-Content -Raw $report | ConvertFrom-Json
        $result | ConvertTo-Json -Depth 6
        if (-not $result.passed) { throw $result.error }
        if ($process.ExitCode -ne 0) { throw "Terminal exited with code $($process.ExitCode)" }
    } finally {
        if (-not $process.HasExited) { Stop-Process -Id $process.Id -Force }
    }

} finally {
    Write-Host "$(Get-Date -Format o) diagnostics"
    Get-CimInstance Win32_Process | Where-Object {
        $_.Name -match '^(nvim|wsl|powershell|conhost|WindowsTerminal|ctfmon|TextInputHost)\.exe$'
    } | Select-Object Name, ProcessId, ParentProcessId, SessionId, CommandLine | Format-List
    if (Test-Path $env:IMSELECT_TRACE) { Get-Content $env:IMSELECT_TRACE }
    Stop-Transcript | Out-Null
}
