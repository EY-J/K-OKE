param([switch]$RegenerateOriginalBranding)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

// Remove only the near-black region connected to the outside image border.
// The artwork inside its rounded perimeter, including dark microphone detail, stays intact.
public static class KokeBrandCutout {
    public static Bitmap Create(Image original) {
        int width = original.Width, height = original.Height;
        var bitmap = new Bitmap(width, height, PixelFormat.Format32bppArgb);
        using (var graphics = Graphics.FromImage(bitmap)) {
            graphics.DrawImage(original, 0, 0, width, height);
        }
        var rect = new Rectangle(0, 0, width, height);
        var data = bitmap.LockBits(rect, ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
        try {
            int[] pixels = new int[width * height];
            Marshal.Copy(data.Scan0, pixels, 0, pixels.Length);
            bool[] outside = new bool[pixels.Length];
            int[] pending = new int[pixels.Length];
            int head = 0, tail = 0;
            Action<int> enqueue = index => {
                if (outside[index]) return;
                int color = pixels[index];
                int red = (color >> 16) & 255;
                int green = (color >> 8) & 255;
                int blue = color & 255;
                if (red > 24 || green > 24 || blue > 24) return;
                outside[index] = true;
                pending[tail++] = index;
            };
            for (int x = 0; x < width; x++) {
                enqueue(x);
                enqueue((height - 1) * width + x);
            }
            for (int y = 0; y < height; y++) {
                enqueue(y * width);
                enqueue(y * width + width - 1);
            }
            while (head < tail) {
                int index = pending[head++];
                int x = index % width, y = index / width;
                if (x > 0) enqueue(index - 1);
                if (x + 1 < width) enqueue(index + 1);
                if (y > 0) enqueue(index - width);
                if (y + 1 < height) enqueue(index + width);
            }
            for (int index = 0; index < pixels.Length; index++) {
                if (outside[index]) pixels[index] &= 0x00ffffff;
            }
            Marshal.Copy(pixels, 0, data.Scan0, pixels.Length);
        } finally {
            bitmap.UnlockBits(data);
        }
        return bitmap;
    }
}
'@

$repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$masterPath = Join-Path $repository 'mobile_app\assets\branding\K-OKE-launcher-symbol.png'
if (-not (Test-Path -LiteralPath $masterPath -PathType Leaf)) {
    throw 'The transparent K-OKE launcher symbol is missing.'
}

$source = [System.Drawing.Image]::FromFile($masterPath)
$original = $null
$originalCutout = $null
try {
    if ($source.Width -ne $source.Height) {
        throw 'The transparent launcher master must be square.'
    }

    function Save-Icon([System.Drawing.Image]$artwork, [string]$path, [int]$size, [double]$logoFraction) {
        $bitmap = [System.Drawing.Bitmap]::new($size, $size,
            [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        try {
            $graphics.Clear([System.Drawing.Color]::Transparent)
            $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $graphics.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
            $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
            $side = [int][Math]::Round($size * $logoFraction)
            $offset = [int][Math]::Floor(($size - $side) / 2)
            $graphics.DrawImage($artwork, $offset, $offset, $side, $side)
            $bitmap.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
        } finally {
            $graphics.Dispose()
            $bitmap.Dispose()
        }
    }

    $densities = @(
        @{ Name = 'mdpi'; Legacy = 48; Foreground = 108 },
        @{ Name = 'hdpi'; Legacy = 72; Foreground = 162 },
        @{ Name = 'xhdpi'; Legacy = 96; Foreground = 216 },
        @{ Name = 'xxhdpi'; Legacy = 144; Foreground = 324 },
        @{ Name = 'xxxhdpi'; Legacy = 192; Foreground = 432 }
    )
    foreach ($app in @('mobile_app\android\app', 'tv_app\app')) {
        $res = Join-Path $repository (Join-Path $app 'src\main\res')
        foreach ($density in $densities) {
            $folder = Join-Path $res ("mipmap-" + $density.Name)
            New-Item -ItemType Directory -Path $folder -Force | Out-Null
            # The master already has a small transparent margin; use the full legacy canvas.
            Save-Icon $source (Join-Path $folder 'ic_launcher.png') $density.Legacy 1.0
            # Keep the diagonal symbol within the adaptive 66dp safe circle of the 108dp layer.
            Save-Icon $source (Join-Path $folder 'ic_launcher_foreground.png') $density.Foreground 0.54
        }
    }
    Write-Output 'Generated transparent mobile and TV launcher icon resources.'

    if ($RegenerateOriginalBranding) {
        # Header and TV banner retain their original artwork. Regenerate them only on request.
        $originalPath = Join-Path $repository 'mobile_app\assets\branding\K-OKE.png'
        $original = [System.Drawing.Image]::FromFile($originalPath)
        if ($original.Width -ne $original.Height) {
            throw 'The official branding source must be square.'
        }
        $originalCutout = [KokeBrandCutout]::Create($original)
        Save-Icon $originalCutout (Join-Path $repository 'mobile_app\assets\branding\K-OKE-header.png') 432 0.46

        $bannerPath = Join-Path $repository 'tv_app\app\src\main\res\drawable-nodpi\tv_banner.png'
        $banner = [System.Drawing.Bitmap]::new(640, 360,
            [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $graphics = [System.Drawing.Graphics]::FromImage($banner)
        $font = [System.Drawing.Font]::new('Segoe UI', 76,
            [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $brush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::White)
        try {
            $graphics.Clear([System.Drawing.Color]::FromArgb(8, 15, 37))
            $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $graphics.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
            $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
            $graphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
            $graphics.DrawImage($originalCutout, 40, 40, 280, 280)
            $graphics.DrawString('K-OKE', $font, $brush, 336, 127)
            $banner.Save($bannerPath, [System.Drawing.Imaging.ImageFormat]::Png)
        } finally {
            $brush.Dispose()
            $font.Dispose()
            $graphics.Dispose()
            $banner.Dispose()
        }
        Write-Output 'Regenerated original header artwork and TV banner.'
    }
} finally {
    if ($null -ne $originalCutout) { $originalCutout.Dispose() }
    if ($null -ne $original) { $original.Dispose() }
    $source.Dispose()
}