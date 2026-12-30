# Bank capture beta feedback

The beta uses shared purchase-text rules for major US banks. Chase and Wells Fargo have targeted rules based on observed alerts; other banks need real-alert validation. Please test with normal purchases you were already going to make.

## Before testing

Enable purchase alerts in your bank app and Capture bank purchases in Thrifty. Follow the illustrated setup guide, keeping Notification Body connected to Capture Bank Purchase from the Thrifty app you installed. Repeat setup for each bank and ensure its automation is enabled. Unlock once after an iPhone restart. Open Thrifty after an alert so it can sync the capture.

## What to report

Copy this template into your TestFlight feedback:

- Bank and card type (credit/debit; no card digits):
- iPhone model, iOS version, Thrifty build, and bank app version:
- Was the phone locked or unlocked when the alert arrived?
- Did the bank notification appear?
- Did Shortcuts show that the automation ran, if observable? Otherwise say unknown.
- Did a purchase appear after opening Thrifty?
- Were merchant, amount, and category correct?
- Was it added more than once?
- If capture failed, a redacted example of the notification's title/body, if comfortable sharing it:

Replace account/card numbers, names, exact times, confirmation codes, and private merchant details before sending an example. Use a synthetic merchant and amount if preferred, while preserving the message's structure. Do not send passwords, verification codes, bank statements, or unredacted account screenshots. The app does not retain raw notification text, so it cannot automatically recover an earlier rejected alert.

A notification arriving, an automation executing, a parser recognizing it, and a purchase syncing are separate steps. Missing alerts or automation runs do not prove a parsing failure. Refunds, declines, payments, transfers, security prompts, and unsupported messages intentionally create no spending entry.

For layout feedback, attach a screenshot from TestFlight after hiding any personal purchase information.
