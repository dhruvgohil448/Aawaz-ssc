# Awaaz release checklist

Use this checklist against the exact iOS and macOS archives intended for distribution. A local build checks compilation and packaging. It cannot establish App Review approval or accuracy with new signers.

## Privacy and access

The [privacy manifest](../Awaaz/PrivacyInfo.xcprivacy) declares no tracking, no tracking domains and no data collected by the developer. Verify that these statements still describe the release build before answering the [App Store privacy questions](https://developer.apple.com/app-store/app-privacy-details/).

| API | Declared reason | Awaaz use |
| --- | --- | --- |
| User defaults | CA92.1 | SwiftUI stores preferences for this app, including the welcome and read-aloud settings. |
| System uptime | 35F9.1 | Camera code measures elapsed time between observations and checks for stalled frames. |

Review [Apple’s required reason list](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype) after code or dependency changes. Keep the manifest in the app’s Copy Bundle Resources phase. Expect it at the iOS app root and in the Mac app’s `Contents/Resources`.

The [Mac entitlements](../Awaaz/Awaaz-macOS.entitlements) enable [App Sandbox](https://developer.apple.com/documentation/security/app-sandbox), [camera access](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.camera), [sandbox microphone use](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.microphone) and [hardened runtime audio input](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.audio-input). They grant no network client or server capability. Check the signed Mac app with `codesign -d --entitlements :- /path/to/Awaaz.app`.

Keep camera, microphone and [speech usage descriptions](https://developer.apple.com/documentation/bundleresources/information-property-list/nsspeechrecognitionusagedescription) in the generated property lists for both platforms. The app checks [local recognizer support](https://developer.apple.com/documentation/speech/sfspeechrecognizer/supportsondevicerecognition) and requires on-device recognition for each request. Auto language detection uses a temporary recording. Voice playback renders a temporary audio file. Check that normal completion and cancellation remove both, including after a permission or device error.

## Before distribution

Run `swift Tools/Awaaz.swift verify /path/to/Awaaz.xcarchive` on each Release archive. It compares the motion files, credits and phrasebook, checks PNG dimensions and alpha, validates privacy and permission keys, and flags unexpected embedded models and library paths. This check does not sign, upload or validate an App Store submission.

The project’s Mac signing override is currently `-` for local builds. Choose a valid distribution team and identity for the final Release archive. The simulator bundle identifier differs from the device and Mac identifier. Keep the device identifier consistent with App Store Connect.

- [ ] Confirm the final app IDs, team, version, build numbers, certificates and provisioning for each platform. Archive Release with distribution signing and inspect the privacy report, resources and entitlements in Xcode Organizer. Validate each archive without uploading it until the owner authorizes publication.
- [ ] Verify rights to distribute all media. Check [the credits](../Awaaz/Media/Credits.txt), the dictionary’s resale and profit restrictions and the license for the adapted “need” track against the intended distribution. Retain attribution. Resolve any uncertainty with the rights holders before distribution.
- [ ] Supply a working [privacy policy URL](https://developer.apple.com/help/app-store-connect/reference/app-information/app-privacy) in App Store Connect and an accessible link inside the app. Check [guideline 5.1.1](https://developer.apple.com/app-store/review/guidelines/#privacy). Compare the published policy against the [offline policy](../Awaaz/InputView.swift) under About Awaaz → Privacy policy. Verify permissions, data use, retention, deletion and support contact details.
- [ ] Complete the support URL, age rating, export compliance answers, availability, screenshots and review notes. Describe isolated sign matching and resource requirements accurately. Avoid claims of continuous translation or verified clinical accuracy.

## Device and accessibility checks

- [ ] Test a fresh install and an update. Verify exactly three welcome pages, Back, Skip, completion, relaunch and replay from About. Check all controls and captions on compact and large iPhones, both iPhone Duo screens and fold transitions, iPad window sizes, and narrow and wide MacBook windows.
- [ ] Repeat with large text, VoiceOver, Reduce Motion, Increase Contrast and keyboard navigation. Confirm tap targets remain reachable, focus follows sheet presentation and dismissal, and captions stay clear of hands at every playback speed.
- [ ] Open Privacy policy with connectivity disabled. Verify the disclosure announces its state, text remains readable at the largest size, and Clear conversation on Home removes messages, replies and earlier history while retaining preferences. Test temporary audio cleanup after a forced quit.
- [ ] With connectivity disabled, test typed English, Hindi and Marathi phrasebook entries, unsupported text, missing voices and missing translation resources. Check that no server fallback or download appears.
- [ ] On hardware, allow and deny each permission separately. Interrupt recording and playback, leave the app, then return. Check camera and microphone indicators stop. Verify pause, seek, replay, speed and cancellation during speech preparation.
- [ ] Compare automatic and manual recognition with real speakers. Include short or ambiguous utterances and a device with only one installed language. Test all seven isolated signs with multiple fluent ISL users. Include unknown signs, other people, occlusion, poor lighting, changes in handedness and loss of tracking. Record false matches, missed matches and latency. Recheck unintended speech before release.
- [ ] Have fluent Deaf ISL reviewers assess sign order, contacts, orientation, facial cues and fingerspelling. Current [technical checks](../Tests/main.swift) reuse dictionary data. They cannot establish real-world comprehension.
