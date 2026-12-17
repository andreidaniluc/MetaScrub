<p align="center">
  <img src="Resources/AppLogo.png" width="128" height="128" alt="MetaScrub logo">
</p>

<h1 align="center">MetaScrub</h1>

<p align="center">Remove hidden metadata from photos and videos on your Mac.<br>
Drop a folder, pick what to strip, press Start. Your originals stay untouched.</p>

---

Every photo and video carries data you can't see: where you shot it, the camera's serial number, which apps edited it, and sometimes the full prompt that generated it. MetaScrub writes clean copies of your files with the metadata you choose removed, and checks that the pixels and sound came through unchanged.

MetaScrub runs entirely on your Mac. It has no network access, no accounts and no tracking.

## Features

- **Drag and drop.** Drop a folder, or a few photos and videos, onto the window. MetaScrub counts the files and waits for you to press Start.
- **Category buttons.** Eleven buttons, each with a full description of what it removes. Tap to select, tap again to keep.
- **Start, Pause, Stop.** Pause finishes the files already in progress, then waits. Stop skips the rest and lists them in the report.
- **Live progress.** A segmented ring shows clean, flagged, failed and skipped files, weighted by size, with elapsed and remaining time.
- **Visual report.** Cards for each result open a list of the files, with the note for each one and buttons that show the original or the copy in Finder.
- **Safe by default.** Originals are never modified. Each copy is written under a temporary name and renamed when it's complete, so a stopped run can't leave half-written files.
- **Pixel and sound check.** Optionally compares the image or video data before and after, and discards any copy whose data changed.
- **Video without re-encoding.** MP4 and MOV metadata is rewritten in place; picture and sound stay bit-for-bit identical.

## What it can remove

| Category | Default | Covers |
|---|---|---|
| Location | on | GPS coordinates, altitude, direction, city, region, country |
| Camera and lens | on | Make, model, serial numbers, lens, exposure settings, maker notes |
| Dates and times | off | Capture, creation and modification dates and time zones. Video container dates are set to zero |
| Software and edit history | on | App names, Photoshop and Lightroom history, document IDs, develop settings |
| AI prompts and generator settings | on | Prompts, seeds and workflows from Stable Diffusion, ComfyUI, InvokeAI, NovelAI and similar tools (PNG) |
| Content Credentials (C2PA) | off | Signed provenance records and AI source labels |
| Author and copyright | off | Creator, copyright notice, credit line, contact details |
| Titles, captions and keywords | off | Titles, descriptions, comments, keywords, ratings |
| Thumbnails and previews | on | Embedded preview images and video cover art |
| Color profile | off | The ICC profile. Removing it can shift colors |
| Everything else | on | Anything not listed. With this on, only unchecked categories survive |

MetaScrub always keeps orientation and print resolution, so images don't rotate or drop to 72 dpi.

**Supported formats:** JPEG, PNG, TIFF, PSD/PSB, HEIC, WebP, MP4, MOV, M4V and 3GP.

## Requirements

- macOS 13 Ventura or later, Apple Silicon or Intel
- To build: Apple's Command Line Tools (`xcode-select --install`), or full Xcode for the App Store build

## Build

### Standalone app

```bash
./build.sh
```

This downloads ExifTool, compiles a universal binary and writes `build/MetaScrub.app` plus `build/MetaScrub.zip` for sharing. Set your own name or bundle ID with environment variables:

```bash
APP_NAME="MetaScrub" BUNDLE_ID="ro.andy.metascrub" VERSION="1.0" ./build.sh
```

The standalone build is signed ad hoc. On another Mac, the first launch needs **System Settings → Privacy & Security → Open Anyway**. For distribution without that warning, sign with a Developer ID and notarize:

```bash
SIGN_ID="Developer ID Application: Your Name (TEAMID)" ./build.sh
xcrun notarytool submit build/MetaScrub.zip --keychain-profile "notary" --wait
xcrun stapler staple build/MetaScrub.app
```

### Mac App Store

```bash
./setup_xcode.sh
open MetaScrub.xcodeproj
```

The script fetches ExifTool and [XcodeGen](https://github.com/yonaskolb/XcodeGen) and generates an Xcode project with App Sandbox, Hardened Runtime, a privacy manifest and the icon in an asset catalog. [STORE.md](STORE.md) covers signing, testing, uploading and the store listing.

## How it works

MetaScrub is a SwiftUI app that drives [ExifTool](https://exiftool.org) in `-stay_open` mode, with up to four workers running in parallel.

| File | Role |
|---|---|
| `Sources/ScrubApp.swift` | App entry point, saved settings, output folder bookmark |
| `Sources/Views.swift` | Main screen, category buttons, progress ring, report, review lists |
| `Sources/Theme.swift` | Colors, glass cards, button styles, formatting |
| `Sources/Cleaner.swift` | Loads files, runs the workers, pause and stop, writes copies safely |
| `Sources/ExifTool.swift` | Long-running ExifTool process per worker |
| `Sources/Config.swift` | Turns the selected categories into ExifTool arguments |
| `Resources/categories.json` | The categories, their tags and descriptions |
| `Resources/scrub_exiftool_config.pl` | Teaches ExifTool the PNG text fields that AI generators write |
| `project.yml` | XcodeGen spec for the App Store build |

Each category owns its own set of tags, so removing one never touches another. For video, "Everything else" removes metadata group by group, so it can keep Content Credentials when that button is off. The rules were tested on images and videos across every combination of buttons, with identical pixel and media data in every run.

To change what a button does, edit `Resources/categories.json` and rebuild.

## Limits

- **Layered files.** Layered TIFF and PSD files store a copy of each Photoshop layer, and that data can carry its own metadata. MetaScrub cleans the file's metadata but leaves layer data alone, and flags these files in the report.
- **Data tracks.** GoPro and DJI cameras record GPS in a separate data track inside the video. That track is part of the recording; remove it with `ffmpeg -i in.mp4 -map 0:v -map 0:a -c copy out.mp4`.
- **Pixel watermarks.** Invisible watermarks such as Google's SynthID live in the image itself. No metadata tool removes them.
- **Content Credentials.** Platforms such as Instagram, TikTok and YouTube read C2PA data to label AI-generated content, and the EU AI Act requires disclosure of realistic AI images. Removing the data from a file doesn't change what you're required to disclose.
- **Perl.** ExifTool runs on the Perl that ships with macOS (`/usr/bin/perl`).

## Credits

MetaScrub bundles [ExifTool](https://exiftool.org) by Phil Harvey, distributed under the same terms as Perl. MetaScrub uses it under the Artistic License; keep this credit and ExifTool's license when you redistribute the app.
