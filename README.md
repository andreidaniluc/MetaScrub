# MetaScrub

A Mac app for removing metadata from images and videos. Drag a folder (or a few files) onto the window, pick what to remove with the category buttons, then press Start. You can pause or stop at any time, and the Report screen shows every file's result. MetaScrub never changes your originals: it writes cleaned copies into a `<folder> clean` folder inside the location you choose.

Works on macOS 13 Ventura and later, on both Apple Silicon and Intel Macs. It handles JPEG, PNG, TIFF, PSD/PSB, HEIC and WebP images, plus MP4, MOV, M4V and 3GP videos. Videos aren't re-encoded: MetaScrub rewrites only the metadata boxes around the picture and sound.

## Build it

You need Apple's Command Line Tools. Full Xcode isn't required.

```bash
xcode-select --install          # once, if you don't have the tools yet
cd path/to/MetaScrub
chmod +x build.sh
./build.sh
```

You get two files in `build/`:

- `MetaScrub.app`: drag it into Applications.
- `MetaScrub.zip`: send this file to other people.

The first build downloads ExifTool from GitHub into `vendor/`. Later builds update it.

To change the name or bundle ID, run for example:

```bash
APP_NAME="MetaScrub" BUNDLE_ID="ro.andy.metascrub" VERSION="1.0" ./build.sh
```

## Two ways to build

- `./build.sh` makes a standalone app for yourself and friends. It needs only the Command Line Tools.
- `./setup_xcode.sh` makes an Xcode project for the Mac App Store, with App Sandbox, a privacy manifest and the icon in an asset catalog. It needs full Xcode. **STORE.md** walks through signing, uploading and the store listing.

Both builds ask where to save the copies the first time you press Start, then remember the folder. Change it with **Save to** on the main screen.

## Share it with friends

The build signs the app ad hoc, without an Apple Developer account. People who download it see a warning on the first launch:

1. Unzip it and drag MetaScrub into Applications.
2. Double-click it. macOS says it can't verify the developer. Click **Done**.
3. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to the MetaScrub message.

After that, it opens normally.

## Release it publicly

For a release without that warning, join the Apple Developer Program ($99 a year), then sign and notarize:

```bash
SIGN_ID="Developer ID Application: Your Name (TEAMID)" ./build.sh
xcrun notarytool submit build/MetaScrub.zip --keychain-profile "notary" --wait
xcrun stapler staple build/MetaScrub.app
ditto -c -k --keepParent build/MetaScrub.app build/MetaScrub.zip   # zip the stapled app again
```

Set up the `notary` profile once with `xcrun notarytool store-credentials`.

## What each checkbox removes

| Checkbox | Default | What it covers |
|---|---|---|
| Location | on | GPS, city, region, country (including iPhone and camera video location) |
| Camera and lens | on | Make, model, serial numbers, lens, exposure settings, maker notes |
| Dates and times | off | Capture, creation and modification dates. In videos, the container timestamps are set to zero |
| Software and edit history | on | App names, Photoshop/Lightroom history, document IDs, develop settings |
| AI prompts and generator settings | on | Prompts, seeds and workflows from Stable Diffusion, ComfyUI, InvokeAI, NovelAI and similar tools (PNG) |
| Content Credentials (C2PA) | off | Signed provenance records and AI source labels |
| Author and copyright | off | Creator, copyright, credit line, contact details |
| Titles, captions and keywords | off | Titles, descriptions, keywords, ratings |
| Thumbnails and previews | on | Embedded preview images and video cover art |
| Color profile | off | The ICC profile. Removing it can shift colors |
| Everything else | on | Anything not listed. With this on, only the unchecked categories survive |

MetaScrub always keeps orientation and print resolution, so images don't rotate or turn into 72 dpi files.

The rules live in `Resources/categories.json`. To change what a checkbox does, edit that file and rebuild.

## Good to know

- **Pixels and sound stay untouched.** ExifTool rewrites only the metadata. With "Check that pixels and sound are unchanged" on, MetaScrub compares the image or video data before and after and throws the copy away if anything differs.
- **Video specifics.** Some cameras (GoPro, DJI drones) record GPS inside a data track alongside the video. That track is part of the recording, so MetaScrub can't remove it; strip it with a video editor or `ffmpeg -map 0:v -map 0:a -c copy`. Video container dates can't be deleted, so MetaScrub sets them to zero.
- **Layered files.** Layered TIFFs and PSDs store a copy of every Photoshop layer, and that data can carry its own metadata, including Content Credentials from placed images. MetaScrub cleans the file's metadata but leaves the layer data alone, and marks these files with a note. To clean the layers too, flatten the file or rasterize the placed layers in Photoshop first.
- **Some marks live in the pixels.** Invisible watermarks such as Google's SynthID sit in the image itself. No metadata tool removes them.
- **Content Credentials.** Instagram, TikTok and YouTube read C2PA data to label AI-generated content, and the EU AI Act requires disclosure of realistic AI images. Removing the data from a file doesn't change what you have to disclose. Adobe also keeps cloud copies of some manifests that it can match to an image.
- **Speed.** MetaScrub runs up to four ExifTool workers at once. Huge TIFFs and long 4K videos (1 GB and up) take roughly 20 to 60 seconds each, mostly for the pixel check.

## How it works

- `Sources/ScrubApp.swift`: app entry point and saved checkbox settings
- `Sources/Views.swift`: the window, drop zone, checkboxes and progress list
- `Sources/Cleaner.swift`: finds the images, runs the workers, writes each file under a hidden temporary name and renames it when it's finished
- `Sources/ExifTool.swift`: keeps ExifTool running in `-stay_open` mode, so Perl starts once per worker
- `Sources/Config.swift`: turns the checkboxes into ExifTool arguments
- `Resources/categories.json`: the categories and their tags
- `Resources/scrub_exiftool_config.pl`: teaches ExifTool the PNG text fields that AI generators write

MetaScrub uses the copy of Perl that ships with macOS (`/usr/bin/perl`).

## Credits

MetaScrub bundles [ExifTool](https://exiftool.org) by Phil Harvey, distributed under the same terms as Perl (Artistic License or GPL). Keep this credit and ExifTool's license when you share the app.
