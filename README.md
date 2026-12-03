<p align="center">
  <img src="assets/ImageWrangler-Logo.png" alt="Image Wrangler by Wired West" width="420">
</p>

# Image Wrangler

**Right-click image conversion, resizing, file-size targeting, and PDF tools for Windows — by Wired West.**

Current release: **v0.1.38-preview**

Image Wrangler is designed to make common image operations available directly from Windows Explorer without opening a full image editor or stepping through Save As dialogs.

## Current features

- Convert images between **JPEG, PNG, HEIC, TIFF, BMP, GIF, and WebP**.
- Convert images to **PDF** or **Optimized PDF**.
- Resize by **width** or **height** while preserving aspect ratio.
- Resize toward a **maximum file size** such as 250 KB, 500 KB, 1 MB, and custom presets.
- Self-describing resized filenames such as `photo-1200x800.jpg` and `photo-500kb.jpg`.
- Native Explorer shell extension with real Width, Height, and File Size submenus.
- Settings application for presets, output behavior, PDF options, update behavior, and shell integration.
- Optional protected overwrite-original mode with explicit warnings and backup support.
- Output beside the original, to a dedicated folder, or to a network/UNC destination.
- Private ImageMagick runtime for ordinary image conversions.
- Windows WIC/HEIF path for HEIC output.
- qpdf support for PDF optimization.

## Current architecture

The PowerShell layer handles settings, conversion orchestration, output naming, logging, and dependency discovery.

The native C++ shell extension keeps Explorer integration lightweight and launches Image Wrangler outside Explorer for the actual work.

HEIC output is intentionally separated from ImageMagick. The current preview uses a small Windows WIC HEIF/HEVC helper for HEIC encoding.

## Repository status

Image Wrangler is in preview. Install the signed Windows x64 installer from the release page. To update an installed copy, open **Settings → Updates → Check Now** and approve **Download / Install Update** when a newer version is offered.

The source in `src/` and `native-src/` reflects the current release. Build and diagnostic scripts are kept under `build/` and `tests/`.

### Packaging an in-app update

After signing the standalone installer and its embedded uninstaller, run `build/New-UpdatePackage.ps1` with the signed installer path and an output directory. Publish its `Image-Wrangler-Update-*.zip` alongside the installer on the matching GitHub release. GitHub's latest full release feeds the in-app **Stable** channel. The **Preview** channel also sees GitHub prereleases. Publishing a build to the Stable feed is a separate release decision from its version label.

## Windows 11 context menus

The current native shell extension provides reliable Explorer submenus. Direct integration into the Windows 11 primary compact context menu remains a planned refinement; the project also includes settings for the classic/full context-menu behavior.

## Building native components

Native components require:

- Visual Studio C++ Build Tools
- Windows SDK
- x64 toolchain

See the scripts under `build/`.

## Third-party components

Image Wrangler uses or integrates with:

- ImageMagick
- qpdf
- Windows Imaging Component / HEIF support

Third-party binaries are intentionally **not committed to this repository**. Distribution builds must preserve the applicable third-party license and notice files.

## Project

Created by **Wired West**.

Repository: https://github.com/WiredWest/Image-Wrangler
