$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$mobileRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$sourcePath = Join-Path $mobileRoot 'assets\branding\toby_tv_monogram.png'
$resourceRoot = (Resolve-Path (Join-Path $mobileRoot 'android\app\src\main\res')).Path
$source = [System.Drawing.Bitmap]::new($sourcePath)
try {
  # Crop the existing approved mark, not its transparent canvas. This keeps
  # generation deterministic; repeated runs never progressively shrink it.
  $left = $source.Width; $top = $source.Height; $right = 0; $bottom = 0
  for ($y = 0; $y -lt $source.Height; $y += 2) {
    for ($x = 0; $x -lt $source.Width; $x += 2) {
      $pixel = $source.GetPixel($x, $y)
      if ($pixel.A -gt 32 -and ($pixel.R + $pixel.G + $pixel.B) -gt 60) {
        $left = [Math]::Min($left, $x); $top = [Math]::Min($top, $y)
        $right = [Math]::Max($right, $x); $bottom = [Math]::Max($bottom, $y)
      }
    }
  }
  if ($right -le $left -or $bottom -le $top) { throw 'Approved mark has no visible bounds.' }
  $crop = [System.Drawing.Rectangle]::new($left, $top, $right - $left + 2, $bottom - $top + 2)
  function Write-LauncherIcon([string]$relativePath, [int]$size, [double]$fraction, [bool]$transparent) {
    $target = [System.IO.Path]::GetFullPath((Join-Path $resourceRoot $relativePath))
    if (-not $target.StartsWith($resourceRoot + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe resource target.' }
    $canvas = [System.Drawing.Bitmap]::new($size, $size)
    $graphics = [System.Drawing.Graphics]::FromImage($canvas)
    try {
      $graphics.Clear($(if ($transparent) { [System.Drawing.Color]::Transparent } else { [System.Drawing.Color]::FromArgb(255, 3, 6, 10) }))
      $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
      $scale = ($size * $fraction) / [Math]::Max($crop.Width, $crop.Height)
      $width = [int][Math]::Round($crop.Width * $scale); $height = [int][Math]::Round($crop.Height * $scale)
      $destination = [System.Drawing.Rectangle]::new([int](($size - $width) / 2), [int](($size - $height) / 2), $width, $height)
      $graphics.DrawImage($source, $destination, $crop, [System.Drawing.GraphicsUnit]::Pixel)
      $canvas.Save($target, [System.Drawing.Imaging.ImageFormat]::Png)
    } finally { $graphics.Dispose(); $canvas.Dispose() }
  }
  Write-LauncherIcon 'drawable-nodpi\toby_tv_launcher_foreground.png' 432 0.47 $true
  foreach ($density in @(@('mdpi', 48), @('hdpi', 72), @('xhdpi', 96), @('xxhdpi', 144), @('xxxhdpi', 192))) {
    Write-LauncherIcon "mipmap-$($density[0])\ic_launcher.png" $density[1] 0.56 $false
    Write-LauncherIcon "mipmap-$($density[0])\ic_launcher_round.png" $density[1] 0.56 $false
  }
} finally { $source.Dispose() }
