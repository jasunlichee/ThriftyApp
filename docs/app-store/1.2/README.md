# App Store media for Thrifty 1.2

These are captures of the current app UI with synthetic local purchases and payments. The capture app runs with `--thrifty-demo --thrifty-readme-fixtures`, never signs into an account, and never writes sample spending to Firebase. Card suffixes `0000` and `1111` are fixtures.

## Screenshot order

Use the ten PNGs in `screenshots/`, in filename order, for the English (U.S.) iPhone large-display set. Each capture is 1320 × 2868 pixels. The app currently targets iPhone only.

| File | Feature |
| --- | --- |
| 01-home-light.png | Monthly spending, budget, and category ring |
| 02-purchases-date.png | Purchase cards grouped by date |
| 03-uncategorized.png | Purchases waiting for a category |
| 04-history.png | Monthly history with over/under-budget cards |
| 05-history-month.png | A month's purchases and budget totals |
| 06-categories.png | Custom categories and icons |
| 07-category-colors.png | Category colors and presets |
| 08-payments.png | Card payments, recurring payments, and reminders |
| 09-home-dark.png | Home in dark mode |
| 10-purchases-dark.png | Purchase cards in dark mode |

## Capture workflow

The UI test `ThriftyUITests.testCaptureReadmeFeatureGallery` captures the screens; see [gallery instructions](../../screenshots/README.md). Inspect each chosen screenshot before uploading. Keep raw result bundles and attachment manifests out of Git because they include local device identifiers.

`ThriftyUITests.testRecordAppStorePreview` navigates the same sample data for a screen recording. Start `xcrun simctl io <simulator-id> recordVideo --codec=h264 <output.mov>` after the test prints `THRIFTY_PREVIEW_READY`; stop recording with SIGINT after `THRIFTY_PREVIEW_FINISHED`. Remove automation waits from the recording before export.

The 28-second `previews/thrifty-overview.mp4` uses real screen footage and ends with the captured Payments screen held for reading. It has no music, narration, or personal account data. The export is 886 × 1920, 30 fps, H.264 High Level 4.0, with a silent stereo AAC track. Its beginning, middle, and ending were visually checked. Check Apple's [current preview specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/app-preview-specifications/) before uploading.

`media-manifest.json` records dimensions and SHA-256 checksums for the prepared files, without device identifiers or account information.

Store media is uploaded to the draft App Store version separately from the TestFlight binary. Saving media does not publish an App Store update.
