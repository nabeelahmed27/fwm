# FirmwareMaestro CLI installer for Windows
# Usage: irm https://firmwaremaestro.com/install.ps1 | iex
#
# Environment variables:
#   FWM_INSTALL  - installation directory (default: $env:USERPROFILE\.fwm)
#   FWM_VERSION  - specific version to install (default: latest)

$ErrorActionPreference = "Stop"

$Repo = "nabeelahmed27/fwm"
$InstallDir = if ($env:FWM_INSTALL) { $env:FWM_INSTALL } else { "$env:USERPROFILE\.fwm" }
$BinDir = "$InstallDir\bin"

function Write-Info {
    param([string]$Label, [string]$Message)
    Write-Host "  $Label" -ForegroundColor Cyan -NoNewline
    Write-Host " $Message"
}

function Write-Err {
    param([string]$Message)
    Write-Host "  error:" -ForegroundColor Red -NoNewline
    Write-Host " $Message"
    exit 1
}

function Get-LatestVersion {
    if ($env:FWM_VERSION) {
        Write-Info "Version" "$env:FWM_VERSION (pinned)"
        return $env:FWM_VERSION
    }

    try {
        $Release = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/latest" -Headers @{ "User-Agent" = "fwm-installer" }
        $Version = $Release.tag_name
        Write-Info "Version" "$Version (latest)"
        return $Version
    }
    catch {
        Write-Err "Failed to determine latest version. Set `$env:FWM_VERSION to install a specific version."
    }
}

function Install-Fwm {
    Write-Host ""
    Write-Host "  FirmwareMaestro CLI Installer" -ForegroundColor White
    Write-Host ""

    Write-Info "Platform" "windows/x86_64"

    $Version = Get-LatestVersion
    $Target = "x86_64-pc-windows-msvc"
    $Archive = "fwm-$Version-$Target.zip"
    $DownloadUrl = "https://github.com/$Repo/releases/download/$Version/$Archive"
    $ChecksumsUrl = "https://github.com/$Repo/releases/download/$Version/checksums-sha256.txt"

    $TempDir = Join-Path ([System.IO.Path]::GetTempPath()) "fwm-install-$([System.Guid]::NewGuid().ToString('N').Substring(0,8))"

    try {
        New-Item -ItemType Directory -Force -Path $TempDir | Out-Null

        # Download archive
        Write-Info "Downloading" $DownloadUrl
        $ArchivePath = Join-Path $TempDir $Archive
        Invoke-WebRequest -Uri $DownloadUrl -OutFile $ArchivePath -UseBasicParsing

        # Download and verify checksum
        Write-Info "Verifying" "SHA256 checksum"
        $ChecksumsPath = Join-Path $TempDir "checksums-sha256.txt"
        Invoke-WebRequest -Uri $ChecksumsUrl -OutFile $ChecksumsPath -UseBasicParsing

        $ExpectedLine = Get-Content $ChecksumsPath | Where-Object { $_ -match $Archive }
        if (-not $ExpectedLine) {
            Write-Err "No checksum found for $Archive"
        }
        $ExpectedHash = ($ExpectedLine -split '\s+')[0]

        $ActualHash = (Get-FileHash -Path $ArchivePath -Algorithm SHA256).Hash.ToLower()
        if ($ExpectedHash -ne $ActualHash) {
            Write-Err "Checksum mismatch!`n  Expected: $ExpectedHash`n  Actual:   $ActualHash"
        }
        Write-Info "Checksum" "verified"

        # Extract and install
        New-Item -ItemType Directory -Force -Path $BinDir | Out-Null

        $ExtractDir = Join-Path $TempDir "extracted"
        Expand-Archive -Path $ArchivePath -DestinationPath $ExtractDir -Force

        Copy-Item (Join-Path $ExtractDir "fwm.exe") -Destination (Join-Path $BinDir "fwm.exe") -Force
        Write-Info "Installed" "$BinDir\fwm.exe"

        # Install completions if present
        $CompletionsSource = Join-Path $ExtractDir "completions"
        if (Test-Path $CompletionsSource) {
            $CompletionsDest = "$InstallDir\completions"
            New-Item -ItemType Directory -Force -Path $CompletionsDest | Out-Null
            Copy-Item "$CompletionsSource\*" -Destination $CompletionsDest -Force
            Write-Info "Completions" "installed to $CompletionsDest"
        }

        # Add to PATH
        $UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
        if ($UserPath -notlike "*$BinDir*") {
            [Environment]::SetEnvironmentVariable("Path", "$BinDir;$UserPath", "User")
            Write-Info "PATH" "added $BinDir to user PATH"
        }

        Write-Host ""
        Write-Host "  Installed successfully!" -ForegroundColor Green
        Write-Host "  Restart your terminal, then run: fwm --help"
        Write-Host ""
    }
    finally {
        if (Test-Path $TempDir) {
            Remove-Item -Recurse -Force $TempDir -ErrorAction SilentlyContinue
        }
    }
}

Install-Fwm
