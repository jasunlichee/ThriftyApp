# Bank notification format research

Reviewed 2026-12-29. Scope: US consumer Chase, Wells Fargo, and Citi mobile purchase alerts, as input to the local Thrifty proof of concept. These notes are not a published bank message specification. Public sources and a notification screenshot voluntarily provided by the user were reviewed. No direct bank-account or inbox access was used. The screenshot is retained only in the conversation; checked-in fixtures use synthetic merchants, amounts, dates, and card suffixes.

## Findings and confidence

| Bank | Confirmed from official material | Evidence for exact message wording | Current iOS push template verified? |
| --- | --- | --- | --- |
| Chase | Account alerts can cover charges, refunds, other transactions, payments, and balances over push/SMS/email; delivery can be immediate or delayed depending on alert type. | The user-provided push shows a card-product prefix, `You made a $<amount> transaction with <merchant>`, and a month/day/year + ET time suffix. This differs from the earlier third-party illustration. | One current user-observed shape is supported with synthetic regression tests. This does not verify delivery of every alert to Shortcuts while locked. |
| Wells Fargo | Purchase thresholds, online/foreign purchases, declines, payments/balances, and push delivery are documented. Some alerts are authorization-time; others may arrive later. | The user-provided push shows `You made a purchase of $<amount> at <merchant> with card <masked last4>. This is over the $<threshold> limit you set.` This differs from the earlier SMS illustration. | One current user-observed shape is supported. The threshold is parsed separately; it is not a second transaction amount. |
| Citi | Official US material documents account alerts and mobile push functionality; exact available alerts vary by card. | A consumer article dated 2024-10-24 includes a push-notification screenshot with a transaction-threshold title and a body shaped like `A $<amount> transaction was made at <merchant> on card ending in <last4>. View details now.` The displayed card detail is redacted. | Historical push example only. Current iOS version, current card variations, and payload fields exposed to Shortcuts still need a device check. |

Observed shapes, with all private values replaced:

- Chase: `Chase <card product>: You made a $<amount> transaction with <merchant> on <Mon> <day>, <year> at <time> <AM/PM> ET.`
- Wells Fargo: `You made a purchase of $<amount> at <merchant> with card …<last4>. This is over the $<threshold> limit you set.` Three-dot card masks are supported too.

These formats are now tested in the POC. The masked card suffix is dropped, legitimate merchant asterisks/domain names are retained, and neither the Chase product prefix nor its date is stored in the merchant field. The received time remains distinct from the bank's displayed transaction time. No real screenshot text/card values were added to source files.

An alert screenshot is useful evidence of wording, but it is not proof that Shortcuts exposes the same body while locked. A transaction alert is also not proof of final settlement.

## Sources

1. [Chase: Account Alerts](https://www.chase.com/personal/mobile-online-banking/login-alerts) — primary evidence for channels, event types, and delivery caveats; does not publish a stable purchase-text schema.
2. [Chase: Helpful alerts to set up on your credit card](https://www.chase.com/personal/credit-cards/education/basics/alerts-to-set-up-on-your-credit-card) — general purchase-alert amount/location information; not a template contract.
3. [Wells Fargo: Credit Card Alerts](https://www.wellsfargo.com/credit-cards/alerts/) — primary evidence for purchase thresholds and decline/payment categories.
4. [Wells Fargo: Alerts Questions](https://www.wellsfargo.com/help/online-banking/alerts-faqs/) — primary evidence for authorization-time versus delayed alerts. Also notes that push delivery can depend on recent use/sign-in to the Wells Fargo app.
5. [Wells Fargo: Push Notifications Questions](https://www.wellsfargo.com/help/mobile-features/push-notification-faqs/) — push setup and authentication-passcode notifications, which must not be interpreted as purchases.
6. [Citi: Account Alerts](https://www.cardbenefits.citi.com/en/Products/Account-Alerts) — primary alert-service description, not exact push wording.
7. [Citi: Fraud and Scam Protection](https://citicards.citi.com/cbol/fraudprevention/default.htm) — primary confirmation of mobile push capability and non-purchase/security notification contexts.
8. [Get Notifications For All Card Transactions, 2024-10-24](https://chromamine.com/2024/10/get-notifications-for-all-card-transactions/) — consumer-authored historical Citi push screenshot. Use as dated observation, not current official specification.
9. [Monivera: Chase](https://monivera.app/banks/chase/) — explicitly illustrative Chase alert; useful to design a fixture, not to claim live compatibility.
10. [ImageToTable: Bank SMS examples](https://imagetotable.ai/blog/sms-bank-alert-transaction-screenshot) — vendor-authored SMS illustration including Wells Fargo. Not a verified push specimen.

Excluded from template evidence: fictional/generated email datasets, unverified phishing/security examples, other-country Citi formats, incidental personal financial documents indexed on the web, and generic mockups presented without captured-alert provenance. Purchase-alert settings screenshots alone establish neither body wording nor amount/merchant availability.

## Research seeds, not enabled parser profiles

`bank-notification-format-seeds.json` contains three deliberately synthetic candidate inputs with their source, channel, and evidence classification. They are documentation fixtures only: not packaged into the app, not production message captures, and not automatically accepted by the current parser.

Examples normalized to placeholders:

- Chase illustration: `You made a $<amount> transaction with <merchant> on your card ending in <last4>.`
- Wells Fargo SMS illustration: `A purchase of $<amount> was made with your debit card at <merchant>`
- Historical Citi push: title `Citi Alert: Transaction Exceeds`; body `A $<amount> transaction was made at <merchant> on card ending in <last4>. View details now.`

The POC now supports the two user-observed push shapes described above plus its original narrow manual formats. The three earlier research seeds remain unverified and disabled: their wording is different, and the Chase illustration has a card suffix rather than the observed ET timestamp. Citi is still not a verified runtime profile. All accepted records remain local test entries; no real-ledger auto-import was added.

## Recommended parsing contract

Status after the user-observed samples: optional transient title/subtitle fields, full-context negative classification, the two observed positive shapes, and a bounded generic call history are implemented for the POC. The remaining generalization/profile recommendations below are future work, not complete bank integrations:

1. Keep `title`, `subtitle`, and `body` separate and transient. Do not prepend titles to the current body parser: its positive patterns are anchored and may reject the combined text. Add optional fields to the action without breaking existing Body-only shortcuts.
2. Classify the complete context first. A title saying *Declined* or *Security alert* must override a purchase-looking body. Body-only processing cannot reliably do this, even if the body contains a valid amount and merchant.
3. Give each bank/channel a versioned parser profile. Initially use a bank selection plus one automation per bank. Multiple notification-source apps in one trigger are possible, but reliable automatic profile selection needs verified source-app information from Shortcuts; the text itself does not authenticate its sender.
4. Normalize successful candidates to `merchant`, integer `amountMinor`, explicit/assumed `currency`, event kind, optional transaction date, and receipt time. Dollar symbols alone do not establish USD; initially constrain support to the validated US profiles. Do not infer transaction date from notification receipt time.
5. Extract the transaction amount from semantic context, not whichever dollar amount occurs first. Some alerts include an amount and an alert threshold, balance, or foreign amount. Distinguish them with a validated profile or return needs-review.
6. Preserve legitimate merchant descriptors such as domain-style names, punctuation, and processor prefixes, while excluding card/account suffixes and links. The observed formats have targeted tests allowing processor asterisks and domain-style merchant names, with links/card/account data still rejected. Long-digit merchant descriptors remain conservative and may need further fixtures. Do not generalize an entire bank from one merchant.
7. Handle approved/pending purchases, declined attempts, refunds, reversals, payments, transfers, balances, fraud questions, and OTPs as different event types. A valid amount alone is not evidence of spending. Do not treat pending and settled notifications as automatically distinct purchases.
8. Keep the current conservative duplicate result until a stable event ID is demonstrated. Merchant + amount + a ten-minute window can suppress legitimate repeat purchases and miss delayed replays; document this limitation rather than calling it exact deduplication.
9. Unknown, ambiguous, truncated, or redacted content should produce a static needs-review status. Do not store rejected raw text or send it to an external model. Preserve source/evidence labels for test fixtures without storing real notification text.

## Validation before claiming support

For each bank, card type, app version, and language:

- Confirm a real purchase notification exposes the needed body fields to Shortcuts. Inspect title/subtitle/body on the owner's device; only retain redacted, synthetic equivalents as developer fixtures.
- Check an ordinary purchase and a repeat alert; a missing alert is a delivery problem, not a parsing success.
- Verify the outcome when declined/refund/security information occurs in the title as well as in the body. Do not manufacture real declines or spend money just to obtain fixtures.
- Test both unlocked and locked execution after first unlock following a restart. Remove display actions such as Show Content for unattended testing; inspect the sanitized last-run status afterward.
- Check currency and amount formats, card-not-present versus in-person purchases, merchant suffixes, notification truncation, and delayed authorization/posted events.

Current status: tested parser support for one user-observed Chase shape and one Wells Fargo purchase/threshold shape; historical Citi push evidence remains unverified. Per-alert delivery and fully unattended locked operation still need observation on the user's device. The app shows the latest 20 generic received-call statuses, including rejected/ignored alerts, separately from parsed purchase entries. No complete multi-bank or real-ledger import is claimed.

## Expanded shared rules — December 30, 2026

The capture and local-test apps now share conservative, anchored purchase/charge grammars for amount-first messages, “you spent/you were charged” messages, approved charges, and card-first purchase messages. Optional bank prefixes cover Chase, Wells Fargo, Citi/Citibank, Bank of America/BofA, Capital One, American Express/Amex, Discover, U.S. Bank, PNC, Truist, TD Bank, USAA, Navy Federal, Regions, Citizens, Fifth Third, Huntington, Santander, Ally, SoFi, BMO, HSBC, Synchrony, and Barclays. Body-only input still works; a bank label is neither required nor authenticated.

These additions are **synthetic grammar coverage**, not collected bank-specific push templates. Matching labels do not prove compatibility with every real alert. The targeted observed Chase and Wells Fargo rules still run first; Wells Fargo's known threshold sentence remains the only accepted multiple-dollar-amount exception. All other rules require exactly one valid positive amount, a safe merchant, and an exact optional card suffix. Card suffixes are discarded. Negative/security context in title or subtitle wins over positive purchase wording. Disputed/attempted/not-authorized events are now rejected as well.

Regression verification: 105 assertions across 13 pure-parser fixture groups passed on macOS, including all pre-existing pure-parser cases, 28 label variants, ten positive grammar examples, and negative/ambiguous/privacy examples. These checks do not test notification delivery. Other receipt/store/intent tests were not rerun in this pass.

Primary-source research confirms alert availability, not literal push grammar:

- [Bank of America account alerts](https://info.bankofamerica.com/en/digital-banking/alerts)
- [Capital One instant purchase notifications](https://www.capitalone.com/learn-grow/privacy-security/capital-one-credit-card-security-features/)
- [U.S. Bank account notifications](https://www.usbank.com/online-mobile-banking/account-alerts.html)
- [PNC account and card alerts](https://www.pnc.com/en/personal-banking/banking/online-and-mobile-banking/alerts.html)


## Targeted Citi Transaction Exceeds rule

A user-provided alert exposed a missing structure: the title is `Citi Alert: Transaction Exceeds`, and the body uses `A $23.45 transaction was made at SYNTHETIC PUB VANCOUVER CA on card ending in 0000. View details now.` Every value in this documented example and the tests is synthetic.

The parser now accepts this anchored body with optional exact title prefix and footer, discards card digits and navigation text, and retains only the merchant and positive amount. Negative title/subtitle context wins. Ambiguous amounts, unsupported currency, unsafe/truncated merchants, and malformed card boundaries remain rejected. This change does not replay previous rejected notifications; their raw bodies were never retained. Verify a fresh real Citi alert before claiming end-to-end delivery for Citi.

Received-call diagnostics now include configured-but-disabled captures. Unconfigured calls have no account owner and are not attributed to an arbitrary account. Storage failures before a receipt can be written still cannot appear in that history. Consequently, absence of a receipt alone is not proof that a notification automation did not execute.
