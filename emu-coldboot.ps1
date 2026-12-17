param([int]$Minutes = 30, [int]$BootTimeoutSec = 240)

$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { "$env:LOCALAPPDATA\Android\Sdk" }
$adb = "$sdk\platform-tools\adb.exe"
$emu = "$sdk\emulator\emulator.exe"
foreach ($exe in $adb, $emu) { if (-not (Test-Path $exe)) { Write-Host "[FATAL] not found: $exe" -ForegroundColor Red; exit 1 } }

$logFile = Join-Path $PSScriptRoot 'emu-coldboot.log'
$targets = @{}

function Write-Log([string]$Tag, [string]$Msg, [string]$Color = 'Green') {
    $line = '[{0}] [{1}] {2}' -f (Get-Date -Format 'HH:mm:ss'), $Tag.PadRight(5), $Msg
    Write-Host $line -ForegroundColor $Color
    Add-Content -Path $logFile -Value ((Get-Date -Format 'yyyy-MM-dd ') + $line)
}

function Get-Running {
    $found = @{}
    foreach ($row in & $adb devices) {
        if ($row -match '^emulator-(\d+)\s') {
            $port = [int]$Matches[1]
            $name = & $adb -s "emulator-$port" emu avd name 2>$null | Select-Object -First 1
            if ($name -and $name -notmatch '^(OK|KO)') { $found[$name.Trim()] = $port }
        }
    }
    $found
}

function Restart-Avd([string]$Name, [int]$Port) {
    $serial = "emulator-$Port"
    $clock = [Diagnostics.Stopwatch]::StartNew()

    if ((Get-Running).ContainsKey($Name)) {
        Write-Log 'KILL' "terminating $Name @ $serial" 'Red'
        & $adb -s $serial emu kill *> $null
        for ($i = 0; (Get-Running).ContainsKey($Name); $i++) {
            if ($i -ge 30) { Write-Log 'FAIL' "$Name refused to die, skipping this cycle" 'Red'; return }
            Start-Sleep 2
        }
        Start-Sleep 5
        Write-Log 'DEAD' "$Name flatlined" 'DarkRed'
    }

    Write-Log 'INJCT' "cold boot payload -> $Name on port $Port" 'Cyan'
    Start-Process $emu -WindowStyle Hidden -ArgumentList '-avd', $Name, '-port', $Port, '-no-snapshot-load', '-qt-hide-window', '-grpc', ($Port + 3000), '-grpc-use-token', '-idle-grpc-timeout', '300'

    while ($clock.Elapsed.TotalSeconds -lt $BootTimeoutSec) {
        $booted = (& $adb -s $serial shell getprop sys.boot_completed 2>$null) -join ''
        if ($booted.Trim() -eq '1') {
            Write-Progress -Activity "BREACHING $Name" -Completed
            Write-Log 'ROOT' ("ACCESS GRANTED :: {0} online in {1}s" -f $Name, [int]$clock.Elapsed.TotalSeconds) 'Green'
            return
        }
        $pct = [int](100 * $clock.Elapsed.TotalSeconds / $BootTimeoutSec)
        Write-Progress -Activity "BREACHING $Name" -Status ("decrypting kernel... {0}s" -f [int]$clock.Elapsed.TotalSeconds) -PercentComplete $pct
        Start-Sleep 2
    }
    Write-Progress -Activity "BREACHING $Name" -Completed
    Write-Log 'FAIL' ("{0} did not boot in {1}s, will retry next cycle" -f $Name, $BootTimeoutSec) 'Red'
}

Clear-Host
Write-Host @"

  ####   ###   #     ####     ####    ###    ###   #####
 #      #   #  #     #   #    #   #  #   #  #   #    #
 #      #   #  #     #   #    ####   #   #  #   #    #
 #      #   #  #     #   #    #   #  #   #  #   #    #
  ####   ###   ##### ####     ####    ###    ###     #

        >> EMULATOR REAPER // cycle: $Minutes min // Ctrl+C to abort
"@ -ForegroundColor Green
Write-Log 'INIT' "daemon online, log: $logFile"

$cycle = 0
while ($true) {
    foreach ($e in (Get-Running).GetEnumerator()) { $targets[$e.Key] = $e.Value }
    if ($targets.Count -eq 0) { Write-Log 'SCAN' 'no running emulators found, waiting for one...' 'Yellow'; Start-Sleep 30; continue }
    Write-Log 'SCAN' ('targets locked: ' + (($targets.GetEnumerator() | ForEach-Object { "$($_.Key):$($_.Value)" }) -join ', ')) 'Yellow'

    $total = $Minutes * 60
    $next = (Get-Date).AddSeconds($total)
    while (($left = ($next - (Get-Date)).TotalSeconds) -gt 0) {
        $t = [TimeSpan]::FromSeconds($left)
        Write-Progress -Activity 'NEXT STRIKE' -Status ('T-minus {0:mm\:ss}' -f $t) -PercentComplete ([int](100 * (1 - $left / $total)))
        Start-Sleep 1
    }
    Write-Progress -Activity 'NEXT STRIKE' -Completed

    foreach ($e in (Get-Running).GetEnumerator()) { $targets[$e.Key] = $e.Value }
    $cycle++
    Write-Log 'CYCLE' "======== #$cycle INITIATED ========" 'Magenta'
    foreach ($name in @($targets.Keys)) { Restart-Avd $name $targets[$name] }
}
