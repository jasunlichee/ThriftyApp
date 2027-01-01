# Thrifty

Thrifty is a SwiftUI spending tracker for iPhone. Track purchases against a monthly budget, organize spending with your own categories, and review past months in one place.

## Features

- **Monthly budget:** a spending ring and a summary of spending versus budget. Hold and drag around the ring to inspect each category.
- **Purchases:** add and edit purchases, search, sort by price/date/category, and switch between categorized and uncategorized spending. Settings → Purchase style offers previewed Icon tiles (default), Dots, Labels, and Original colored cards; the choice is saved on the device and applies to Summary and History.
- **Custom categories:** create, rename, or remove categories; choose an icon, one of 24 preset colors, or an exact color using the system Spectrum/Sliders picker. Recently saved colors stay available on the device.
- **History:** monthly cards show spending and budget, with green/red indicating under/over budget. Sort and search purchases within each month.
- **Bank capture (beta):** a Shortcuts notification automation passes supported US purchase-alert text to Thrifty. Recognized purchases are categorized when possible; uncategorized captures prompt for a category. Captures sync to the signed-in account when Thrifty opens.
- **Moneyboard integration:** shared category appearances and statement-backed past-month history, with tracked purchases as the fallback when statement data is unavailable.
- **Payments:** set each card’s monthly due day once, with automatic next-due dates, recognizable bank logos for 24 issuers, the same monthly-day wheel for recurring payments, and optional reminders one day before a due date.
- **Dark mode:** switch appearance from Settings.
- **Widgets (iOS 17+):** three Home Screen sizes plus circular and inline Lock Screen widgets. See your remaining budget, an adaptive amount left to spend today, and recent purchases. Home Screen widgets offer Amount Left or Amount Spent and Automatic, Light, and Dark appearances.

## See Thrifty in action

App screenshots were captured on an iPhone using an isolated demo account. Widget and purchase-style previews below are rendered from their actual SwiftUI views. All merchants, purchases, statements, and payment schedules are synthetic; no customer data appears here.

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

Green/red history cards show months under/over budget. For each day of a past month, History uses Moneyboard statement entries when available and Thrifty’s tracked entries otherwise. This selects one source per day across all cards, without adding both copies. Monthly bills (planned payments and detected recurring charges) are excluded from historical totals and purchase lists, with original records preserved. Category names, icons, and colors are customizable and shared with Moneyboard through the account integration.

### Choose your purchase style

Settings → Purchase style shows tappable sample previews for **Icon tiles**, **Dots**, **Labels**, and the **Original** full-color cards. Icon tiles is the default. Your selection is saved on the device and updates Summary and History. The category editor also shows a clearly marked test purchase using the selected style, so you can preview icon and color changes without adding spending.

| Light | Dark |
| --- | --- |
| <img src="docs/screenshots/purchase-styles-light.png" alt="Icon tiles, dots, labels, and original purchase rows in light mode" width="320"> | <img src="docs/screenshots/purchase-styles-dark.png" alt="The same four purchase styles in dark mode" width="320"> |

### Make it yours and stay on top of payments

| Choose an icon | Pick a color | Cards and recurring payments |
| --- | --- | --- |
| <img src="docs/screenshots/feature-category-icons.png" alt="Category editor and icon selection grid" width="235"> | <img src="docs/screenshots/feature-category-colors.png" alt="Category color picker and 24 preset swatches" width="235"> | <img src="docs/screenshots/feature-payments.png" alt="Card due dates, recurring payments, and reminder toggle" width="235"> |

Choose from 50 icons and 24 preset colors, or use the system color picker's Spectrum/Sliders controls. Recently saved colors make reuse easy. Use the scrolling wheel to choose each card’s monthly due day once; the next due date advances automatically. For days 29–31, shorter months use their last day and later months restore the chosen day. Track recurring subscriptions alongside cards, with optional reminders one day before payment. Moneyboard’s opted-in sync imports planned bills plus detected recurring charges with service logos. Phone edits, pauses, and deleted synced schedules survive subsequent syncs. Issuer logos are bundled for offline use; see [bank logo sources](docs/bank-logos.md).

### Capture, categorize, and use it after dark

| Add a purchase | Categorize new spending | Dark mode |
| --- | --- | --- |
| <img src="docs/screenshots/feature-new-purchase.png" alt="Manual purchase entry with name, amount, date, and category" width="235"> | <img src="docs/screenshots/feature-uncategorized.png" alt="Uncategorized purchase filter ready for review" width="235"> | <img src="docs/screenshots/feature-home-dark.png" alt="Monthly spending overview in dark mode" width="235"> |

Enter a purchase manually or use bank notification capture (beta). Thrifty suggests a category when it can; purchases it cannot confidently classify stay visible under Uncategorized. Night Mode changes the app's appearance from Settings.

<details>
<summary>Dark mode purchase list</summary>

<img src="docs/screenshots/feature-purchases-dark.png" alt="Colored purchases and monthly summary in dark mode" width="280">

</details>

### Your budget at a glance

| Small Home Screen widget | Medium Home Screen widget | Large Home Screen widget |
| --- | --- | --- |
| <img src="docs/screenshots/widgets/small-light.png" alt="Category ring with a whole-dollar remaining balance" width="180"> | <img src="docs/screenshots/widgets/medium-light.png" alt="Remaining balance, spent and budget rows, and a daily over-budget pill" width="300"> | <img src="docs/screenshots/widgets/large-light.png" alt="Budget overview with the latest colored purchase cards" width="260"> |

The small widget keeps just the category ring, a whole-dollar amount, and a small “left” or “spent” label. Medium adds larger Spent/Budget rows and a green or red pill showing how much is left to spend today or how much you are over. Large adds your four latest purchases with their category icons and colors. Ring balances round to the nearest dollar; detailed amounts retain cents. Tap the widget or a purchase row to open Summary, without jumping into the purchase editor.

Today's spending allowance adapts to your month: the budget left at the start of today is divided by the remaining calendar days, including today, then today's purchases reduce that allowance. For example, $375 remaining with 15 days left gives a $25 allowance; spending $10 today leaves $15. The calculation rebalances at midnight, uses the synced account budget, and excludes Moneyboard bill payments just like the app's spending summary.

| Circular Lock Screen | Inline Lock Screen |
| --- | --- |
| <img src="docs/screenshots/widgets/circular-dark.png" alt="Monochrome budget progress ring with a whole-dollar balance" width="100"> | <img src="docs/screenshots/widgets/inline-dark.png" alt="Compact remaining budget text for above the Lock Screen clock" width="250"> |

| Spent ring | Spent inline |
| --- | --- |
| <img src="docs/screenshots/widgets/circular-spent-dark.png" alt="Lock Screen ring showing the monthly amount spent" width="100"> | <img src="docs/screenshots/widgets/inline-spent-dark.png" alt="Monthly amount spent above the Lock Screen clock" width="250"> |

Add **Spending budget** from the Home Screen widget gallery and swipe between its three sizes. Long-press an added widget → **Edit Widget** to choose **Amount Left** or **Amount Spent**, alongside Automatic, Light, or Dark appearance. On the Lock Screen, add **Budget ring — Left / Spent** below the clock, or **Budget balance — Left / Spent** in the date area above it. Both Lock Screen types have separate Left and Spent versions. Every widget prompts for sign-in after logout. iOS controls when requested widget refreshes appear.

<details>
<summary>Dark Home Screen widgets and signed-out state</summary>

| Small | Medium | Large |
| --- | --- | --- |
| <img src="docs/screenshots/widgets/small-dark.png" alt="Small budget ring in dark mode" width="180"> | <img src="docs/screenshots/widgets/medium-dark.png" alt="Dark budget widget with daily spending status" width="300"> | <img src="docs/screenshots/widgets/large-dark.png" alt="Dark budget widget with recent purchases" width="260"> |

<img src="docs/screenshots/widgets/small-signed-out.png" alt="Sign in to Thrifty prompt instead of account spending" width="180">

</details>

See [widget behavior, calculations, and local data sharing](docs/widgets.md).

## Set up bank capture

Requires **iOS 27** and purchase alerts enabled in the bank's own app.

1. Sign into Thrifty and enable **Settings → Bank purchases → Capture bank purchases**.
2. Open **Setup guide**, tap **Add Shortcut** in the top-right corner, and swipe through the illustrated steps. Yellow highlights indicate the relevant controls on the first four pages.
3. In Shortcuts, tap **Edit**, tap the blue **App** field, and choose your banking apps.
4. Keep notification **Body** connected to **Capture Bank Purchase** from the installed Thrifty app. Enable the automation and approve any requested permissions.
5. Repeat setup for each bank. After the next supported purchase alert, open Thrifty to sync the capture. Repeated alerts are checked for duplicates.



The last example intentionally shows **Automation is turned off**; that banner must disappear when setup is complete. Pressing Play without a notification supplies no purchase text.

**Shortcut template:** [Thrifty Bank Notification](https://www.icloud.com/shortcuts/0f3fb13425e04883a80b7d6a52a7ed94) uses **Capture Bank Purchase** from regular Thrifty. Choose your bank app and enable the automation after adding it. See [TestFlight preparation](docs/testflight.md).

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

The main scheme also embeds **ThriftyWidgets**. The app and extension must both be provisioned for the same App Group. When building a fork under a different developer team, register your own group and update both entitlement files plus `WidgetBudgetStore.groupIdentifier` in `Shared/WidgetBudget.swift`. Widgets read a protected local snapshot; they do not load Firebase or receive sign-in credentials.

The local demo launch argument `--thrifty-demo` is available in Debug builds and avoids Firebase account access. Automated UI checks use only synthetic local fixtures.

## Repository credential checks

Run `python3 scripts/check-secrets.py --staged` before committing, or enable the included hook with `git config core.hooksPath .githooks`. The hook is enabled in the development checkout. GitHub Actions repeats the pattern scan on pushes and pull requests. This is a guard against common credential patterns, not proof that arbitrary secrets can never be committed.

The Firebase client configuration is now excluded from tracking and remains local for builds. **The published main history has also been rewritten to remove that file. Previously downloaded clones, forks, cached pages, and old commit URLs may still retain copies.** Firebase client API keys identify the project and are not admin credentials, but API restrictions and Firebase access rules still matter. No server permissions or keys were changed during this cleanup. [Firebase guidance](https://firebase.google.com/support/faq#api-keys-are-not-secret)

## Development notes

- [App behavior and implementation notes](docs/app-improvements.md)
- [Widgets, adaptive daily spending, and account privacy](docs/widgets.md)
- [Bank notification formats and evidence](docs/bank-notification-formats.md)
- [Moneyboard statement sharing](docs/shared-statements.md)
- [Shared category icons and colors](docs/category-appearances.json)
- [Local notification proof of concept](docs/chase-notification-poc.md)
- [TestFlight checklist and suggested beta notes](docs/testflight.md)
- [Xcode Cloud secret configuration](docs/xcode-cloud.md)
- [Bank capture beta feedback template](docs/beta-feedback.md)

The merchant classifier includes MIT-licensed derived data; attribution is retained in the source and in-app Acknowledgments.
