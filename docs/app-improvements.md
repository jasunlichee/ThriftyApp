# Purchases, categories, bank capture, and payments

## Category and purchase changes

Categories can be added, renamed, recolored, and assigned an icon in Profile → Categories. Changes update existing purchase appearances, including history and the home ring. Deletion moves purchases to Uncategorized and preserves amounts, IDs, dates, and existing saved data. Uncategorized is always available and cannot be renamed or deleted.

`ThriftyUser` now has value semantics, so nested edits publish through `FirebaseService.currentUser`. Existing account documents decode without the optional `customCategories`, `removedCategories`, or `categoryAppearances` fields. The saved purchase representation retains its existing category/icon/theme fields. New fields are optional; no server deployment or Firestore rules change is included.

Purchase text input validates the complete amount before saving. Tags have been removed from purchase entry, cards, and search. The optional legacy field remains solely to avoid dropping existing saved values during account round trips. Search matches purchase names, and deletion acts on visible purchase IDs after filtering and sorting. Category defaults can be removed and restored without creating case variants. The current month is created or moved to the front when loading/activating the app; its starting budget uses the account budget. Account read failures do not create replacement user documents.

## Automatic bank purchases

Regular Thrifty exposes **Capture Bank Purchase**, separate from the existing **Test Chase Notification** action. The POC app and its inbox remain test-only, with no promotion into real purchases.

1. Sign in to regular Thrifty and open Profile → Bank purchases. Enable automatic capture.
2. Configure a Shortcuts Notification trigger for a supported bank. Add **Capture Bank Purchase** from regular Thrifty, mapping Body and optionally Title/Subtitle.
3. Allow running while locked in the shortcut's Info → Privacy settings. Run once unlocked to approve system prompts, and remove UI/display actions for unattended capture.
4. Supported purchase alerts save a sanitized, account-bound local purchase. Regular Thrifty automatically adds queued purchases to spending when next opened or activated. Firestore confirmation marks local rows as imported; failed or offline saves retain the queue. A captured UUID becomes the purchase UUID, so retries do not add that same entry twice.

Categorization first uses the user's consistent prior category for the exact normalized merchant name. Conflicting historical choices remain Uncategorized. A small on-device rule list covers selected restaurants, grocery stores, ride services, and subscriptions, provided their default category still exists. General marketplaces such as Amazon remain Uncategorized. No external AI or bank API is called. Choosing a category on a purchase influences future same-merchant matches.

Uncertain captures request a local notification with no merchant/amount/card details in its content: “A purchase was captured in Thrifty. Tap to categorize it.” The notification opens that purchase for editing after login/import. The current month’s Summary header shows “X uncategorized” only when needed. Tapping it opens the purchase list with Uncategorized selected. The list has a Categorized/Uncategorized segmented selector; historical purchase lists use the same editable view. Saving a category keeps the current list open, moves the purchase into Categorized, and hides the Summary count when it reaches zero. Existing amounts initialize correctly in the editor, so category-only edits do not require re-entering the amount. Notifications depend on user permission; the list remains available when permission is denied. The wording deliberately says captured because spending and cloud sync occur on the next app open.

## Limits and privacy

- The narrow parser currently supports the observed Chase and Wells Fargo purchase shapes plus synthetic/manual formats. Citi is unverified. Unknown or ambiguous formats, declines, refunds, and security alerts create no purchase. Dollar amounts are interpreted as USD.
- A notification in Notification Center is distinct from a recorded App Intent call. Locked delivery of actual bank alerts has not been established by the Gmail test. The older POC retained only the latest call; the newer per-call history cannot reconstruct earlier events.
- No raw notification body/title/subtitle, card suffix, password, or verification code is retained or logged by capture. Only sanitized purchase fields, account association, categorization profile, and static diagnostic statuses are stored locally.
- The real capture directory is protected until the first unlock after restart and excluded from device backups. Capture is opt-in per account/device. Switching accounts disables capture until re-enabled. Signing out pauses capture; each account sees/imports only its own entries.
- At most 200 unsynced purchases are accepted; a full queue rejects further captures with a status rather than evicting unsynced entries. Up to 500 captured/imported entries support local duplicate checks. Up to 100 receipt statuses are kept, with the last 20 shown per account.
- Same merchant/amount within ten minutes is a possible duplicate, including recently imported entries. This can suppress legitimate identical purchases. There is no bank transaction ID, settled/pending reconciliation, or cross-device capture deduplication. The existing full-account Firestore save architecture still needs separate work for concurrent editing from multiple devices.
- Missed notification events and failed file writes are not automatically replayed. No cloud write is performed by the Shortcuts action itself. Isolated unit/UI tests use synthetic data without Firebase. A separately authorized simulator account check waited for Firebase session restoration, then verified a real account round trip: capture, learned category, icon/color persistence, duplicate suppression, and removal of its own synthetic fixtures. Two earlier attempts were skipped before session restoration; the final check passed. The temporary live-account test was removed afterward so normal test runs cannot write to the account.

## Local verification

Use the `ThriftyChasePOC` scheme for unit tests and notification POC UI tests. The unit fixtures use temporary stores. The core UI tests launch with `--thrifty-demo`, which uses a debug-only account fixture without configuring Firebase or signing in. Demo edits stay local; the demo route is disabled in Release builds.

The deferred budget widget is not part of this change. Publishing, server changes, and changing personal automations are not performed here.

The provided iCloud Shortcut link is currently a POC template targeting Thrifty Chase Test, with Body already mapped and no bank selected. The test setup links to it. It is not presented as an installer for regular Thrifty's real purchase capture action.

Verification completed: 42 unit tests passed on the connected iPhone, including file-protection attributes; three simulator UI tests passed; regular Debug and Release builds passed. Release metadata exposes Capture Bank Purchase and hides Test Chase Notification. The authorized account round trip passed and confirmed cleanup of its synthetic purchases/category. This does not establish locked delivery of real bank alerts.

Summary/list follow-up: the current month’s uncategorized badge is hidden at zero and opens the Uncategorized segment directly. Tags are absent from entry, display, and search. Verified with 15 core unit tests and three UI checks covering category management, validated entry/filtered deletion, and the full uncategorized-to-categorized flow. The latter verifies the saved amount is prefilled and the badge disappears after the last purchase is categorized.


## Simplified bank settings and test tools

Bank purchases now shows only **Capture bank purchases** when disabled. When enabled, it reveals **Add bank shortcut**, a short setup instruction, and **Manage bank apps in Shortcuts**. Add opens the user-provided iCloud URL directly rather than only launching Shortcuts. At the user's request the current test template remains in use for now; a short note explains that its action must be changed to regular Thrifty's Capture Bank Purchase for real spending. The production template URL is centralized in `BankShortcutSetup` for replacement when shared.

Capture status, refresh/sync, and received-call diagnostics moved to **Notification Test tools**. Both the settings entry and its destination check `FirebaseService.canAccessNotificationTestTools`, using the authenticated Firebase email and matching user ID. Only `policepickle727@gmail.com` is allowed. The login-screen test-tools shortcut was removed. This gate applies in normal Debug and Release builds. The separate development-only Thrifty Chase Test app remains an isolated local POC without an account requirement. Normal Thrifty exposes only the production capture shortcut; the POC action remains discoverable in the POC build.

No public API was found in the installed iOS 27.2 SDK to read a personal automation's notification-source selections. The app therefore opens Shortcuts for users to inspect and change those selections and does not invent a configured-app list. Apple documents [opening Shortcuts with its URL scheme](https://support.apple.com/guide/shortcuts/apda283236d7/ios); [AppShortcutsProvider](https://developer.apple.com/documentation/appintents/appshortcutsprovider) provides app-owned shortcuts, while [INVoiceShortcutCenter](https://developer.apple.com/documentation/intents/invoiceshortcutcenter) retrieves Siri shortcuts, not personal automation trigger configuration.

UI verification uses separate bank-settings fixtures and intercepts outbound URLs only in that fixture mode, so it can verify the exact iCloud destination without installing or modifying a user's personal automations.

## Payments and reminders

Profile → **Payments** replaces Billing cycle. Cards each have their own bank, last four digits, optional nickname/amount, and monthly due date. Recurring payments have a name, optional amount, due date, and once/weekly/monthly/yearly frequency; they can be paused or deleted. These schedules do not create purchase records. Duplicate bank/card pairs are rejected.

The **Notify me one day before** toggle is off by default. When enabled with iOS notification permission, reminders are scheduled locally at 10 AM on the preceding calendar day. Tapping a reminder opens Payments. Notification text contains no payment name, amount, or card digits. Turning the toggle off, deleting/pausing a schedule, or signing out removes the relevant pending payment reminders without clearing bank-capture notifications. The app refreshes its next 60 reminders on account load, saves, and activation; iOS delivery still depends on the user's notification settings.

Due dates use date-only YYYY-MM-DD values. Monthly and yearly calculations preserve their original day while clamping short months, including February and leap years. An existing account's legacy billing date migrates once to a generic Credit card schedule without inventing bank details. New accounts start with no schedules. Optional `payments` and `paymentRemindersEnabled` fields live in the existing user document; no new collection or server deployment is required. The existing whole-document save/concurrent-editing limitation still applies.

### Moneyboard compatibility

Payments → More → **Import Moneyboard data** accepts JSON payment metadata matching Moneyboard's current storage shape. [The synthetic example](moneyboard-payments-example.json) includes `statements` entries with `bank`, last-four `card`, `close`, and optional `dueDate`; `fixed` entries are `[name, amountInCents, dueDay]`. Checking statements and transaction rows are ignored. Imports validate the complete input before committing and merge cards by bank/card, taking the newest statement. Missing due dates remain unset (or preserve a manually entered date); closing dates are never treated as payment due dates. Exact repeated fixed entries retain their IDs; an amount/day change represents a separate entry and may require removing the old one.

This is a metadata importer, not live cross-app synchronization or a PDF parser. Moneyboard currently extracts statement closing dates but does not extract card payment due dates, and its current UI does not export this JSON. Its export/sync and due-date extraction must supply those values before the two apps can exchange them automatically. No Moneyboard files or services were changed here.

Verification for this follow-up: 24 model tests passed (8 Payments tests and 16 core tests), plus three simulator UI checks. The UI checks cover the off/on bank setup controls and exact iCloud/manage URLs, test-account diagnostics visibility, and card/recurring creation, amount validation, reminder preference, and deletion. Date tests cover month-end clamping, restored anchor days, leap years, weekly DST changes, and day-before reminder timing. These checks use synthetic local accounts and do not establish notification delivery on a locked physical phone.

Regular Debug and Release builds also passed. Both builds' App Intents metadata exposes Capture Bank Purchase and hides Test Chase Notification. The updated Debug app was installed and opened in the iPhone simulator.

## December 30 setup follow-up

Bank purchases now links to the confirmed template `https://www.icloud.com/shortcuts/f4da9eecc5c94196bc4794fe60ada495`. Read-only inspection of the shared workflow confirmed the name Thrifty Bank Notification, CaptureBankPurchaseIntent from `jasunlichee.Thrifty.Trip`, and no bank apps preselected. It targets Thrifty Trip Test; a regular App Store build needs a regular-app template.

Setup guide is a separate five-step screenshot walkthrough: add, Edit, App, choose banks, enable. It uses the supplied original screenshots and explicitly identifies the off-banner screenshot as an incomplete state. The guide explains that Play lacks notification input and that a received purchase alert is the end-to-end check. It does not claim to read or verify the user's personal automation selections. The normal settings screen remains compact and hides setup when capture is off.

Category-list icon backgrounds and editor picker targets now use fixed 44-by-44-point squares with symbols fitted inside 24-by-24 bounds. Simulator checks for category add/rename/delete and the bank toggle/new URL passed, as did the iPhone build. Further simulator checks were avoided while investigating reported pasteboard dialogs. The available `dtpasteboardd` report was an Xcode helper shutdown timeout; it was not sufficient to identify the user's current dialog. The idle DeviceHub window was closed as a workaround; no Mac clipboard contents or clipboard preferences were changed.

## Full-screen guide and expanded bank grammars

The setup guide presents full screen with a uniform title/image layout and no vertical scrolling or descriptive paragraphs. Five dots overlay each screenshot; swipe horizontally to change steps. Add Shortcut appears in the first page’s navigation bar; other pages have Open Shortcuts. Close dismisses the guide. Original screenshots are cropped in the view to remove their status bars, with yellow overlays highlighting the relevant controls. The final page says “Done! Repeat this for each bank” and has no highlight, as requested. The supplied screenshot still shows the automation off; enabling the actual automation remains a Shortcuts setup requirement.

The shared parser now recognizes additional explicit US purchase/charge grammars and common major-bank labels. This is synthetic-tested compatibility, not a claim of verified support for every bank. See the format coverage notes and README.

The repository README now documents features, setup, synthetic screenshots, bank coverage, local Firebase configuration, and TestFlight preparation. The local Firebase plist is excluded from tracking. The owner also authorized rewriting published history to remove its previously committed client configuration; existing downloaded copies cannot be revoked. A credential-pattern scanner and GitHub Actions check guard future commits without printing matched values.

## Feature gallery

The README's main gallery now covers the app itself: the budget ring, date/category purchase grouping, uncategorized review, monthly history and statement detail, category icons/colors, card and recurring payments, manual entry, and dark mode. Screenshots use the isolated Debug preview user with synthetic merchants, four historical statement months, custom categories, and payment schedules. README fixtures use the normal three-tab arrangement without the developer preview banner. No real account data or raw bank notifications are used.

A reusable gallery UI test captures the screens. An unused `home.content` accessibility identifier was removed because it propagated to child controls on the test device and hid their individual identifiers. This changes automation metadata only, not layout or navigation behavior. The setup guide's navigation title is now empty as requested.


## Consistent synced budgets and clearer entry

The account-level budget is canonical for the current month. Loading or saving an account repairs an outdated current-month budget snapshot; the Moneyboard snapshot listener also repairs it even when the account-level value was already equal. The purchase detail summary explicitly resolves its budget through the account for the current month and uses each historical month's own snapshot for past months. No new Firebase fields or collections are introduced.

Monthly Budget now uses a prominent currency field, six whole-button presets, a daily average preview, and a navigation-bar Save action. Account setup shares the same entry component. Budget-only parsing accepts dollar/grouped values and a `k` suffix while continuing to reject malformed, negative, nonfinite, exponent, or oversized input; purchase amount validation remains unchanged.

Verification: 18 model tests passed on the physical iPhone, including formatting, 1500→1000 budget normalization, stable month IDs, and historical budget preservation. The UI test initially could not start because device automation timed out; it passed after the iPhone was unlocked, confirming home, Summary, and Settings all show the synced 1000 budget after setting 1500. Only synthetic local account data was used. The updated app was reopened normally after testing.


The regular app's marketing version is now 1.2, with local build number 2, to distinguish the new beta from existing 1.1 builds. The Cloud workflow may replace the build number with its own sequence. The owner reported Cloud build 11 passed before this budget-fix/version commit was pushed; that build cannot include these subsequent changes.

## Citi alerts and capture diagnostics

A supplied Citi Transaction Exceeds body used `transaction was made at … on card ending in …`, which the shared purchase rules did not match. A targeted rule now handles that complete structure, discards the card suffix and navigation footer, and leaves negative/security/ambiguous input rejected. Only synthetic equivalents are kept as fixtures. The test tools also include synthetic Citi and Wells Fargo sample buttons.

Configured-but-disabled calls now produce account-scoped static diagnostic receipts. Calls with no configured owner are not assigned to an arbitrary account; storage failures before recording are still unobservable in this history. Metadata checks cover the production intent's background mode and no-foreground/no-authentication policy, but do not claim delivery of an individual iOS notification while locked.

Verification: 51 model/parser/store tests passed on the connected iPhone, including new Citi parsing/privacy cases and disabled receipts. A read-only check of the owner's sanitized device history found capture enabled, no pending entries, successful captures, and multiple unsupported-format rejections; merchant/amount/account identifiers were not printed and the temporary data copy was removed. The missed Chase alert still needs its exact redacted text or matching receipt before assigning a cause.

The owner's Xcode Cloud screenshot also confirmed Distribution Preparation was None. This explains why a successful archive was not prepared for TestFlight. The owner was guided to select App Store Connect distribution, save the workflow, and run a fresh build; this is separate from publishing an App Store release.
