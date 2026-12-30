# Screenshot gallery

`feature-*.png` images show real Thrifty views on an iPhone with synthetic local data. The gallery uses three tabs, with categories in Settings, to match the regular app's navigation. `setup-*.png` images are the separate bank Shortcuts walkthrough; they are not the main app demo.

Regenerate the feature images with the Debug UI test `ThriftyUITests.testCaptureReadmeFeatureGallery`. The test launches `--thrifty-demo --thrifty-readme-fixtures`, populates only the preview user, and never signs into Firebase. The light/dark appearance arguments are process-local defaults; it does not change the user's saved Night Mode preference.

Example after configuring signing for your own device:

```sh
xcodebuild -project Thrifty.xcodeproj -scheme Thrifty -configuration Debug \
  -destination 'platform=iOS,name=Your iPhone' \
  -resultBundlePath /tmp/ThriftyFeatureGallery.xcresult \
  -only-testing:ThriftyUITests/ThriftyUITests/testCaptureReadmeFeatureGallery test
xcrun xcresulttool export attachments \
  --path /tmp/ThriftyFeatureGallery.xcresult \
  --output-path /tmp/ThriftyFeatureGalleryAttachments
```

Use the attachment manifest's `Feature-<screen>` names to copy only gallery images to `feature-<screen>.png`. Do not commit the test result bundle, diagnostic archives, manifests with device identifiers, or screenshots from a signed-in account. Inspect every selected image before publishing.
