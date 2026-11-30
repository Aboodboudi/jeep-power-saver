<#
.SYNOPSIS
    Builds a rootless palera1n Sileo .deb package (com.jeep.powersaver_2.0.0_iphoneos-arm64.deb)
    directly on Windows with zero external tools required.
.EXAMPLE
    .\build_sileo_deb.ps1
#>

$ErrorActionPreference = "Stop"

$PackageId   = "com.jeep.powersaver"
$PackageName = "Jeep Power Saver"
$Version     = "2.1.0"
$Arch        = "iphoneos-arm64"

$RootDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$OutDeb  = Join-Path $RootDir "${PackageId}_${Version}_${Arch}.deb"
$NowUnix = [int64]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())

function Read-UnixBytes([string]$FilePath) {
    $raw = [System.IO.File]::ReadAllText($FilePath, [System.Text.Encoding]::UTF8)
    # Strip UTF-8 BOM if any and normalize CRLF -> LF
    if ($raw.Length -gt 0 -and $raw[0] -eq [char]0xFEFF) {
        $raw = $raw.Substring(1)
    }
    $unix = $raw.Replace("`r`n", "`n").Replace("`r", "`n")
    return [System.Text.Encoding]::UTF8.GetBytes($unix)
}

function Get-Utf8LfBytes([string]$Text) {
    $unix = $Text.Replace("`r`n", "`n").Replace("`r", "`n")
    return [System.Text.Encoding]::UTF8.GetBytes($unix)
}

function Write-AsciiField([byte[]]$Buffer, [int]$Offset, [int]$Length, [string]$Value) {
    $bytes = [System.Text.Encoding]::ASCII.GetBytes($Value)
    $copyLen = [Math]::Min($bytes.Length, $Length)
    [Array]::Copy($bytes, 0, $Buffer, $Offset, $copyLen)
}

function Add-TarEntry {
    param(
        [System.IO.MemoryStream]$TarStream,
        [string]$EntryPath,
        [int]$Mode,
        [bool]$IsDirectory,
        [byte[]]$ContentBytes,
        [int64]$Mtime
    )

    if ($IsDirectory) {
        if (-not $EntryPath.EndsWith("/")) { $EntryPath += "/" }
        $ContentBytes = [byte[]]@()
    }
    if ($EntryPath.Length -ge 100) {
        throw "TAR path exceeds 99 bytes: $EntryPath"
    }

    $header = New-Object byte[] 512
    Write-AsciiField $header 0   100 $EntryPath
    Write-AsciiField $header 100 8   ([Convert]::ToString($Mode, 8).PadLeft(7, '0') + "`0")
    Write-AsciiField $header 108 8   "0000000`0"
    Write-AsciiField $header 116 8   "0000000`0"
    Write-AsciiField $header 124 12  ([Convert]::ToString($ContentBytes.Length, 8).PadLeft(11, '0') + "`0")
    Write-AsciiField $header 136 12  ([Convert]::ToString($Mtime, 8).PadLeft(11, '0') + "`0")

    # Checksum placeholder (8 spaces)
    for ($i = 148; $i -lt 156; $i++) { $header[$i] = 0x20 }

    $header[156] = if ($IsDirectory) { [byte][char]'5' } else { [byte][char]'0' }
    Write-AsciiField $header 257 6   "ustar`0"
    Write-AsciiField $header 263 2   "00"
    Write-AsciiField $header 265 32  "root"
    Write-AsciiField $header 297 32  "wheel"
    Write-AsciiField $header 329 8   "0000000`0"
    Write-AsciiField $header 337 8   "0000000`0"

    # Compute unsigned checksum
    [int]$sum = 0
    for ($i = 0; $i -lt 512; $i++) { $sum += [int]$header[$i] }
    $chkStr = [Convert]::ToString($sum, 8).PadLeft(6, '0') + "`0 "
    Write-AsciiField $header 148 8 $chkStr

    $TarStream.Write($header, 0, 512)

    if ($ContentBytes.Length -gt 0) {
        $TarStream.Write($ContentBytes, 0, $ContentBytes.Length)
        $rem = $ContentBytes.Length % 512
        if ($rem -ne 0) {
            $pad = New-Object byte[] (512 - $rem)
            $TarStream.Write($pad, 0, $pad.Length)
        }
    }
}

function Compress-TarToGz([System.IO.MemoryStream]$TarStream) {
    # Append two 512-byte zero blocks (TAR EOF marker)
    $eof = New-Object byte[] 1024
    $TarStream.Write($eof, 0, 1024)
    $tarBytes = $TarStream.ToArray()

    $gzOut = New-Object System.IO.MemoryStream
    $gz = New-Object System.IO.Compression.GZipStream($gzOut, [System.IO.Compression.CompressionLevel]::Optimal, $true)
    $gz.Write($tarBytes, 0, $tarBytes.Length)
    $gz.Close()
    $result = $gzOut.ToArray()
    $gzOut.Dispose()
    return $result
}

function Add-ArMember {
    param(
        [System.IO.Stream]$ArStream,
        [string]$Name,
        [byte[]]$Data,
        [int64]$Mtime
    )

    $hdrStr = (
        $Name.PadRight(16, ' ') +
        $Mtime.ToString().PadRight(12, ' ') +
        "0".PadRight(6, ' ') +
        "0".PadRight(6, ' ') +
        "100644".PadRight(8, ' ') +
        $Data.Length.ToString().PadRight(10, ' ') +
        "``" + "`n"
    )
    $hdrBytes = [System.Text.Encoding]::ASCII.GetBytes($hdrStr)
    if ($hdrBytes.Length -ne 60) {
        throw "Invalid AR header length ($($hdrBytes.Length)) for $Name"
    }
    $ArStream.Write($hdrBytes, 0, 60)
    $ArStream.Write($Data, 0, $Data.Length)
    if (($Data.Length % 2) -eq 1) {
        $ArStream.WriteByte(0x0A)
    }
}

# 1. Load payload files (normalized to Unix LF)
$payloadFiles = @(
    @{ Local = "jeep-power";     Target = "./var/jb/usr/local/bin/jeep-power";                     Mode = 0x1ED }, # 0755
    @{ Local = "jeep_sleep.sh";  Target = "./var/jb/usr/local/bin/jeep_sleep.sh";                  Mode = 0x1ED }, # 0755
    @{ Local = "jeep_wake.sh";   Target = "./var/jb/usr/local/bin/jeep_wake.sh";                   Mode = 0x1ED }, # 0755
    @{ Local = "jeep_status.sh"; Target = "./var/jb/usr/local/bin/jeep_status.sh";                 Mode = 0x1ED }, # 0755
    @{ Local = "README.md";      Target = "./var/jb/usr/share/doc/$PackageId/README.md";           Mode = 0x1A4 }  # 0644
)

$totalBytes = 0
$loadedPayload = @()
foreach ($item in $payloadFiles) {
    $fullPath = Join-Path $RootDir $item.Local
    if (-not (Test-Path $fullPath)) {
        throw "Missing required payload file: $fullPath"
    }
    $bytes = Read-UnixBytes $fullPath
    $totalBytes += $bytes.Length
    $loadedPayload += @{
        Target = $item.Target
        Mode   = $item.Mode
        Bytes  = $bytes
    }
}

$installedSizeKiB = [Math]::Max(4, [int][Math]::Ceiling($totalBytes / 1024.0))

# 2. Build data.tar.gz (rootless /var/jb layout)
$dataTar = New-Object System.IO.MemoryStream
$dataDirs = @(
    "./",
    "./var/",
    "./var/jb/",
    "./var/jb/usr/",
    "./var/jb/usr/local/",
    "./var/jb/usr/local/bin/",
    "./var/jb/usr/share/",
    "./var/jb/usr/share/doc/",
    "./var/jb/usr/share/doc/$PackageId/"
)
foreach ($d in $dataDirs) {
    Add-TarEntry -TarStream $dataTar -EntryPath $d -Mode 0x1ED -IsDirectory $true -ContentBytes $null -Mtime $NowUnix
}
foreach ($p in $loadedPayload) {
    Add-TarEntry -TarStream $dataTar -EntryPath $p.Target -Mode $p.Mode -IsDirectory $false -ContentBytes $p.Bytes -Mtime $NowUnix
}
$dataTarGz = Compress-TarToGz $dataTar
$dataTar.Dispose()

# 3. Build DEBIAN/control, DEBIAN/postinst, DEBIAN/postrm
$controlText = @"
Package: $PackageId
Name: $PackageName
Version: $Version
Architecture: $Arch
Maintainer: Jeep iPad Owner <local@ipad>
Author: Jeep iPad Owner
Section: Utilities
Priority: optional
Installed-Size: $installedSizeKiB
Depends: openssh-server, iokittools, network-cmds
Description: Car-OFF Personal Hotspot killer & deep standby manager for iPad Shortcuts
 Automatically switches off Personal Hotspot (misd, ap1, bridge100), stops
 Showcase and BTdaemon, and kills all background apps when the car charger
 disconnects. Includes a 15-second grace delay and ChargeLimiter 80% pause
 safeguard so CarPlay never disconnects while driving.
 .
 Call from Apple Shortcuts (Run Script Over SSH on 127.0.0.1:2222):
   /var/jb/usr/local/bin/jeep-power sleep --delay 15
   /var/jb/usr/local/bin/jeep-power wake
   /var/jb/usr/local/bin/jeep-power toggle
   /var/jb/usr/local/bin/jeep-power hotspot-off
   /var/jb/usr/local/bin/jeep-power status
"@ + "`n"

$postinstText = @'
#!/var/jb/bin/sh
set -e

export PATH="/var/jb/usr/local/bin:/var/jb/usr/sbin:/var/jb/usr/bin:/var/jb/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"

LOG_DIR="/var/jb/var/log"
TMP_DIR="/var/jb/var/tmp/jeep-power"
SSHD_CONF="/var/jb/etc/ssh/sshd_config"

mkdir -p "$LOG_DIR" "$TMP_DIR" 2>/dev/null || true

# Safely configure OpenSSH local loopback (127.0.0.1:2222) for Apple Shortcuts
if [ -f "$SSHD_CONF" ]; then
    if ! grep -Eq '^[[:space:]]*Port[[:space:]]+2222([[:space:]]|$)' "$SSHD_CONF"; then
        BACKUP="${SSHD_CONF}.bak.$(date +%s)"
        cp "$SSHD_CONF" "$BACKUP" 2>/dev/null || true

        TMP_CONF="${SSHD_CONF}.jeep.tmp"
        {
            echo "# Added by Jeep Power Saver (ports must appear before Match blocks)"
            if ! grep -Eq '^[[:space:]]*Port[[:space:]]+' "$SSHD_CONF"; then
                echo "Port 22"
            fi
            echo "Port 2222"
            echo ""
            cat "$SSHD_CONF"
            if ! grep -q '# Jeep Power Saver loopback' "$SSHD_CONF"; then
                echo ""
                echo "# Jeep Power Saver loopback for Apple Shortcuts"
                echo "Match Address 127.0.0.1"
                echo "    PermitRootLogin yes"
                echo "    PasswordAuthentication yes"
            fi
        } > "$TMP_CONF" && mv "$TMP_CONF" "$SSHD_CONF"

        if command -v sshd >/dev/null 2>&1 && ! sshd -t -f "$SSHD_CONF" 2>/dev/null; then
            echo "[Jeep Power Saver] sshd config check failed; restoring backup."
            [ -f "$BACKUP" ] && cp "$BACKUP" "$SSHD_CONF"
        else
            echo "[Jeep Power Saver] Enabled SSH loopback on 127.0.0.1:2222 for Shortcuts."
            launchctl kickstart -k system/com.openssh.sshd 2>/dev/null || killall -HUP sshd 2>/dev/null || true
        fi
    fi
fi

echo ""
echo "=========================================================="
echo " Jeep Power Saver installed!"
echo " CLI: /var/jb/usr/local/bin/jeep-power"
echo " Use in Shortcuts (SSH 127.0.0.1 port 2222, user root):"
echo "   Car OFF : /var/jb/usr/local/bin/jeep-power sleep --delay 15"
echo "   Car ON  : /var/jb/usr/local/bin/jeep-power wake"
echo "   Status  : /var/jb/usr/local/bin/jeep-power status"
echo "=========================================================="
exit 0
'@

$postrmText = @'
#!/var/jb/bin/sh
if [ "$1" = "purge" ] || [ "$1" = "remove" ]; then
    rm -rf /var/jb/var/tmp/jeep-power 2>/dev/null || true
fi
exit 0
'@

$controlTar = New-Object System.IO.MemoryStream
Add-TarEntry -TarStream $controlTar -EntryPath "./"         -Mode 0x1ED -IsDirectory $true  -ContentBytes $null                             -Mtime $NowUnix
Add-TarEntry -TarStream $controlTar -EntryPath "./control"  -Mode 0x1A4 -IsDirectory $false -ContentBytes (Get-Utf8LfBytes $controlText)    -Mtime $NowUnix
Add-TarEntry -TarStream $controlTar -EntryPath "./postinst" -Mode 0x1ED -IsDirectory $false -ContentBytes (Get-Utf8LfBytes $postinstText)   -Mtime $NowUnix
Add-TarEntry -TarStream $controlTar -EntryPath "./postrm"   -Mode 0x1ED -IsDirectory $false -ContentBytes (Get-Utf8LfBytes $postrmText)     -Mtime $NowUnix
$controlTarGz = Compress-TarToGz $controlTar
$controlTar.Dispose()

# 4. Assemble outer GNU ar (.deb) file
$debStream = New-Object System.IO.FileStream($OutDeb, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write)
try {
    $magic = [System.Text.Encoding]::ASCII.GetBytes("!<arch>`n")
    $debStream.Write($magic, 0, $magic.Length)

    Add-ArMember -ArStream $debStream -Name "debian-binary"  -Data ([System.Text.Encoding]::ASCII.GetBytes("2.0`n")) -Mtime $NowUnix
    Add-ArMember -ArStream $debStream -Name "control.tar.gz" -Data $controlTarGz -Mtime $NowUnix
    Add-ArMember -ArStream $debStream -Name "data.tar.gz"    -Data $dataTarGz    -Mtime $NowUnix
} finally {
    $debStream.Close()
}

$info = Get-Item $OutDeb
Write-Host "Built Sileo rootless package successfully:" -ForegroundColor Green
Write-Host "  File : $($info.FullName)" -ForegroundColor Cyan
Write-Host "  Size : $($info.Length) bytes" -ForegroundColor Cyan
Write-Host "  Arch : $Arch" -ForegroundColor Cyan
