# Thrifty

Thrifty is a SwiftUI spending tracker for iPhone. Track purchases against a monthly budget, organize spending with your own categories, and review past months in one place.

## Features

- **Monthly budget:** a spending ring and a summary of spending versus budget. Hold and drag around the ring to inspect each category.
- **Purchases:** add and edit purchases, search, sort by price/date/category, and switch between categorized and uncategorized spending.
- **Custom categories:** create, rename, or remove categories; choose an icon, one of 24 preset colors, or an exact color using the system Spectrum/Sliders picker. Recently saved colors stay available on the device.
- **History:** monthly cards show spending and budget, with green/red indicating under/over budget. Sort and search purchases within each month.
- **Bank capture (beta):** a Shortcuts notification automation passes supported US purchase-alert text to Thrifty. Recognized purchases are categorized when possible; uncategorized captures prompt for a category. Captures sync to the signed-in account when Thrifty opens.
- **Moneyboard integration:** shared category appearances and statement-backed past-month history, with tracked purchases as the fallback when statement data is unavailable.
- **Payments:** separate card due dates, recurring payments, and optional reminders one day before a due date.
- **Dark mode:** switch appearance from Settings.

## Screenshots

The app screenshots use an isolated local demo with synthetic purchases, not a customer's account. Setup examples come from the supplied Shortcuts walkthrough. The demo has an extra Categories tab for testing; regular Thrifty manages categories in Settings.

<p>
  <img src="docs/screenshots/home-demo.png" alt="Thrifty monthly spending summary with synthetic data" width="230">
  <img src="docs/screenshots/setup-1.png" alt="Full-screen guide: add the bank notification shortcut" width="230">
  <img src="docs/screenshots/setup-3.png" alt="Full-screen guide: choose the notification App field" width="230">
</p>

## Set up bank capture

Requires **iOS 27** and purchase alerts enabled in the bank's own app.

1. Sign into Thrifty and enable **Settings → Bank purchases → Capture bank purchases**.
2. Open **Setup guide**, tap **Add Shortcut** in the top-right corner, and swipe through the illustrated steps. Yellow highlights indicate the relevant controls on the first four pages.
3. In Shortcuts, tap **Edit**, tap the blue **App** field, and choose your banking apps.
4. Keep notification **Body** connected to **Capture Bank Purchase** from the installed Thrifty app. Enable the automation and approve any requested permissions.
5. Repeat setup for each bank. After the next supported purchase alert, open Thrifty to sync the capture. Repeated alerts are checked for duplicates.

<p>
  <img src="docs/screenshots/setup-2.png" alt="Tap Edit in Shortcuts" width="200">
  <img src="docs/screenshots/setup-4.png" alt="Choose bank apps in Shortcuts" width="200">
  <img src="docs/screenshots/setup-5.png" alt="Enable the automation; the example shows the off state" width="200">
</p>

The last example intentionally shows **Automation is turned off**; that banner must disappear when setup is complete. Pressing Play without a notification supplies no purchase text.

**Template status:** the currently linked shared template targets the development app **Thrifty Trip Test**. A regular Thrifty/TestFlight build needs the action replaced with Capture Bank Purchase from regular Thrifty, or a new template shared from that app. See [TestFlight preparation](docs/testflight.md).

### Bank compatibility

| Coverage | Status |
| --- | --- |
| Chase and Wells Fargo | Targeted rules tested against synthetic equivalents of user-observed purchase formats; a real Wells Fargo capture was reported working. This does not verify every alert type or locked-phone delivery. |
| Bank of America, Capital One, American Express, Discover, Citi, U.S. Bank, PNC, Truist, TD Bank, USAA, Navy Federal, Regions, Citizens, Fifth Third, Huntington, Santander, Ally, SoFi, BMO, HSBC, Synchrony, Barclays | Shared purchase/charge grammars and bank labels are synthetic-tested. Actual bank notification formats and delivery still need real-device verification. |

This is **not universal bank support**. Only clear US-dollar purchase messages matching implemented rules are captured. Ambiguous amounts, unsupported currencies, truncated notifications, and unknown formats are rejected. Security alerts, declined purchases, refunds, payments, transfers, and statements do not create spending entries. Raw notification text and card suffixes are not retained. Duplicate matching is merchant + amount within ten minutes, not a bank transaction identifier.

Bank app notification text can vary by product, app version, language, and alert settings. Selecting an app in Shortcuts does not guarantee its message format is supported. [Parser coverage and validation](docs/bank-notification-formats.md)

## Build locally

1. Open `Thrifty.xcodeproj` in a compatible Xcode installation. The latest build was checked with Xcode 27.2; the deployment target remains iOS 16, with notification automation setup gated to iOS 27.
2. Download your own **GoogleService-Info.plist** from Firebase Console → Project settings → the registered iOS app, and place it at `Thrifty/GoogleService-Info.plist`. It is deliberately excluded from Git. Do not commit service-account credentials, signing keys, or local environment files.
3. Select scheme **Thrifty**, choose your signing team/device, and build. Firebase Authentication and Firestore access must be configured for your own Firebase project. The existing URL scheme/Google sign-in configuration must match that project's iOS client.
4. The separate **ThriftyChasePOC** scheme is an isolated local notification-parser test app, not the release target.

The local demo launch argument `--thrifty-demo` is available in Debug builds and avoids Firebase account access. Automated UI checks use only synthetic local fixtures.

## Repository credential checks

Run `python3 scripts/check-secrets.py --staged` before committing, or enable the included hook with `git config core.hooksPath .githooks`. The hook is enabled in the development checkout. GitHub Actions repeats the pattern scan on pushes and pull requests. This is a guard against common credential patterns, not proof that arbitrary secrets can never be committed.

The Firebase client configuration is now excluded from tracking and remains local for builds. **The published main history has also been rewritten to remove that file. Previously downloaded clones, forks, cached pages, and old commit URLs may still retain copies.** Firebase client API keys identify the project and are not admin credentials, but API restrictions and Firebase access rules still matter. No server permissions or keys were changed during this cleanup. [Firebase guidance](https://firebase.google.com/support/faq#api-keys-are-not-secret)

## Development notes

- [App behavior and implementation notes](docs/app-improvements.md)
- [Bank notification formats and evidence](docs/bank-notification-formats.md)
- [Moneyboard statement sharing](docs/shared-statements.md)
- [Shared category icons and colors](docs/category-appearances.json)
- [Local notification proof of concept](docs/chase-notification-poc.md)
- [TestFlight checklist and suggested beta notes](docs/testflight.md)
- [Bank capture beta feedback template](docs/beta-feedback.md)

The merchant classifier includes MIT-licensed derived data; attribution is retained in the source and in-app Acknowledgments.
