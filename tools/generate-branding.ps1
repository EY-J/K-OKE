param()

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
$masterPath = Join-Path $repository 'mobile_app\assets\branding\K-OKE.png'
if (-not (Test-Path -LiteralPath $masterPath -PathType Leaf)) {
    throw 'The authoritative K-OKE logo is missing.'
}

$original = [System.Drawing.Image]::FromFile($masterPath)
$source = $null
try {
    if ($original.Width -ne $original.Height) {
        throw 'The official launcher source must be square.'
    }
    $source = [KokeBrandCutout]::Create($original)

    function Save-Icon([string]$path, [int]$size, [double]$logoFraction, [bool]$transparent) {
        $bitmap = [System.Drawing.Bitmap]::new($size, $size,
            [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        try {
            $graphics.Clear($(if ($transparent) {
                [System.Drawing.Color]::Transparent
            } else {
                [System.Drawing.Color]::FromArgb(8, 15, 37)
            }))
            $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $graphics.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
            $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
            $side = [int][Math]::Round($size * $logoFraction)
            $offset = [int][Math]::Floor(($size - $side) / 2)
            $graphics.DrawImage($source, $offset, $offset, $side, $side)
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
            # Visible art stays inside a circular legacy mask, with navy around the rounded logo.
            Save-Icon (Join-Path $folder 'ic_launcher.png') $density.Legacy 0.76 $false
            # The visible square fits inside the adaptive icon's central safe circle.
            Save-Icon (Join-Path $folder 'ic_launcher_foreground.png') $density.Foreground 0.46 $true
        }
    }

    # Reuse the transparent Android cutout in Flutter's cross-platform header.
    Copy-Item -LiteralPath (Join-Path $repository 'mobile_app\android\app\src\main\res\mipmap-xxxhdpi\ic_launcher_foreground.png') `
        -Destination (Join-Path $repository 'mobile_app\assets\branding\K-OKE-header.png') -Force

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
        $graphics.DrawImage($source, 40, 40, 280, 280)
        $graphics.DrawString('K-OKE', $font, $brush, 336, 127)
        $banner.Save($bannerPath, [System.Drawing.Imaging.ImageFormat]::Png)
    } finally {
        $brush.Dispose()
        $font.Dispose()
        $graphics.Dispose()
        $banner.Dispose()
    }
    Write-Output 'Generated mobile/TV launcher resources and the TV Leanback banner from the unchanged K-OKE master PNG.'
} finally {
    if ($null -ne $source) { $source.Dispose() }
    $original.Dispose()
}
