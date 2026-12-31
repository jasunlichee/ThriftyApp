# Widget previews

These PNGs are rendered from `WidgetBudgetView` by `WidgetBudgetTests.testRenderAllWidgetLayoutsAndSignedOutStates`. They show the final approved widget UI using synthetic merchants, amounts, and dates; they are not generated concept art or screenshots of a signed-in account.

The set covers the three Home Screen sizes in light/dark, circular and inline Lock Screen content, and the small signed-out prompt. Native iOS adds widget container styling and may adapt colors to the selected Home Screen appearance.

Regenerate with the widget layout test, then export its attachments with `xcrun xcresulttool export attachments`. Copy the named `Widget-<size>-<appearance>` PNGs only. Keep result bundles and attachment manifests (which contain local device identifiers) out of Git.
