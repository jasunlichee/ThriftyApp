# Thrifty widgets

The widget update uses version **1.2**. Local build **18.1** includes Left/Spent options and was installed and approved on the paired iPhone before TestFlight distribution. The GitHub README includes renders of the actual widget views using synthetic data.

## Available widgets

- **Spending budget**, small: category ring with the selected monthly amount and a small “left” or “spent” label inside, rounded to the nearest dollar. Medium and large rings use the same whole-dollar display.
- **Spending budget**, medium: the same ring, larger monthly spent/budget rows, and a green or red pill showing the amount left or over today. The daily-allowance baseline is calculated internally but not shown as a separate row.
- **Spending budget**, large: the medium header plus the four latest purchases, using the account's category icons and colors.
- **Budget ring**, circular Lock Screen widget: a monochrome progress ring with the selected Left or Spent amount inside, rounded to the nearest dollar for legibility. Detailed spending rows, daily status, purchase amounts, and the inline widget retain cents.
- **Budget balance**, inline Lock Screen widget: the selected amount and “left” or “spent,” above the clock.

Home Screen widgets offer **Show → Amount Left / Amount Spent** in Edit Widget. Amount Left remains the default for existing widgets. The ring continues to visualize spending by category in either mode; the selection changes its center amount.

The circular and inline Lock Screen widgets each have separate **Left** and **Spent** gallery versions. Existing widget kinds are preserved. Both versions use the same monthly totals, sign-out behavior, and Summary destination.

Home Screen widgets support **Automatic**, **Light**, and **Dark** in Edit Widget. Automatic follows the device appearance. iOS tint/clear rendering can additionally adapt the widget's colors. The widget extension requires iOS 17 or later; the containing app retains its existing deployment target.

Tap a widget or a purchase row in the large widget to open the current month's Summary, without opening a purchase editor. Cached purchase links from earlier local widget builds also redirect to Summary. All variants prompt for sign-in when the shared account snapshot is absent. Signing out clears the shared snapshot and requests widget timeline reloads.

## Adaptive daily allowance

Calculate using whole cents and the device's local calendar:

1. Remaining at the start of today = monthly budget − this month's spending before today.
2. Today's allowance = max(0, remaining at the start of today) ÷ days left in the month, including today, rounded down to cents.
3. Left today = today's allowance − today's spending. A negative value is shown as “over today.”

For a $1,000 budget in a 30-day month, the initial allowance is $33.33. With $375 left at the start of the 16th and 15 days remaining, it becomes $25. Spending $10 today leaves $15; spending $30 puts today $5 over. Today's purchases do not also shrink today's baseline. Tomorrow recalculates using the new remaining budget.

Moneyboard bill IDs are excluded, matching the app's discretionary-spending budget. Net refunds restore budget. Future-dated purchases do not count before their date. Calendar-day arithmetic handles DST, month boundaries, and leap years. Scheduled midnight timeline entries rebalance the allowance and reset the month without requiring the app to be opened.

## Local data and updates

The app exports a protected local snapshot through `group.jasunlichee.Thrifty`; the extension does not initialize Firebase or receive authentication credentials, bank account details, or raw notifications. The snapshot contains this month's dated amounts/categories, category appearances, and at most five recent purchase descriptions (four are shown).

Account edits and synced budget/category changes publish a new snapshot. A successful background bank capture appends its sanitized amount directly and requests a widget reload before the foreground import. The capture's UUID is retained as its ledger UUID, avoiding double counting when the app imports it. Cross-process locking preserves captures racing with foreground saves. Signing out removes the snapshot, and late captures cannot recreate it. iOS determines when requested reloads are displayed.

## Validation

`ThriftyTests/WidgetBudgetTests.swift` covers adaptive allowance, midnight/month resets, DST/leap days, refunds/overspending, invalid amounts, bill exclusion, category appearances, duplicate IDs, concurrent foreground/capture merges, account switches, sign-out, corrupt-cache recovery, deep links, and amount-mode selection and image renders of all five layouts in both Left/Spent modes, light/dark, and signed-out states.

The latest complete unit suite passed: **89 passed, 1 existing skip**, with no failures. The signed app and extension both contain the shared App Group entitlement; compiled App Intent description checks passed for both bundles. File-protection assertions run on real devices because Simulator uses the Mac filesystem.

To run locally, use scheme **Thrifty** and a simulator or paired development device. Builds include the **ThriftyWidgets** extension automatically. After local approval, the existing Xcode Cloud distribution workflow uploads builds to TestFlight. `TestFlight/WhatToTest.en-US.txt` supplies the beta notes.
