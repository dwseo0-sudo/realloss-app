# WIA scan (feeder/ADF). Saves each page as JPEG into OutDir and prints one line per result:
#   FILE|<file name>      saved page (ASCII file name inside OutDir)
#   INFO|<text>           which settings / image format worked (diagnostics)
#   DIAG|<text>           scanner property dump (only with -Diag)
#   ERR|<code>|<message>  failure (code: NO_DEVICE / PAPER_EMPTY / 0x8021xxxx / 0x8007xxxx / UNKNOWN)
# Used by the Windows app (embedded copy: lib/core/wia_scan_script.dart). Regenerate the Dart file after editing:
#   python tools/embed_wia_script.py
# Manual test (PowerShell):
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\wia-scan.ps1 -OutDir C:\Temp\scan
#   add -Diag to print the scanner properties and their allowed values.
param(
  [Parameter(Mandatory = $true)][string]$OutDir,
  [int]$Dpi = 200,
  [string]$Color = 'color',      # color | gray | bw
  [switch]$Duplex,
  [switch]$Diag,
  [int]$Handling = 0,            # raw 'Document Handling Select' value (33 feeder+front only [default], 5 feeder+duplex, 65 feeder+back only, 1 feeder). 0 = automatic
  [int]$MaxPages = 0,            # stop after this many images (0 = until the feeder is empty)
  [string]$DeviceName = ''       # part of the scanner name; empty = first scanner
)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$ErrorActionPreference = 'Stop'
$script:stage = 'start'

function Write-Err([string]$code, [string]$msg) {
  Write-Output ('ERR|{0}|{1}' -f $code, ($msg -replace '[\r\n]+', ' '))
}

function Set-WiaProp($props, [string]$name, $value) {
  try { $props.Item($name).Value = $value } catch { }   # not every driver has every property
}

function Write-Props($props, [string]$title) {
  foreach ($p in $props) {
    $extra = ''
    try {
      if ($p.SubType -eq 2) { $extra = ' list=' + (($p.SubTypeValues | ForEach-Object { $_ }) -join ',') }
      elseif ($p.SubType -eq 1) { $extra = (' range={0}..{1} step={2}' -f $p.SubTypeMin, $p.SubTypeMax, $p.SubTypeStep) }
    } catch { }
    $v = ''
    try { $v = [string]$p.Value } catch { }
    Write-Output ('DIAG|{0}|{1}({2})={3}{4}' -f $title, $p.Name, $p.PropertyID, $v, $extra)
  }
}

# level 0: all settings, 1: without 'Pages', 2: feeder only, 3: driver defaults
function Connect-Scanner($info, [int]$level) {
  $script:stage = "connect(level=$level)"
  $dev = $info.Connect()
  if ($level -le 2) {
    $script:stage = "feeder(level=$level)"
    $sel = 33                                              # 33 = feeder + front side only (ADS-1800W: 1 alone returned a blank side)
    if ($Duplex) { $sel = 5 }                              # feeder + duplex (both sides)
    if ($script:Handling -ne 0) { $sel = $script:Handling }  # explicit override (PowerShell variable names are case-insensitive)
    Set-WiaProp $dev.Properties 'Document Handling Select' $sel
    if ($level -eq 0) { Set-WiaProp $dev.Properties 'Pages' 0 }   # 0 = all pages in the feeder
  }
  $item = $dev.Items.Item(1)
  if ($level -le 1) {
    $script:stage = "image settings(level=$level)"
    $intent = 1                                            # 1 color, 2 grayscale, 4 black/white
    if ($Color -eq 'gray') { $intent = 2 }
    if ($Color -eq 'bw') { $intent = 4 }
    Set-WiaProp $item.Properties 'Current Intent' $intent
    Set-WiaProp $item.Properties 'Horizontal Resolution' $Dpi
    Set-WiaProp $item.Properties 'Vertical Resolution' $Dpi
  }
  return @{ Dev = $dev; Item = $item }
}

function Save-Page($img, [string]$ext, [string]$finalPath) {
  # The driver may return BMP/PNG data even when JPEG was requested (ADS-1800W returns BMP), and SaveFile
  # writes those bytes as-is. Always re-encode to a real JPEG so PDF/ImageIO/viewers can read it.
  $jpegId = '{B96B3CAE-0728-11D3-9D7B-0000F81EF32E}'
  $actual = ''
  try { $actual = [string]$img.FormatID } catch { }
  if ($actual -ieq $jpegId) { $img.SaveFile($finalPath); return }

  Add-Type -AssemblyName System.Drawing
  $tmp = Join-Path $env:TEMP ('halona_scan_' + [guid]::NewGuid().ToString('N') + '.' + $ext)  # outside the watched folder
  $img.SaveFile($tmp)
  $bmp = [System.Drawing.Image]::FromFile($tmp)   # format is detected from the content, not the extension
  try {
    $enc = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
    $ep = New-Object System.Drawing.Imaging.EncoderParameters(1)
    $ep.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]85)
    $bmp.Save($finalPath, $enc, $ep)
  } finally {
    $bmp.Dispose()
    Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
  }
}

function Test-PaperEmpty($ex) {
  return ($ex.HResult -eq -2145320957) -or ($ex.Message -match '0x80210003')   # WIA_ERROR_PAPER_EMPTY
}

try {
  if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }

  $script:stage = 'find scanner'
  $dm = New-Object -ComObject WIA.DeviceManager
  $info = $null
  foreach ($d in $dm.DeviceInfos) {
    if ($d.Type -ne 1) { continue }                       # 1 = scanner
    $n = [string]$d.Properties.Item('Name').Value
    if ($DeviceName -eq '' -or $n -like "*$DeviceName*") { $info = $d; break }
  }
  if ($null -eq $info) { Write-Err 'NO_DEVICE' 'scanner not found'; exit 2 }

  if ($Diag) {
    $c = Connect-Scanner $info 3
    Write-Props $c.Dev.Properties 'device'
    Write-Props $c.Item.Properties 'item'
  }

  $formats = @(
    @{ Id = '{B96B3CAE-0728-11D3-9D7B-0000F81EF32E}'; Ext = 'jpg' },   # JPEG
    @{ Id = '{B96B3CAF-0728-11D3-9D7B-0000F81EF32E}'; Ext = 'png' },   # PNG
    @{ Id = '{B96B3CAB-0728-11D3-9D7B-0000F81EF32E}'; Ext = 'bmp' }    # BMP
  )

  # find the first combination (settings level x image format) the driver accepts
  $dev = $null; $item = $null; $fmt = $null; $first = $null; $lastErr = $null
  foreach ($level in 0..3) {
    $c = Connect-Scanner $info $level
    foreach ($f in $formats) {
      try {
        $script:stage = ('transfer(level={0}, format={1})' -f $level, $f.Ext)
        $first = $c.Item.Transfer($f.Id)
        $dev = $c.Dev; $item = $c.Item; $fmt = $f
        Write-Output ('INFO|level={0} format={1}' -f $level, $f.Ext)
        break
      } catch {
        if (Test-PaperEmpty $_.Exception) { Write-Err 'PAPER_EMPTY' 'no paper in feeder'; exit 3 }
        $lastErr = $_.Exception
      }
    }
    if ($null -ne $first) { break }
  }
  if ($null -eq $first) { throw $lastErr }

  $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
  $count = 0
  $img = $first
  while ($true) {
    $count++
    $name = 'scan_{0}_{1:D2}.jpg' -f $stamp, $count
    $script:stage = 'save ' + $name
    Save-Page $img $fmt.Ext (Join-Path $OutDir $name)
    Write-Output ('FILE|' + $name)
    if ($MaxPages -gt 0 -and $count -ge $MaxPages) { break }

    # stop when the feeder is empty (bit 1 = feed ready). The status can read "not ready" for a moment while the
    # next sheet is pulled in (duplex: between the front and back side), so confirm for ~3 s before stopping.
    $empty = $false
    try {
      $st = [int]$dev.Properties.Item('Document Handling Status').Value
      Write-Output ('INFO|feeder status after page {0}: {1}' -f $count, $st)
      if (($st -band 1) -eq 0) {
        $empty = $true
        for ($i = 0; $i -lt 6; $i++) {
          Start-Sleep -Milliseconds 500
          $st2 = [int]$dev.Properties.Item('Document Handling Status').Value
          if (($st2 -band 1) -ne 0) {
            $empty = $false
            Write-Output ('INFO|feeder status recovered after page {0}: {1}' -f $count, $st2)
            break
          }
        }
      }
    } catch { }
    if ($empty) { Write-Output ('INFO|feeder empty after page {0}' -f $count); break }

    # next page. A transient driver error (device busy / communication) is retried instead of ending the scan.
    $script:stage = 'transfer next page'
    $img = $null
    for ($try = 1; $try -le 3; $try++) {
      try {
        $img = $item.Transfer($fmt.Id)
        break
      } catch {
        if (Test-PaperEmpty $_.Exception) { $img = $null; break }
        if ($try -ge 3) { throw }
        Write-Output ('INFO|transfer retry {0} after page {1}: {2}' -f $try, $count, ($_.Exception.Message -replace '[\r\n]+', ' '))
        Start-Sleep -Milliseconds 1000
      }
    }
    if ($null -eq $img) { Write-Output ('INFO|paper empty after page {0}' -f $count); break }
  }
  Write-Output ('INFO|saved {0} page(s)' -f $count)
  exit 0
}
catch {
  $hr = $_.Exception.HResult
  $code = if ($hr) { '0x{0:X8}' -f $hr } else { 'UNKNOWN' }
  Write-Err $code ('{0} (stage: {1})' -f $_.Exception.Message, $script:stage)
  exit 1
}
