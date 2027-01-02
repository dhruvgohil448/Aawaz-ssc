<p align="center">
  <img src="Awaaz/Assets.xcassets/AppIcon.appiconset/Mac-128-1x.png" width="88" alt="Awaaz app icon">
</p>
<h1 align="center">Awaaz</h1>
<p align="center"><strong>Speak or type a message. Watch Mira sign it. Reply with a sign.</strong></p>
<p align="center">iPhone · iPad · Mac &nbsp; | &nbsp; SwiftUI &nbsp; | &nbsp; On-device processing</p>

Awaaz helps people who speak and people who use Indian Sign Language (ISL) share a conversation on one device. Mira, an animated signer, keeps the sentence visible while she signs. The other person can sign a supported reply, type it, or show it in large text.

<p align="center">
  <img src="Docs/Flow/iPhone/Welcome-1.png" width="30%" alt="Two people sharing a conversation">
  <img src="Docs/Flow/iPhone/Welcome-2.png" width="30%" alt="Meet Mira, the animated signer, raising her hand to say hello">
  <img src="Docs/Flow/iPhone/Welcome-3.png" width="30%" alt="The final welcome page introduces sign to voice and explains microphone access">
</p>

<p align="center">
  <a href="#try-the-demos">Try the demos</a> ·
  <a href="#live-conversations">Live conversations</a> ·
  <a href="#language-coverage">Languages</a> ·
  <a href="#build-and-run">Build and run</a> ·
  <a href="#how-it-works">How it works</a>
</p>

[Review the iPhone and iPad screens](Docs/Flow/README.md)

## Try the demos

These screenshots come from the iPhone simulator. Both demos work without microphone or camera access. Microphone and speech permissions are requested when you choose to start listening on a physical device.

### Voice to sign

1. Tap **Start a conversation** or **Skip**, then tap **Speak**.
2. Choose **Voice demo**. Awaaz displays the sample sentence **“Hello, how are you?”** and opens the player.
3. Watch Mira sign **Hello** and **How are you?** as two separate movements. The full sentence stays on screen. Tap **Play** if Reduce Motion is enabled.

<p align="center">
  <img src="Docs/Flow/iPhone/Home.png" width="30%" alt="Conversation player with Type, Speak and Sign controls">
  <img src="Docs/Flow/iPhone/Speech.png" width="30%" alt="Speech input with Voice demo, Type instead and Sign to voice options">
  <img src="Docs/Flow/iPhone/Greeting.png" width="30%" alt="The player showing the complete sentence Hello, how are you? and a two-sign sequence">
</p>

Use the speaker button to enable narration when a matching system voice is installed. Pause, drag the timeline, or switch between **1×**, **0.75×** and **0.5×**. At 1× the voice uses the system’s default speaking rate. Both clocks scale by the selected speed. A sign may continue after its words finish. Expand the player for a closer look at the hands.

### Sign to voice

1. Choose **Sign** under the player, or **Sign to voice · Camera or demo** from speech input.
2. Select the listener’s language and tap **Try sign to voice demo**.
3. Watch ten signs with five spoken phrases. Each phrase starts with its matching signs. Pause, scrub or change speed to study the hand shapes. If no matching voice is installed, the captions and signs still play offline.
4. The complete message appears at the end in the listener’s language. In English it reads **“Hello! I need help. Where is the hospital? I need medicine. Thank you.”** Choose **Replay demo** for signs and voice together or **Speak again** for audio alone.

<p align="center">
  <img src="Docs/Flow/iPhone/Signing.png" width="30%" alt="Sign to voice screen with the listener language and demo button">
  <img src="Docs/Flow/iPhone/Demo.png" width="30%" alt="Mira performing a sample gesture with the camera off">
  <img src="Docs/Flow/iPhone/Spoken.png" width="30%" alt="The ten-sign demo displays the complete message">
</p>

The demo matches ten individual dictionary recordings using the same distance calculation as the camera. The extra signs are confined to the demo. The camera still recognizes one supported sign at a time.

## Live conversations

| To do this | In Awaaz |
| --- | --- |
| Speak a sentence | Choose **Speak**, select a local speech language, start listening and tap **Done** when finished. |
| Type or correct a sentence | Choose **Type instead** or **Type**, enter the sentence and tap **Show signs**. Use the pencil to edit a message. |
| Sign a reply | Open **Sign**, select **Examples** to practise, then go back and tap **Start camera**. Keep your face and shoulders visible. Start with your right hand lowered, sign once, then lower it again. Keep your other hand out of frame. |
| Reply without the camera | Choose **Type a reply**, then **Show text** or **Speak**. |
| Start over | Use the trash button and confirm **Clear conversation** to return to the greeting. |

The seven supported camera signs are **Hello**, **Thank you**, **Yes**, **No**, **Water**, **Food** and **Tea**. A match can trigger speech automatically. Check the displayed words with the other person.

<details>
<summary>More screenshots of typing, sample speech and expanded playback</summary>

<p align="center">
  <img src="Docs/Flow/iPhone/Type.png" width="30%" alt="Sentence editor with automatic language detection and a Show signs button">
  <img src="Docs/Flow/iPhone/SpeechDemo.png" width="30%" alt="The Voice demo displays Hello, how are you? with the microphone off">
  <img src="Docs/Flow/iPhone/Expanded.png" width="30%" alt="Expanded playback puts Mira’s raised hand and the Hello caption above the timeline">
</p>

</details>

## Language coverage

The bundled phrasebook covers **14 languages** including English, Assamese, Bengali, Gujarati, Hindi, Kannada, Malayalam, Marathi, Nepali, Odia, Punjabi, Tamil, Telugu and Urdu. The interface is in English.

Try these examples offline. The last column describes the order of the movements. The original sentence stays visible in the conversation.

| Input | Meaning | Sign sequence |
| --- | --- | --- |
| Hello, how are you? | Hello, how are you? | HELLO → HOW ARE YOU |
| मुझे पानी चाहिए | I need water | I → WATER → NEED |
| मला पाणी पाहिजे | I need water | I → WATER → NEED |
| Thank you | Thank you | THANK YOU |

English goes directly to the sign planner. For other languages, Awaaz checks its [offline phrasebook](Awaaz/Media/Everyday.txt) first. Additional translations require an installed Apple translation pair to English on iOS, iPadOS or macOS 26 or later. Speech recognition, translation and narration use separate device resources. See [language coverage](Language-Coverage.md) for details.

## Build and run

Use a Mac with **Xcode 26 or newer**. Deployment targets are **iOS and iPadOS 17+** and **macOS 14+**.

```sh
git clone https://github.com/dhruvgohil448/Aawaz-ssc.git
cd Aawaz-ssc
open Awaaz.xcodeproj
```

Select the **Awaaz** scheme, choose a destination and press **⌘R**. For a physical iPhone or iPad, select your development team under **Signing & Capabilities**. To build and open the Mac app, run `swift Tools/Awaaz.swift run` from the repository root.

### Permissions and privacy

- **Microphone and speech recognition** enable live transcription on a physical device. If access is denied, open **Settings → Privacy & Security** and check both permissions for Awaaz.
- **Camera** access is requested when you start the live camera. Frames are processed on the device and are not saved.
- **Auto** speech recognition temporarily records up to 55 seconds to compare local transcripts. The recording is removed after processing or cancellation. Selecting one language streams microphone buffers directly to its recognizer.
- Messages and replies stay in memory for the conversation. Awaaz needs no account or application server. See the [privacy manifest](Awaaz/PrivacyInfo.xcprivacy).

## How it works

| Component | Implementation |
| --- | --- |
| [Speech input](Awaaz/VoiceInput.swift) | Apple Speech and AVFoundation use available on-device recognizers. Auto needs at least two candidates and can reject uncertain results. |
| [Sign planning](Awaaz/Phrases.swift) | The planner matches complete expressions first, applies limited word-order rules and fingerspells unfamiliar English words. |
| [Character animation](Awaaz/SigningCharacter.swift) | SwiftUI Canvas draws Mira’s arms and fingers using 44 joint positions per frame. [Motion tracks](Awaaz/MotionTrack.swift) interpolate the joints and slow down rapid movements. |
| [Narration](Awaaz/ReadAloud.swift) | A local Apple voice renders the original message. Direct English dictionary sequences can use separate audio cues. Other sentences share a playback clock, and long fingerspelling can continue after narration ends. |
| [Camera recognition](Awaaz/Camera.swift) | Vision tracks body and hand landmarks. The [matcher](Awaaz/SignMatcher.swift) compares wrist motion and finger shapes with recorded examples using dynamic time warping. |

> **Accuracy matters.** Awaaz is an experimental communication aid. It can miss regional variants, facial grammar and finger contacts. The camera handles one supported sign at a time. The adapted greeting and other movements still need review by fluent Deaf ISL signers. Confirm important messages directly with the other person.

## Testing

Run these checks from the repository root on macOS.

```text
swift Tools/Awaaz.swift check
swift Tools/Awaaz.swift playback
```

The first suite checks translation, motion continuity, timing, transcript selection and sign matching. The second checks muted narration, pause, resume, speed changes, seeking and interruptions with an installed English voice. Use **⌘U** in Xcode for [UI tests](Tests/UI/AwaazUITests.swift). Live microphone and camera behavior requires physical-device testing. See the [release checklist](Docs/Submission.md).

The [Swift runner](Tools/Awaaz.swift) calls Xcode and macOS command-line tools directly. Use `swift Tools/Awaaz.swift test mac` or replace `mac` with one or more simulator UUIDs. Append `--only=testCameraFreeDemo` to run just the sign-to-voice demo. Logs and Xcode results go under `.build/QA-…`. Use `swift Tools/Awaaz.swift release` to build and inspect an unsigned iOS app, or `swift Tools/Awaaz.swift verify PATH` to inspect an existing app or archive.

## Preparing reference motion

The [offline Swift importer](Tools/PrepareMotion.swift) uses Apple Vision, AVFoundation and ImageIO on a Mac. It accepts unmirrored recordings of a single signer facing the camera, animated image references, and still photos for letters. Keep the reference files outside the app. Use the filenames from the [dictionary](Awaaz/Media/Signs/dictionary.json) and uppercase letter names.

```text
swift Tools/PrepareMotion.swift Signs .build/References/Signs/hello.webp
swift Tools/PrepareMotion.swift Letters .build/References/Letters/A.jpg
swift Tools/Awaaz.swift check-vision
```

The original recordings are not required to build the app. Supply them locally for these examples. The importer writes 44 joints per frame to `.build/Vision/Signs` or `.build/Vision/Letters`. It samples movies at 21 frames per second and reads each frame of animated references. Vision provides 2D coordinates, so the depth channel is zero. Inspect finger contacts, crossed hands and occlusions carefully.

`check-vision` overlays all staged tracks onto a separate copy of the library, updates its dictionary frame counts and runs the offline suite. Review that copy with a fluent ISL signer before adopting any changes. The bundled poses remain the original adaptations prepared with MediaPipe. Neither building nor running Awaaz requires MediaPipe, Python or a network connection.

## Credits and usage

Awaaz includes **408 dictionary motion tracks**, **one adapted greeting** and **26 alphabet poses**.

- **407 tracks** come from the Indian Sign Language Research and Training Centre, Department of Empowerment of Persons with Disabilities, Ministry of Social Justice and Empowerment, Government of India. [ISLRTC’s conditions](https://islrtc.nic.in/faq/) prohibit resale and use for profiteering.
- **Need** comes from the Indian Sign Language Bible Dictionary by Bridge Connectivity Solutions Pvt. Ltd. The clip and its adaptation are licensed under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
- **How are you?** combines an adjusted pointing motion with two raised thumbs and a head tilt, based on [SIGNIFY’s description of the Bhagat Puran Deaf School example](https://usesignify.org/signs/how).
- The alphabet poses use [RealSign62](https://github.com/RealSign62/RealSign-Indian-Sign-Language-Dataset) references released under CC0.

[Full credits](Awaaz/Media/Credits.txt) · [Motion manifest](Awaaz/Media/Signs/dictionary.json)
