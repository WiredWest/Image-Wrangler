# Changelog

## v0.1.33-preview

Current known-good development baseline.

### Explorer integration
- Native shell-extension menu with direct format actions.
- Resize by Width, Resize by Height, and Resize to File Size submenus.
- Image Wrangler Settings entry in the context menu.
- Native menu icon restored.
- Hidden PowerShell launch path for shell actions.

### Conversion
- JPEG, PNG, HEIC, TIFF, BMP, GIF, and WebP output.
- Image to PDF and optimized PDF.
- Width/height resizing preserves aspect ratio.
- File-size targeting.
- Output names identify the transformation, including `-WIDTHxHEIGHT`, `-250kb`, `-500kb`, and `-1mb`.

### HEIC
- Moved HEIC output away from ImageMagick's Windows HEIC delegate path.
- Added native Windows WIC HEIF/HEVC helper.
- ImageMagick remains a fallback preparation path only for source formats Windows cannot decode directly.

### Runtime
- Private portable ImageMagick runtime for ordinary conversions.
- Runtime isolation prevents stale ImageMagick registry/module paths from redirecting the application.
- qpdf support retained for PDF optimization.

### Settings
- Width, height, and file-size preset management.
- Output and overwrite behavior.
- Windows 11 context-menu style controls.
- Update controls and shell integration settings.

## Earlier preview work

The project evolved rapidly through early `v0.1.x` preview builds and hotfixes while the conversion engine, settings application, and Explorer integration were tested on real Windows 11 systems.
