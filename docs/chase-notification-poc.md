# Chase notification proof of concept

This is a local test inbox, not a bank connection or a purchase importer. Nothing in this feature adds to real purchases, budgets, categories, Firebase, or Moneyboard. Existing uncommitted spending/category changes are preserved.

## Build and launch safely

1. Open `Thrifty.xcodeproj` in Xcode and select the shared **ThriftyChasePOC** scheme.
2. Select an iPhone simulator or a development iPhone and Run.
3. The app appears as **Thrifty Chase Test**, bundle ID `jasunlichee.Thrifty.ChasePOC`, separately from regular Thrifty. No login is needed.

The scheme uses the `ChasePOC` build configuration and `THRIFTY_LOCAL_CHASE_POC` compilation condition. Its app root never constructs the account view, and its app delegate never configures Firebase or requests notification permission. This also applies to cold starts from Shortcuts. Keep using this scheme for the real-device proof of concept. Do not substitute a normal account build just to test capture.

The local screen is also accessible from regular Thrifty’s Profile and login screen. Those are UI entry points only: the regular app still has its existing Firebase behavior. Use the isolated build above when the entire launch must remain local.

## Test without a bank purchase

In **Chase test**, leave **Enable local test capture** off and tap **Run all synthetic cases**.

Expected result: **8 synthetic cases: 1 queued, 1 possible duplicate, 6 not saved.**

The cases cover a purchase, a repeat, a declined purchase, a refund, a suspicious-activity question, a verification code, multiple amounts, and unsupported wording. Only **SYNTHETIC CAFE / USD 12.34** appears in the synthetic section. Running all again clears/replaces that synthetic section; it does not clear Shortcut test entries.

Use the Sample picker and **Run selected sample** to inspect cases individually. Repeating the purchase within ten minutes should show a possible-duplicate result. Synthetic tests work while capture is off; the actual Shortcuts action requires capture to be enabled.

## Test the bundled Shortcuts action manually

On a development iPhone with the isolated build installed:

1. Open Thrifty Chase Test once. Enable **local test capture**.
2. In Shortcuts, create a new shortcut. Add a **Text** action containing this synthetic fixture:

   ```text
   Chase: You made a $12.34 purchase at SYNTHETIC CAFE with your card ending in 1234.
   ```

3. Add **Test Chase Notification** from **Thrifty Chase Test**. Set **Notification text** to the Text action’s output.
4. Run it once while the phone is unlocked, approving any Shortcuts permissions if requested. The returned text should say it was queued in the local test inbox only.
5. Return to **Chase test** and tap **Refresh local inbox**. One entry should appear under **Shortcut test inbox**. Run the shortcut again: no second entry should appear, and its result should report a possible duplicate.

The `1234` card suffix is synthetic and is discarded. The parser does not retain a card/account identifier. Do not replace this fixture with a real notification saved as a literal: Shortcuts may sync shortcut definitions independently of Thrifty.

## Repeatable notification-trigger test with Gmail

Create a separate temporary Notification automation with **Gmail** as its source. Add **Test Chase Notification** from **Thrifty Chase Test** and map **Notification text** to the incoming notification's **Body**. Enable local test capture, choose immediate execution if available, and leave out display actions for a locked-phone test.

From another account, send an email to an inbox that produces Gmail push alerts on the test iPhone. Use a subject such as `Thrifty synthetic test` and a plain-text body containing only a synthetic fixture from above, or a synthetic Chase/Wells Fargo observed-format fixture from the app. Do not forward real bank/account details to test the automation.

Gmail controls the notification preview: its Body may contain extra text, be truncated, or be unavailable while locked. Email delivery alone does not establish what was forwarded. After the notification arrives, open Thrifty Chase Test and inspect **Received shortcut calls**. A new time/outcome confirms that the action received a call even if parsing failed. A new purchase row (or duplicate outcome for a repeat) also confirms that the forwarded text matched a supported format. This tests Gmail-triggered delivery; Chase and Wells Fargo still require their own real-alert checks. Disable the temporary Gmail automation when finished.

## Connect a Chase notification on a real iPhone

The user-provided [notification test template](https://www.icloud.com/shortcuts/25927e87aa9045f3b009a4acb9e4e2e8) is linked from the test setup screen. Its action targets `jasunlichee.Thrifty.ChasePOC.ProcessChaseNotificationIntent` in **Thrifty Chase Test**. Inspection confirmed that the trigger's selected apps list is empty, Body is already mapped from the trigger output, and there are no import questions. After installing, users must edit the trigger to select their bank source and enable execution. Installing the template on another iPhone still requires the separately installed test app.

This link is a test template, not the regular-app **Capture Bank Purchase** flow. A production template must target the regular app/action instead. See `app-improvements.md` for that feature.

Apple documents the Notification automation trigger in iOS 27. The installed development environment is Xcode 27.2 with the iOS 27.2 SDK. The App Intent itself uses APIs available since iOS 16; older systems may run it manually but lack this notification trigger.

1. Edit your shortcut and add **Automation → Notification**; select **Chase** as the source app. Menu labels may differ by iOS version. If available, add a purchase-message filter.
2. Replace the synthetic Text input with the notification trigger’s **Message/Body** text variable in **Notification text**. Include the purchase message, not just the app name or generic title.
3. If the trigger offers no notification content variable, returns blank/redacted text, or supplies an unsupported format, stop and record that as a capability limitation. Do not mark capture as working just because the trigger fires.
4. Choose **Run Immediately** if offered and approve Shortcuts permissions once while unlocked. Remove **Show Content**, **Show Result**, **Quick Look**, and any other UI or confirmation steps from the unattended flow. The action uses `alwaysAllowed` and background execution; iOS still controls notification delivery and may withhold readable content while locked.
5. After installing an update, open the Chase test screen once while unlocked to migrate existing test files. Lock the phone, wait for a normal Chase alert, then unlock and refresh the local inbox. Check **Received shortcut calls** for its time and generic outcome even if no entry was saved. No purchase is necessary just to exercise the synthetic flow. Compare any result with Chase. Unknown, truncated, localized, foreign-currency, or unexplained multi-amount messages should not be treated as ledger entries.

Thrifty cannot create/enable the personal automation for you. The shared template reduces setup to selecting and enabling the source trigger; the manual instructions above remain available. The action is bundled and indexed by iOS. We cannot generate an authentic Chase push notification from this simulator or establish what Chase exposes on your device without a real-device test.

Apple references: [Notification trigger options](https://support.apple.com/guide/shortcuts/apd932ff833f/ios), [adding automations](https://support.apple.com/guide/shortcuts/apdfbdbd7123/ios), [WWDC26 Shortcuts announcement](https://developer.apple.com/videos/play/wwdc2026/310/).

## Locked-phone behavior and retry limits

The original prototype required device unlock. The updated action uses `IntentAuthenticationPolicy.alwaysAllowed`, `openAppWhenRun = false`, and (on iOS 26+) `supportedModes = .background`. The updated store migrates all three existing local inbox paths to encrypted protection available after first unlock. Existing entries and the capture toggle are preserved. Open the updated test screen once while unlocked before testing a locked run.

This removes the app’s own unlock requirement; it does **not** establish that Chase/iOS delivers each notification or readable body to Shortcuts while locked. A user-configured immediate automation and a UI-free action sequence are still necessary. Keep the current Body variable mapping; do not add Show Content for an unattended run.

An accepted purchase is saved immediately to the local pending test inbox, then shown when the user unlocks and opens the app. There is no deferred raw-notification queue, automatic retry after a failed file write, or recovery of events never delivered to this action. Before the first unlock after restarting the iPhone, protected storage remains unavailable. iOS may postpone or reject a Shortcut independently; Thrifty cannot promise an eventual replay.

For an optional synthetic locked execution check, create a separate manual shortcut with **Wait 15 seconds → Test Chase Notification** (fixed synthetic fixture above), without display actions. Start it while unlocked, lock the phone during the wait, then unlock after the wait and inspect **Last shortcut run** and the test inbox. A recorded time before unlocking is evidence of this action saving while locked on that device. It still does not validate the Chase notification trigger itself. Repeat using the real Chase automation when an ordinary bank alert arrives; no extra purchase is required.

Apple references: [alwaysAllowed](https://developer.apple.com/documentation/appintents/intentauthenticationpolicy/alwaysallowed), [encrypted files accessible after first unlock](https://developer.apple.com/documentation/foundation/fileprotectiontype/completeuntilfirstuserauthentication).

## Supported parsing and duplicate limits

- Dollar amounts are interpreted as USD for this US-Chase POC; the `$` symbol alone does not prove currency. The parser rejects recognized foreign-currency markers. Narrow supported purchase wording: `You made a $12.34 purchase at MERCHANT`, `$12.34 purchase at MERCHANT`, or `A purchase of $12.34 at MERCHANT was made`. Optional Chase prefix and supported card suffix are handled. Synthetic formats are not a claim of complete Chase coverage. The POC also supports the two user-observed Chase card-product/ET-time and Wells Fargo purchase/threshold shapes documented in `bank-notification-formats.md`. All source/test examples use synthetic values.
- Amounts are integer cents. Malformed grouping, negative/zero/oversized values, unexplained extra currency markers, suspicious input, and unknown formats are rejected. The observed Wells Fargo format explicitly separates its alert threshold from the purchase amount; arbitrary multi-amount messages are still rejected. Input is capped at 4096 UTF-8 bytes.
- Security/verification messages, declines/reversals, refunds/credits, payments/transfers, and balance alerts are rejected before purchase matching. Refunds do not become positive spending or subtract from any totals.
- Candidate merchant/amount/currency matches within ten minutes and in the same source partition are treated as possible duplicates. The result suppresses a second test entry; two legitimate identical purchases may also match. This heuristic is not a bank transaction ID and cannot reconcile posted/pending transactions, statement imports, or delayed notifications.
- Optional notification title/subtitle fields are used transiently for security/decline/refund classification before any positive body match. Existing Body-only action bindings continue to work, but cannot provide context that wasn't forwarded. An absent body produces a generic review status instead of an input-request prompt.
- **Received shortcut calls** lists up to 20 received, enabled invocations even when parsing fails or the alert is ignored. It stores only times and outcome codes, and remains separate from parsed purchase entries. A bank notification appearing in Notification Center does not prove it was delivered to Shortcuts. Old notifications are not replayed after a parser update; no raw archive exists.
- Receipt time is stored, not an inferred transaction date. Category is shown as Uncategorized; there is no automatic categorization or promotion into the real ledger.

## Local storage and privacy

- Capture is off by default and requires explicit device-wide opt-in. It is not associated with a Firebase user.
- Raw notification text is transient: no raw-body field, raw diagnostics, rejected-message archive, or network request is produced by this feature. Intent results are generic statuses, without merchants, amounts, codes, or raw text.
- Only parsed merchant, integer amount, currency, receipt time, local UUID, source label, and merchant/amount duplicate key are stored for entries. The latest 20 enabled Shortcut calls also store their times and static outcome codes (queued, duplicate, ignored reason, or unsupported reason). No raw text, merchant, amount, card details, or passcode appears in those diagnostic statuses. Synthetic and Shortcut test rows are separately labeled; running samples does not overwrite the Shortcut diagnostic.
- The inbox lives under the app’s Application Support `ChaseNotificationPOC` directory. Its directory, lock file, and JSON use `completeUntilFirstUserAuthentication`, and it is excluded from device backups. Files remain encrypted but become accessible to the app while locked after the first unlock following each restart. This deliberately permits background access to these local test entries; it does not change protection for the real spending data. At most 200 rows are retained. Storage failure or corruption fails closed rather than enabling capture or overwriting the inbox silently.
- An advisory file lock plus atomic writes handles simultaneous action invocations. No App Group, server, bank credentials, or Firebase schema changes are needed.
- **Clear all local tests and disable capture** resets only this test inbox and its duplicate history. It never deletes real purchases. Shortcuts/iOS control their own input handling, system prompts, and sync behavior; Thrifty cannot erase those system records.

## Automated verification

Use the isolated scheme with only the relevant test targets:

```sh
xcodebuild -project Thrifty.xcodeproj -scheme ThriftyChasePOC \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2' \
  -only-testing:ThriftyTests \
  -only-testing:ThriftyUITests/ChaseNotificationUITests test
```

Unit coverage includes parser guardrails, opt-in, background Intent policy, encrypted file-protection attributes, migration of the old protected inbox, sanitized last-run diagnostics, absence of raw stored text, cross-instance/concurrent duplicate suppression, corrupt-store handling, retention, and Firebase remaining uninitialized in the test host. Simulator tests assert policy and storage configuration, not real hardware lock-screen behavior. UI coverage exercises the synthetic suite through the isolated screen. Unit stores use temporary directories; UI tests use a separate test inbox, not the user’s pending test rows.
