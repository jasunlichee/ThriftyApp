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

## See Thrifty in action

These screenshots were captured from the app on an iPhone using an isolated demo account. All merchants, purchases, statements, and payment schedules are synthetic; no customer data appears here.

### Know where your money goes

| Monthly overview | Purchases by date | Purchases by category |
| --- | --- | --- |
| <img src="docs/screenshots/feature-home-light.png" alt="Monthly spending ring and budget summary" width="235"> | <img src="docs/screenshots/feature-purchases-date.png" alt="Colored purchase cards grouped by date" width="235"> | <img src="docs/screenshots/feature-purchases-category.png" alt="Purchases grouped under category headings" width="235"> |

The home screen compares spending with your monthly budget. Hold and drag around the ring to inspect a category, or tap Summary to search, sort, and edit purchases. Date and category headings make longer lists easier to scan.

Set your monthly limit in Settings with a dollar field, quick presets, and a daily average preview. Pasted values such as `1,500` and `1.5k` work too. The synced account budget applies throughout the current month; historical months retain their own snapshots.


### Review, organize, and personalize

| Monthly history | A month in detail | Your categories |
| --- | --- | --- |
| <img src="docs/screenshots/feature-history.png" alt="Monthly history with green and red budget cards" width="235"> | <img src="docs/screenshots/feature-history-month.png" alt="Historical month's spending, budget, and purchase list" width="235"> | <img src="docs/screenshots/feature-categories.png" alt="Editable categories with consistent colored icon tiles" width="235"> |

Green/red history cards show months under/over budget. When Moneyboard statements are available for a past month, they supply that month's history; otherwise Thrifty uses tracked purchases. Category names, icons, and colors are customizable and shared with Moneyboard through the account integration.

### Make it yours and stay on top of payments

| Choose an icon | Pick a color | Cards and recurring payments |
| --- | --- | --- |
| <img src="docs/screenshots/feature-category-icons.png" alt="Category editor and icon selection grid" width="235"> | <img src="docs/screenshots/feature-category-colors.png" alt="Category color picker and 24 preset swatches" width="235"> | <img src="docs/screenshots/feature-payments.png" alt="Card due dates, recurring payments, and reminder toggle" width="235"> |

Choose from 50 icons and 24 preset colors, or use the system color picker's Spectrum/Sliders controls. Recently saved colors make reuse easy. Track each card's payment date alongside recurring subscriptions, with optional reminders one day before payment.

### Capture, categorize, and use it after dark

| Add a purchase | Categorize new spending | Dark mode |
| --- | --- | --- |
| <img src="docs/screenshots/feature-new-purchase.png" alt="Manual purchase entry with name, amount, date, and category" width="235"> | <img src="docs/screenshots/feature-uncategorized.png" alt="Uncategorized purchase filter ready for review" width="235"> | <img src="docs/screenshots/feature-home-dark.png" alt="Monthly spending overview in dark mode" width="235"> |

Enter a purchase manually or use bank notification capture (beta). Thrifty suggests a category when it can; purchases it cannot confidently classify stay visible under Uncategorized. Night Mode changes the app's appearance from Settings.

<details>
<summary>Dark mode purchase list</summary>

<img src="docs/screenshots/feature-purchases-dark.png" alt="Colored purchases and monthly summary in dark mode" width="280">

</details>

## Set up bank capture

Requires **iOS 27** and purchase alerts enabled in the bank's own app.

1. Sign into Thrifty and enable **Settings → Bank purchases → Capture bank purchases**.
2. Open **Setup guide**, tap **Add Shortcut** in the top-right corner, and swipe through the illustrated steps. Yellow highlights indicate the relevant controls on the first four pages.
3. In Shortcuts, tap **Edit**, tap the blue **App** field, and choose your banking apps.
4. Keep notification **Body** connected to **Capture Bank Purchase** from the installed Thrifty app. Enable the automation and approve any requested permissions.
5. Repeat setup for each bank. After the next supported purchase alert, open Thrifty to sync the capture. Repeated alerts are checked for duplicates.



The last example intentionally shows **Automation is turned off**; that banner must disappear when setup is complete. Pressing Play without a notification supplies no purchase text.

**Template status:** the currently linked shared template targets the development app **Thrifty Trip Test**. A regular Thrifty/TestFlight build needs the action replaced with Capture Bank Purchase from regular Thrifty, or a new template shared from that app. See [TestFlight preparation](docs/testflight.md).

### Bank compatibility

| Coverage | Status |
| --- | --- |
| Chase and Wells Fargo | Targeted rules tested against synthetic equivalents of user-observed purchase formats; a real Wells Fargo capture was reported working. This does not verify every alert type or locked-phone delivery. |
| Citi Transaction Exceeds alerts | Targeted rule tested against a synthetic equivalent of a user-provided notification; a real capture with this new rule still needs confirmation. |
| Bank of America, Capital One, American Express, Discover, U.S. Bank, PNC, Truist, TD Bank, USAA, Navy Federal, Regions, Citizens, Fifth Third, Huntington, Santander, Ally, SoFi, BMO, HSBC, Synchrony, Barclays | Shared purchase/charge grammars and bank labels are synthetic-tested. Actual bank notification formats and delivery still need real-device verification. |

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
- [Xcode Cloud secret configuration](docs/xcode-cloud.md)
- [Bank capture beta feedback template](docs/beta-feedback.md)

The merchant classifier includes MIT-licensed derived data; attribution is retained in the source and in-app Acknowledgments.
