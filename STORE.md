# Publishing MetaScrub on the Mac App Store

This guide takes you from the source folder to a submitted build. It assumes an Apple Developer Program membership ($99 a year).

## 1. One-time setup

1. Install **Xcode** from the Mac App Store (free, about 10 GB).
2. Point the command line at it:
   ```bash
   sudo xcode-select -s /Applications/Xcode.app
   ```
3. In Xcode, open **Settings → Accounts** and sign in with your Apple Developer account.

## 2. Generate the Xcode project

```bash
cd path/to/MetaScrub
./setup_xcode.sh
open MetaScrub.xcodeproj
```

The script downloads ExifTool and XcodeGen, then writes `MetaScrub.xcodeproj` from `project.yml`. Run it again after any change to `project.yml`. Code changes in `Sources/` don't need it.

## 3. Set your identity

In Xcode, select the **MetaScrub** target, then **Signing & Capabilities**:

- **Team**: your developer team.
- **Bundle Identifier**: change `com.example.metascrub` to your own, such as `ro.heraldist.metascrub`. It can't change after the first upload. To keep it across project regenerations, put the same value in `project.yml` (`PRODUCT_BUNDLE_IDENTIFIER`, and your team ID in `DEVELOPMENT_TEAM`).

App Sandbox and Hardened Runtime are already on. The entitlements are:

| Entitlement | Why |
|---|---|
| App Sandbox | Required for the Mac App Store |
| User Selected File: Read/Write | Read what you drop or choose, write copies to the folder you pick |
| App-Scoped Bookmarks | Remember the output folder between launches |

There is no network entitlement: MetaScrub never goes online.

## 4. Test the sandboxed build

Press **⌘R** and run through this list before you upload:

- Drop a folder, press **Start**, and pick an output folder when asked. The copies should appear in `<folder> clean` there.
- Quit, reopen and run again. The app should reuse the saved folder without asking.
- Try **Pause**, **Stop**, the **Report** screen and the **Original** and **Copy** buttons.
- Drop a video and a layered PSD.

If a run fails with a file access error, check the Console app for `Sandbox: deny` lines from MetaScrub or perl, and send them to me.

## 5. Create the app in App Store Connect

At [appstoreconnect.apple.com](https://appstoreconnect.apple.com) → **Apps → + → New App**:

- Platform: macOS
- Name: MetaScrub (it has to be unique on the store; have a backup ready, such as "MetaScrub: Photo Metadata")
- Bundle ID: the one from step 3
- SKU: anything, such as `metascrub-001`

## 6. Upload a build

In Xcode: **Product → Archive**. When the Organizer opens, choose **Distribute App → App Store Connect → Upload**. After processing (10 to 30 minutes), the build appears under your app's **macOS App** version.

## 7. Store listing

### Category
Primary: **Photo & Video**. Secondary: **Utilities**.

### Subtitle (30 characters)
`Clean photo and video metadata`

### Promotional text (170 characters)
`Drop a folder, pick what to strip, press Start. MetaScrub writes clean copies of your photos and videos and leaves the originals untouched.`

### Description
```
Every photo and video carries hidden data: where you shot it, which camera and serial number, which apps edited it, and sometimes the full prompt that generated it. MetaScrub removes what you choose before your files leave your Mac.

DROP, PICK, START
Drag in a folder of photos or videos. Tap the categories you want gone, choose where the copies go, and press Start. Pause or stop at any time.

YOU CHOOSE WHAT GOES
• Location: GPS coordinates, city, country
• Camera and lens: model, serial numbers, settings
• Dates and times
• Software and edit history from Photoshop, Lightroom and Capture One
• Prompts and settings that AI image tools write into PNG files
• Author and copyright, captions and keywords, thumbnails, color profile
• Embedded provenance records
• Everything else not listed

YOUR ORIGINALS STAY SAFE
MetaScrub writes cleaned copies into a new folder and never modifies the files you drop in. An optional check compares the image and sound data before and after, so you know only metadata changed.

A CLEAR REPORT
See every file's result at a glance: clean, with notes or failed. Open any group to read the details and jump to the file in Finder.

WORKS WITH
JPEG, PNG, TIFF, PSD, HEIC, WebP, MP4, MOV, M4V and 3GP. Videos are never re-encoded.

PRIVATE BY DESIGN
Everything runs on your Mac. MetaScrub has no internet access, no accounts and no tracking.

MetaScrub is built on ExifTool by Phil Harvey.
```

### Keywords (100 characters)
`metadata,exif,gps,privacy,remove,strip,photo,video,location,clean,iptc,xmp,batch`

### Screenshots
Mac screenshots must be 16:10, one of: 1280×800, 1440×900, 2560×1600 or 2880×1800. Suggested set:

1. The main screen with a folder loaded and categories selected
2. A run in progress with the segmented ring
3. The finished state
4. The Report screen
5. A review list with notes

Take them with **⌘⇧4**, then Space, and click the window. Resize the window first so the shot matches one of the sizes above.

### Privacy
- **Privacy Policy URL**: required. A one-paragraph page saying MetaScrub collects no data, processes files locally and has no network access is enough.
- **App Privacy → Data Collection**: answer **No, we do not collect data from this app**. The label then reads "Data Not Collected".

### Age rating
Answer **None** to every content question (4+).

### Review notes
```
MetaScrub removes metadata from photos and videos the user selects. To test:
1. Drag any folder of JPEG or MP4 files onto the window (or click Choose Folder).
2. Press Start and pick any folder as the output location.
3. Cleaned copies appear in "<folder> clean". Originals are never modified.

The app runs the bundled ExifTool (Perl script, Artistic License) with the Perl that ships with macOS. It has no network access and collects no data.
```

## Known limits for review

- **Perl**: the app runs ExifTool with macOS's built-in `/usr/bin/perl`. Other ExifTool-based apps on the store do the same. If a future macOS drops Perl, the app shows an error and needs an update that bundles its own Perl.
- **Content Credentials**: the store text presents MetaScrub as a privacy tool and doesn't headline AI-label removal. A reviewer may still ask about the "Content Credentials (C2PA)" button; its tooltip explains what it does and that platforms use the data to label AI images.

## Updates

1. Raise `MARKETING_VERSION` (such as 1.1) and `CURRENT_PROJECT_VERSION` (such as 2) in `project.yml`.
2. Run `./setup_xcode.sh`, then **Product → Archive** and upload.
3. In App Store Connect, add a new version, write "What's New" and submit.
