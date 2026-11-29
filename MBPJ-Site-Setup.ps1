$ErrorActionPreference = "SilentlyContinue"
Clear-Host
Write-Host "====================================================" -ForegroundColor Cyan
Write-Host "   MBPJ CLOUD CCTV - FIELD TECHNICIAN SETUP WIZARD  " -ForegroundColor Cyan
Write-Host "====================================================" -ForegroundColor Cyan
Write-Host ""

if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) {
    Write-Host "[1/4] Installing FFmpeg..." -ForegroundColor Yellow
    winget install --id Gyan.FFmpeg -e --accept-source-agreements --accept-package-agreements | Out-Null
    $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
    if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) {
        Write-Host "ERROR: Could not auto-install FFmpeg." -ForegroundColor Red
        exit 1
    }
}
Write-Host "[1/4] FFmpeg ready." -ForegroundColor Green

$RawSite = (Read-Host "Enter Site ID (example: site1, ara_bloc)").Trim().ToLower()
$SitePrefix = ($RawSite -replace '[^a-z0-9_]', '_') -replace '_+', '_'
$SitePrefix = $SitePrefix.Trim('_')
if (-not $SitePrefix) { $SitePrefix = "site1" }

$NvrIp = (Read-Host "Enter NVR Local IP (example: 192.168.1.86)").Trim()
if (-not $NvrIp) { $NvrIp = "192.168.1.86" }

$NvrUser = (Read-Host "Enter NVR Username [default: admin]").Trim()
if (-not $NvrUser) { $NvrUser = "admin" }
$NvrPass = (Read-Host "Enter NVR Password").Trim()

$ChInput = (Read-Host "Total NVR channels to scan? [default: 10]").Trim()
$ChannelCount = if ($ChInput -match '^\d+$') { [int]$ChInput } else { 10 }
$VpsIp = "217.15.162.79"

Write-Host ""
Write-Host "[2/4] Checking NVR connection ($NvrIp:554)..." -ForegroundColor Yellow
$tcp = Test-NetConnection -ComputerName $NvrIp -Port 554 -WarningAction SilentlyContinue
if (-not $tcp.TcpTestSucceeded) {
    Write-Host "FAILED: Cannot reach $NvrIp on port 554. Check LAN cable/subnet." -ForegroundColor Red
    exit 1
}

Write-Host "[3/4] Scanning channels D1 to D$ChannelCount (skipping offline cameras)..." -ForegroundColor Yellow
$ActiveChannels = @()
$WorkingSubtype = 1

for ($ch = 1; $ch -le $ChannelCount; $ch++) {
    $found = $false
    foreach ($st in @(1, 0)) {
        $testUrl = "rtsp://${NvrUser}:${NvrPass}@${NvrIp}:554/cam/realmonitor?channel=${ch}&subtype=$st"
        $proc = Start-Process -FilePath "ffmpeg" -ArgumentList "-loglevel error -rtsp_transport tcp -timeout 3000000 -i `"$testUrl`" -t 2 -f null -" -Wait -PassThru -NoNewWindow
        if ($proc.ExitCode -eq 0) {
            $ActiveChannels += [PSCustomObject]@{ Channel = $ch; Subtype = $st }
            $WorkingSubtype = $st
            Write-Host "  [ONLINE]  D$ch (subtype=$st)" -ForegroundColor Green
            $found = $true
            break
        }
    }
    if (-not $found) {
        Write-Host "  [OFFLINE] D$ch (no video signal on NVR)" -ForegroundColor DarkGray
    }
}

if ($ActiveChannels.Count -eq 0) {
    Write-Host "FAILED: No active video channels found. Check NVR password or camera power." -ForegroundColor Red
    exit 1
}

$InstallDir = "C:\mbpj-cctv"
New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null

$RunnerLines = @(
    "@echo off",
    "set NVR_IP=$NvrIp",
    "set NVR_USER=$NvrUser",
    "set NVR_PASS=$NvrPass",
    "set VPS_IP=$VpsIp",
    "set SITE_PREFIX=$SitePrefix"
)

foreach ($item in $ActiveChannels) {
    $ch = $item.Channel
    $st = $item.Subtype
    $RunnerLines += "start `"MBPJ-D$ch`" /min ffmpeg -nostdin -rtsp_transport tcp -timeout 5000000 -i `"rtsp://%NVR_USER%:%NVR_PASS%@%NVR_IP%:554/cam/realmonitor?channel=$ch&subtype=$st`" -c:v libx264 -preset veryfast -tune zerolatency -b:v 600k -maxrate 700k -bufsize 1200k -g 26 -f rtsp -rtsp_transport tcp rtsp://%VPS_IP%:8554/${SitePrefix}_d$ch"
    $RunnerLines += "timeout /t 1 /nobreak >nul"
}

$RunnerPath = "$InstallDir\run_cctv_push.bat"
$RunnerLines | Set-Content -Path $RunnerPath -Encoding ASCII

schtasks /Create /TN "MBPJ_CCTV_AutoPush" /TR "`"$RunnerPath`"" /SC ONSTART /RU SYSTEM /F | Out-Null
Start-Process -FilePath "cmd.exe" -ArgumentList "/c `"$RunnerPath`"" -WindowStyle Minimized

$LiveList = ($ActiveChannels | ForEach-Object { "D$($_.Channel)" }) -join ", "
Write-Host ""
Write-Host "[4/4] SETUP COMPLETE! Live channels ($LiveList) are now streaming." -ForegroundColor Green
Write-Host "Example Live URL: http://${VpsIp}:8888/${SitePrefix}_d$($ActiveChannels[0].Channel)" -ForegroundColor Cyan
