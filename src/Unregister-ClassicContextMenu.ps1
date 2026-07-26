$classes='HKCU:\Software\Classes'

$targets=@(
    'SystemFileAssociations\image\shell\ImageWrangler',
    'SystemFileAssociations\.pdf\shell\ImageWrangler',
    'Directory\shell\ImageWrangler',
    'ImageWrangler.ContextMenus.Main.v18',
    'ImageWrangler.ContextMenus.Width.v18',
    'ImageWrangler.ContextMenus.Height.v18',
    'ImageWrangler.ContextMenus.FileSize.v18',
    'ImageWrangler.ContextMenus.Formats.v18',
    'ImageWrangler.ContextMenus.Pdf.v18'
)

$targets += @(
    '.jpg','.jpeg','.png','.webp','.heic','.heif','.tif','.tiff','.bmp','.gif'
) | ForEach-Object {
    "SystemFileAssociations\$_\shell\ImageWrangler"
}

foreach($t in $targets){
    Remove-Item -LiteralPath (Join-Path $classes $t) -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host 'Image Wrangler classic Explorer menu removed.' -ForegroundColor Yellow
