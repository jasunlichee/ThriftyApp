# Shared Moneyboard and Thrifty data

Moneyboard's **Connect Thrifty** button accepts the existing Thrifty email/password account. Credentials and refresh tokens remain in memory; restarting Moneyboard requires sign-in again. Only parsed statement rows, category metadata and opted-in merchant defaults are uploaded. Original PDFs and full original checking descriptions remain local.

The Firebase web configuration uses the existing project's public API key and project ID. Authorization must come from Firebase Authentication and owner-scoped Firestore rules, never from that API key. The existing deployed rules have not been downloaded or replaced here. An administrator must verify/add this match inside the existing `users/{userID}` rules before relying on live statement sync:

```text
match /statements/{statementID} {
  allow read, delete: if request.auth != null && request.auth.uid == userID;
  allow create, update: if request.auth != null && request.auth.uid == userID
    && request.resource.data.keys().hasOnly(['payload'])
    && request.resource.data.payload is string
    && request.resource.data.payload.size() <= 900000;
}
```

Existing user-document rules must also restrict reads/writes to that owner. Firestore grants from overlapping rules are additive; adding this rule cannot correct an existing broad grant. Do not replace unrelated deployed rules with this snippet. Verify with two accounts before deploying beyond the test account.

Each statement lives at `users/{uid}/statements/{sha256(bank|last4|close)}` as a `payload` JSON string, capped at 900 KB. Rows contain date-only `date`, merchant `name`, signed integer-cent `amount`, `cat`, and optional `isMonthly`. The monthly flag is metadata; it does not change the original statement amount. Uploaded rows omit original descriptions. Retrying the same statement replaces its document. Removing a previously synced statement on the Mac removes its corresponding document on the next successful sync. Unrelated remote statements are retained. The bridge syncs once per minute while signed in and open, with a manual Sync now action. Failures retain local data and show a status; there is no background sync after closing Moneyboard.

Shared user fields are `customCategories`, `removedCategories`, `categoryAppearances` (SF Symbol identifier and Thrifty theme), and `moneyboardRulesJSON` (JSON-encoded merchant pairs). Moneyboard writes only its category/default fields using explicit field masks; it never writes Thrifty's tracked purchases. Thrifty saves merge fields to preserve unrelated integrations. Category icons use the same 30 system symbols on desktop and iPhone. Category deletions are tombstoned so another app cannot silently restore a removed category. As with most field-level sync, simultaneous edits to the same category field can still use the last writer.

Thrifty listens to statement documents and projects rows by transaction calendar month, including signed refunds. For a past month with imported statement rows, History selects one source per transaction calendar day. Any valid Moneyboard row makes that date statement-covered across all cards: all statement entries for that date are used and all tracked entries on the same date are omitted from the projection. Days without statement rows retain Thrifty’s saved purchases. Planned bills and confirmed recurring charges are excluded from both the monthly total and visible rows. Older payloads and tracked fallback months match against monthly schedules. Explicit statement flags take precedence. Source coverage is decided before bill exclusions. A day containing only statement bills remains covered after those bills are hidden, so tracked spending on that date cannot reappear. Uncovered days in the same month still retain tracked entries. Current-month spending remains tracked. Months with no statement rows use tracked history. The original tracked records are preserved, so removing all statements for a month restores its tracked view. Statement History is read-only; edit statement categories on Moneyboard. This is day-level precedence, not per-card reconciliation or evidence of complete statement coverage: one imported card’s row makes that entire date authoritative, including tracked entries from cards without an imported statement. Empty statement months have no row projection and therefore retain tracked fallback.

The categorizer snapshot uses Moneyboard's 18 ordered rules and 571 trained merchant prefixes. Ambiguous marketplaces remain uncategorized unless the user has remembered a category. Thrifty's existing consistent merchant history takes priority. Legacy Grocery/Leisure/Monthly names remain compatible with Groceries/Entertainment/Services. A notification does not contain line-item details, so this classifies merchants, not individual purchased items.

Before trip testing: enable Capture bank purchases in regular Thrifty and change the shared template's POC action to **Capture Bank Purchase** from regular Thrifty. Captures queue locally while Thrifty is closed; opening it imports and syncs spending. Notification automation delivery while locked and Citi notification formats remain unverified. Signing out pauses capture. After a restart, unlock once before unattended capture can save.

## Device test distribution

The available Xcode team is a personal development team and cannot provision the original Sign in with Apple / remote-push capabilities. A temporary project under `/tmp/ThriftyTripBuild` builds regular app behavior as `jasunlichee.Thrifty.Trip` (**Thrifty Trip Test**) with those entitlements omitted. The real project's release capabilities remain intact. Use email/password for this build; local notifications and App Intents do not require remote-push entitlements. Personal-team provisioning normally expires after seven days, so this is not durable trip distribution; use an active paid developer team/TestFlight for a longer trip. Installing this separate bundle preserves the App Store app and requires choosing the Trip Test app's capture action in Shortcuts.

## History responsiveness

History caches its projected statement months and bill exclusions for the signed-in session, surviving tab-root resets. Returning to the tab reuses the projection when its inputs are unchanged. Statements, budget snapshots, category appearances, monthly schedules, tracked historical purchases, bill IDs and calendar-month changes invalidate it. Signing out or switching accounts clears the cache. Pulling down on Purchase History explicitly fetches the latest statement documents from the server and recomputes the projection; refresh failures retain saved history and show an inline status. Projection runs off the main actor; row/source checks use cached months. Statement purchase IDs are deterministic across projections. Firestore payload decoding/validation runs in a cancellable background task, obsolete results are ignored, and identical snapshots do not republish statements. Date-only parsing avoids allocating a DateFormatter for each row.

Verification: 54 model tests ran with no failures and one device-only skip. A synthetic 1,500-row UI test passed opening History, navigating into a month, going back and switching to Home. An earlier version of that UI test reached the month successfully but failed to locate the collapsed search field; search behavior was not established by these checks. Shared purchase cards now use 14-point names, two lines, smaller icons and reduced padding.

## Shared category presentation and month sorting

`docs/category-appearances.json` defines 22 backward-compatible theme IDs, matching hex colors, 50 system-symbol names and default appearances for standard classifier categories. Moneyboard includes the same contract in `ui/category-styles.js`. Both apps resolve old tag/orange placeholders to the new defaults; an optional `isCustom` flag preserves deliberate choices. New desktop style edits survive restart in a pending-style field until a successful sync. Moneyboard's category dialog edits icons and colors, category badges/breakdowns display them, and Thrifty cards and ring use account appearances. Unknown future theme IDs decode to a fallback rather than blocking account loading.

Month cards no longer show source labels. Red and green use explicit shared RGB colors, fixing the old `pred` versus `pRed` asset lookup mismatch. Synced and tracked month views expose price, date and category sorting; statement views also filter by category. Historical budgets are preserved; spending follows the daily source merge and monthly-bill exclusions described above.

Model checks cover budget-card colors, style placeholder upgrades, custom-style preservation, new theme round trips, future-theme fallback and price/date/category ordering. Browser checks cover the 22-color/50-icon catalog, style-only edits and persistence, plus the existing account sync checks with synthetic data.

Final checks for this follow-up: 56 model tests ran with no failures and one device-specific skip; two simulator UI checks passed (category add/rename/delete and 1,500-purchase History navigation with price/category sorting). Moneyboard browser checks passed shared style editing/persistence and the existing email/Apple/Google/account-scope sync scenarios.

## Grouped lists, navigation and ring interaction

Date-sorted purchases have localized day headings; category sorts use category headings. Price sorts remain a continuous list. Filtered deletion resolves IDs within the displayed group. Both tracked and statement month views use the same grouping policy. Settings and Summary use a darker neutral surface in dark mode, while category-colored purchase cards retain the shared palette. Profile Settings uses the native collapsing navigation title and only the top-right Sign Out action. Each tab resets to its root when selected again without resetting account data or preferences.

The spending ring hit-tests one coordinate space against the annulus and converts the finger angle to a category segment. Touch shows category/amount in the center; holding and dragging updates it when crossing segments. Lifting the finger or cancelling the gesture clears the selection. VoiceOver can adjust the category. Positive category totals define visible segments.

Moneyboard purchase rows now share the category-colored background, left icon, middle merchant text, and right-aligned date/amount layout in Overview and Transactions. Browser checks verify column positioning, persisted color/icon rendering, and unchanged sync behavior. Native verification: 58 model tests, one device-only skip, and four passing UI checks for grouped filtered deletion, 1,500-entry History navigation, tab-root reset, and ring tap/drag selection.

Home now uses a fixed layout with a ring sized to available space and Summary anchored lower above the tab bar, without a ScrollView.

## Exact category colors

CategoryAppearance now accepts optional validated `colorHex` as opaque sRGB #RRGGBB, with the existing theme retained as a fallback. The iPhone editor uses the native ColorPicker (Spectrum/Sliders), 22 exact preset swatches, and up to 10 most recently saved colors per signed-in account/device in UserDefaults. Recent colors are saved on a successful category save, not on every spectrum drag. Cards, icons and the ring use the exact color; text switches between black and white for contrast. Existing category metadata without colorHex still decodes.

Moneyboard's style resolver, cards, breakdown and sync preserve the exact color. Its existing preset editor displays Custom for a phone-chosen exact color and preserves it during icon-only edits. Restart the desktop app before syncing new colors so an older running bridge cannot discard the new optional field. No desktop Spectrum editor was added. Sixteen physical-iPhone model tests passed, including exact-color round-trip, invalid-value fallback, legacy decoding and contrast. Browser style and account-sync checks passed; both apps rebuilt.


## Monthly schedules and historical bill exclusions

With **Also share statement history, categories and monthlies** enabled in Moneyboard, the bridge writes `moneyboardMonthliesJSON` on the owner’s user document. Version 1 contains validated planned and detected entries: stable ID, origin, name, integer-cent amount, monthly day, category, local service-logo ID, and a merchant matching label. No credentials, bank/card identifiers, PDFs or original checking descriptions are included in this schedule field. Existing statement-sharing consent is required; the bridge does not share schedules when it is off.

Planned bills retain a UUID in the fifth position of their existing local tuple; existing name, amount, day and alias positions remain unchanged. A detected series uses its account/merchant/day series identity and first-seen date to derive an opaque ID. A planned bill consumes one matching detection, preserving separate subscriptions instead of duplicating the same bill. Cancelled detections do not create active phone schedules; confirmed historical charges remain marked as monthly.

Thrifty reconciles the snapshot into recurring payments without creating purchases. UUIDs are retained across syncs. Phone-edited names, amounts and due dates are preserved through field overrides; pauses remain local schedule preferences. Removing a synced schedule records its source key in `moneyboardDismissedPayments` so it cannot reappear on the next sync. Unrelated manually entered schedules are preserved. Thrifty does not overwrite the desktop-owned JSON when saving its user profile. Invalid snapshots leave existing schedules intact and show an error in Payments.

Monthly recurring payments use the same 1–31 wheel as cards, including short-month clamping and restoration. Other frequencies retain full-date pickers. Known services use bundled artwork shared with Moneyboard; unknown services use the account’s category icon/color. See [service logo sources](service-logos.md).

History uses the statement `isMonthly` flags when present. Without flags, matching is one bill per month and prefers matching service/merchant, amount and day. It does not hide all purchases merely because they share a category. Full matched refunds are excluded along with the related bill, while unrelated credits remain in spending. These are view projections: source statement payloads and tracked purchases are not deleted. Sync the rebuilt Moneyboard app to attach flags to existing statements.

Synthetic checks cover repeat sync, source updates, local overrides, pauses/deletions, manual/legacy adoption, invalid snapshots, bundled artwork, and a $3,500 month with $3,000 in monthly bills yielding $500 in History. Browser checks use mocked authentication and Firestore; they do not establish a successful live account sync.


Daily merge checks cover multiple statement rows and cards on the same day, retained tracked UUIDs on uncovered days, bill-only covered dates, fallback monthly bills, signed credits, ignored invalid/current-month statement rows, and unchanged raw data. The current month continues to use the tracked ledger. This change requires no Firebase schema changes or desktop update beyond the existing statement sync.
