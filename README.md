<p align="center">
  <img src="App/Assets.xcassets/AppIcon.appiconset/icon-128@2x.png" width="100" alt="cuttle app icon">
</p>

<h1 align="center">cuttle</h1>

<p align="center">Offline file conversion from the macOS menu bar.</p>

<p align="center">
  <a href="docs/media/cuttle-demo.mp4">
    <img src="docs/media/cuttle-showcase.webp" alt="cuttle demo above two screenshots showing WebP conversion settings and the finished result. Open the MP4." width="744">
  </a>
</p>

<p align="center">
  <a href="https://github.com/savikov/cuttle/releases/tag/v0.2.0-beta.1"><strong>Releases</strong></a> ·
  <a href="#formats">Formats</a> ·
  <a href="docs/build.md">Build from source</a>
</p>

<p align="center"><sub>macOS 15+ · Apple Silicon and Intel · beta 1</sub></p>

Drop files from Finder, choose an output, and convert. The menu bar icon opens a compact panel for choosing files, showing the drop target, and opening settings. Conversion runs locally on your Mac, with the media and office engines included in the app.

## Install

Choose the ZIP for your Mac under [Releases → Assets](https://github.com/savikov/cuttle/releases/tag/v0.2.0-beta.1).

| Mac | Build |
| --- | --- |
| Apple Silicon (M series) | `macos-arm64.zip` |
| Intel | `macos-x86_64.zip` |

Unzip the download, move `cuttle.app` to **Applications**, and open it. Look for cuttle in the menu bar.

> [!NOTE]
> Beta builds are signed ad hoc and have not been notarized by Apple. The release page lists what has been tested.

## Convert

1. Drag one or more files onto the drop target, or choose **Open Files…** from the menu bar.
2. Select a destination format. A batch offers the actions shared by all selected files.
3. Convert and choose **Show in Finder** to reveal the results. Drop new files onto the panel to start again.

For images, adjust **Quality** to control compression, limit the **Maximum edge** to resize while preserving proportions, or turn on **Remove metadata** to omit source metadata such as EXIF and GPS. Quality starts at 100% in formats with a quality control. The original files stay intact.

## Formats

| Files | Available results |
| --- | --- |
| Images | JPEG, PNG, HEIC, TIFF, GIF, BMP, WebP, JPEG XL, and AVIF when macOS supports encoding it. Compatible images can also be combined into a PDF. |
| PDF | Merge files, split pages, export pages as PNG or JPEG, extract embedded text. |
| Video | MP4, MOV, WebM, and MKV. Audio can also be extracted. |
| Audio | MP3, M4A, WAV, FLAC, and Opus. |
| Office files | PDF, DOCX or ODT for documents, XLSX or ODS for spreadsheets, PPTX or ODP for presentations. |
| Any local files | Create ZIP or TAR.GZ archives, or copy files with a filename prefix. |

Mixed extensions are supported when the files share an action. See the [format table](docs/formats.md) for input extensions and limitations.

## Project links

[Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)

Found a bug or need a format? Include your cuttle version, macOS version, input format, and steps to reproduce. [Open an issue](https://github.com/savikov/cuttle/issues/new/choose) or [message me on Telegram](https://t.me/savikov).

cuttle is developed by [Smokin'SexyDrew](https://t.co/w948AYxyPh) and released under the [MIT license](LICENSE). See the [third-party notices](THIRD_PARTY_NOTICES.md) for bundled components.
