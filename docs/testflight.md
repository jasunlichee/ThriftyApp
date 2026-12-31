# Thrifty TestFlight release

## Current preparation

- Release scheme: `Thrifty` (not `ThriftyChasePOC`).
- Bundle identifier: `jasunlichee.Thrifty`; keep this identifier to update the existing app.
- Current marketing version: `1.2` (local app build number `2`; Xcode Cloud may assign its workflow build number). Confirm the version and latest uploaded build in App Store Connect before uploading; use a new build number.
- Paid-team signing and local App Store Connect upload were verified on December 30, 2026. Build `14.1` uploaded successfully but Apple rejected processing with **ITMS-90626** because a hidden test App Intent description contained “iPhone.” This was a metadata rejection, not a compiler failure.
- The description is corrected for build `14.2`. Upload success and Apple processing approval are separate steps; check TestFlight before inviting testers.
- Build `15.1` uploaded and processed successfully on December 30, 2026 with the dark-mode login/loading logo and regular-Thrifty bank Shortcut template. TestFlight showed **Ready to Submit**, with no testing group assigned yet; add it to the existing external group and complete Beta App Review if requested. Cloud build `15` was already marked **Testing**. An archive check alone does not establish external-testing availability.

## Signing and upload

1. In Xcode → Settings → Accounts, sign in with the Apple ID that has access to Thrifty's paid Apple Developer team. Accept any pending agreements in the developer account or App Store Connect if Apple requests them.
2. Open `Thrifty.xcodeproj`, select the Thrifty app target → Signing & Capabilities, and select that paid team. Keep the existing bundle identifier and capabilities. Do not remove capabilities to work around Personal Team signing.
3. Confirm the current version and latest build in App Store Connect → Thrifty → TestFlight, then set a new build number in Xcode.
4. Select scheme Thrifty and Any iOS Device (arm64), then Product → Archive.
5. Check the compiled intent metadata with `python3 scripts/check-intent-metadata.py /path/to/Thrifty.xcarchive`. The check includes hidden intents and catches the device-name wording that caused ITMS-90626; it does not replace Apple's validation. In Organizer, validate and Distribute App → App Store Connect → Upload. This uploads a beta build; it does not release an App Store update.
6. After processing completes, check any export-compliance questions and test the uploaded build through TestFlight.

## Bank Shortcut before inviting testers

The shared [Thrifty Bank Notification template](https://www.icloud.com/shortcuts/0f3fb13425e04883a80b7d6a52a7ed94) targets regular `jasunlichee.Thrifty`. Its downloaded workflow metadata was checked for **Capture Bank Purchase** from Thrifty, with no Trip app reference.

Install regular Thrifty through TestFlight, enable Bank purchases, add the shared shortcut, choose the bank app, and enable its automation. Keep Notification **Body** as the capture input. Verify delivery with a future bank notification; enabling an automation does not replay earlier alerts.

Bank capture requires iOS 27. Supported Chase and Wells Fargo purchase formats are implemented; Citi is not verified. Captured purchases sync when Thrifty opens. Locked-phone notification delivery still needs real-device beta coverage.

## Invite beta testers

In App Store Connect → Thrifty → TestFlight, create an external testing group, add the processed build, complete the beta description/contact/review information, and submit it for Beta App Review when required. Provide a working review account for the sign-in flow; do not put its password in this repository. After approval, invite testers by email or enable a public invitation link. Testers install Apple's TestFlight app and accept the invitation. Builds expire after 90 days.

Internal testing is for eligible App Store Connect team users, not general customers. External beta review is separate from releasing the app publicly.

## Suggested What to Test

Try automatic purchase capture from Chase or Wells Fargo notifications (iOS 27), editable categories with custom icons and colors, dark mode, monthly history with sorting and search, and payment reminders. Check that captured amounts and merchants are correct and that repeated alerts do not duplicate purchases. Purchases can be assigned a category from Summary. Please report incorrect categorization, missing or duplicate purchases, sign-in problems, and layout issues, including your iPhone model and iOS version.

Bank capture requires enabling it in Thrifty and configuring the bank notification automation in Shortcuts. Supported captures are added to your signed-in account when you next open Thrifty. If you connect Moneyboard, also compare statement-backed history and category appearances between apps.


## Multi-bank beta coverage

Use [the bank capture feedback template](beta-feedback.md) to collect bank/app/iOS versions, delivery versus capture outcomes, locked/unlocked behavior, duplicates, and redacted message structures. Shared grammar coverage is not a verified-bank list. Do not ask testers to submit account numbers or full raw notification screenshots.


## Xcode Cloud alternative

The existing Default cloud workflow can build main after its Firebase configuration is supplied through a secret workflow variable. Follow [Xcode Cloud setup](xcode-cloud.md). A source push alone does not configure TestFlight distribution or invite beta testers.
