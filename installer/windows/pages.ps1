# Makes what the installer's pages show: the licence, from the repository's
# own LICENSE so the two never differ, and the pictures and icon, from the
# logo.
#
#   pages.ps1 -Out dist\pages
param([Parameter(Mandatory)][string]$Out)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
New-Item -ItemType Directory -Force $Out | Out-Null
$Out = (Resolve-Path $Out).Path

# The licence as RTF. Its lines are joined into paragraphs, for the page to
# wrap at its own width.
$text = [IO.File]::ReadAllText((Join-Path $root 'LICENSE')).Replace("`r`n", "`n").Trim()
$paragraphs = foreach ($paragraph in ($text -split '\n\s*\n')) {
  $line = ($paragraph -replace '\s*\n\s*', ' ').Trim()
  $escaped = $line -replace '([\\{}])', '\$1'
  -join ($escaped.ToCharArray() | ForEach-Object {
      if ([int]$_ -gt 127) { '\u{0}?' -f [int][int16]$_ } else { $_ }
    })
}
$rtf = '{\rtf1\ansi\deff0{\fonttbl{\f0\fswiss Segoe UI;}}\f0\fs18' + "`r`n" +
  (($paragraphs | ForEach-Object { '\pard\sa140 ' + $_ + '\par' }) -join "`r`n") + "`r`n}"
[IO.File]::WriteAllText((Join-Path $Out 'license.rtf'), $rtf, [Text.Encoding]::ASCII)

$logo = [Drawing.Image]::FromFile((Join-Path $root 'editors\vscode\fun.png'))

# A picture of the given size with the logo at a place in it.
function New-Picture([int]$Width, [int]$Height, [int]$X, [int]$Y, [int]$Size, [Drawing.Color]$Back) {
  $format = [Drawing.Imaging.PixelFormat]::Format24bppRgb
  if ($Back.A -eq 0) { $format = [Drawing.Imaging.PixelFormat]::Format32bppArgb }
  $picture = New-Object Drawing.Bitmap $Width, $Height, $format
  $canvas = [Drawing.Graphics]::FromImage($picture)
  $canvas.InterpolationMode = 'HighQualityBicubic'
  $canvas.PixelOffsetMode = 'HighQuality'
  $canvas.Clear($Back)
  $canvas.DrawImage($logo, $X, $Y, $Size, $Size)
  $canvas.Dispose()
  $picture
}

# The sizes WiX's pages expect: the first and last pages' background, whose
# text starts a third of the way across, and the strip along the others' top.
$white = [Drawing.Color]::White
$dialog = New-Picture 493 312 14 14 136 $white
$dialog.Save((Join-Path $Out 'dialog.bmp'), [Drawing.Imaging.ImageFormat]::Bmp)
$banner = New-Picture 493 58 436 5 48 $white
$banner.Save((Join-Path $Out 'banner.bmp'), [Drawing.Imaging.ImageFormat]::Bmp)

# The icon in Windows' list of installed apps: a directory of PNGs.
$sizes = 16, 32, 48, 256
$images = @(foreach ($size in $sizes) {
    $stream = New-Object IO.MemoryStream
    $picture = New-Picture $size $size 0 0 $size ([Drawing.Color]::Transparent)
    $picture.Save($stream, [Drawing.Imaging.ImageFormat]::Png)
    , $stream.ToArray()
  })
$icon = New-Object IO.BinaryWriter ([IO.File]::Create((Join-Path $Out 'fun.ico')))
$icon.Write([uint16]0); $icon.Write([uint16]1); $icon.Write([uint16]$sizes.Count)
$at = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
  # A side of 256 is written as 0.
  $side = [byte]($sizes[$i] % 256)
  $icon.Write($side); $icon.Write($side); $icon.Write([uint16]0)
  $icon.Write([uint16]1); $icon.Write([uint16]32)
  $icon.Write([uint32]$images[$i].Length); $icon.Write([uint32]$at)
  $at += $images[$i].Length
}
foreach ($image in $images) { $icon.Write([byte[]]$image) }
$icon.Close()
$logo.Dispose()
