# Xcode Cloud configuration

The existing Thrifty **Default** workflow builds `main`. A GitHub push can start this workflow independently of the local iPhone build. The failure inspected on December 30, 2026 was a missing `Thrifty/GoogleService-Info.plist` after the configuration was removed from Git history.

`ci_scripts/ci_post_clone.sh` now restores that file from a secret environment variable before Xcode builds the app. It validates the plist and regular Thrifty bundle identifier, writes with owner-only permissions, and does not print configuration values. Missing or invalid configuration stops the cloud build with a static setup error.

## One-time workflow setup

1. In App Store Connect → Thrifty → Xcode Cloud, edit the **Default** workflow.
2. In **Environment**, add `THRIFTY_FIREBASE_CONFIG_BASE64`. Mark it **Secret** (called **Keep value redacted** in Xcode). Do not use a public variable.
3. From Terminal in the repository root, copy the local Firebase plist as one base64-encoded line:

   ```sh
   base64 -i Thrifty/GoogleService-Info.plist | tr -d '\n' | pbcopy
   ```

4. Paste into that secret variable and save the workflow. Do not paste the value into chat, an issue, build notes, or a source file. Base64 is encoding, not encryption; the value must remain secret.
5. Start a new build from the latest `main` commit containing the post-clone script. Retrying an older commit without the script will still fail.

The local plist remains ignored by Git. Use the regular Thrifty Firebase configuration, not a different app's configuration. This build setup does not rotate API keys or change Firebase access rules. The configuration is included in the compiled iOS app as required by the Firebase client SDK; the workflow keeps it out of source control and build logs.

The script is self-contained because Xcode Cloud runs custom scripts from a temporary directory. It finds the checkout using `CI_PRIMARY_REPOSITORY_PATH`. See Apple's [custom script documentation](https://developer.apple.com/documentation/xcode/writing-custom-build-scripts) and [workflow environment settings](https://developer.apple.com/documentation/xcode/xcode-cloud-workflow-reference).

Local checks: `sh -n ci_scripts/ci_post_clone.sh` and `python3 scripts/test-cloud-config.py`. The latter uses synthetic data only and checks successful restoration, file permissions, invalid/missing inputs, wrong app configuration, and quiet error reporting. These checks do not prove a cloud archive or TestFlight upload has succeeded.


## Successful archive but no TestFlight build

The owner’s workflow screenshot showed **Actions → Archive - iOS → Distribution Preparation: None**. This creates an archive without preparing TestFlight delivery. In the workflow editor, change that selection to **App Store Connect** (older Apple documentation calls the external-compatible option **TestFlight and App Store**), save, and start a new build. This does not publish an App Store release and does not change an already completed archive.

Configure a TestFlight post-action and select the intended external group if the workflow offers that step. After delivery and processing, check the global TestFlight iOS Builds list, then add the new build to the external group and complete Beta App Review if required. A successful archive check by itself is not evidence that a public invitation can install the new build.
