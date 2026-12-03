# Changelog

## v0.1.38-preview

- Fix Preview update checks when GitHub lists more than one release.

## v0.1.37-preview

- Launch the installed Inno uninstaller directly from Settings and sign the uninstaller in release builds.
- Distribute the signed installer as an in-app update package for earlier installs.

## v0.1.36-preview

- Fix the Windows 11 context-menu style confirmation and retain the ampersands in Settings labels.
- Make Add / Replace and Remove work independently for each resize preset list.
- Report the actual Explorer integration state and preserve the choice when saving settings.
- Open the Logs folder as a single path and report errors when repairing shortcuts or removing Explorer integration.

## v0.1.35-preview

- Fixed the in-app Install / Repair Explorer Menu and Remove Explorer Menu actions on installation paths containing spaces. Both use the same registration code as Setup.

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
