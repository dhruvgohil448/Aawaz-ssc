# Awaaz

**Type or speak a sentence and watch a cartoon character sign it.** Awaaz is a SwiftUI prototype for conversations between people who use Indian Sign Language (ISL) and people who speak or write in other languages.

## The problem

Imagine asking for water at a busy bus stand. The person beside you signs in ISL, you speak Gujarati, and mobile data is unreliable. A transcript still requires both of you to read the same language. Looking up individual signs interrupts the conversation, especially when you need to include a name.

## What makes Awaaz different

**One character can play a whole sentence, including unfamiliar names.** Awaaz combines recorded motion data for familiar expressions with fingerspelling in a single timeline. You can slow down, pause or replay the part you missed without searching for another clip.

For example, type **I need water. My name is Riya.** The player sequences **I → WATER → NEED → MY NAME IS → R → I → Y → A**. The name can change without anyone having to record a new sentence. [Watch the animated example](Awaaz-Preview.gif).

## How it works

1. **Type or speak.** Try “મને પાણી જોઈએ છે” or “मुझे पानी चाहिए”. Check the detected language and correct it if needed.
2. **Check the meaning.** Awaaz keeps the original sentence visible alongside the English meaning used to select signs. Common phrases work offline.
3. **Watch and listen.** The character moves between signs using interpolated arm, wrist and finger positions. Expand the player or use Listen to hear the original sentence when a matching voice is available.
4. **Reply.** Record and review a short, silent signing video, then enter its meaning for read-aloud. Camera replies require a person to supply the meaning. The sample reply is scripted.

Awaaz has 408 sign tracks, 26 fingerspelled letters and four illustrated examples. Its sentence rules cover only some ISL structures. See [language coverage](Language-Coverage.md) for the distinction between detection, translation and speech support.

## Screenshots

Each pair shows the welcome screen and the conversation player.

### iPhone

<p align="center">
  <img src="Docs/iphone-welcome.png" width="34%" alt="Awaaz welcome screen on iPhone">
  <img src="Docs/iphone-player.png" width="34%" alt="Portrait signing player and input controls on iPhone">
</p>

### iPad

<p align="center">
  <img src="Docs/ipad-welcome.png" width="47%" alt="Awaaz welcome screen on iPad">
  <img src="Docs/ipad-player.png" width="47%" alt="Conversation player on iPad">
</p>

### Mac

<p align="center">
  <img src="Docs/mac-welcome.png" width="49%" alt="Welcome illustration and introduction on Mac">
  <img src="Docs/mac-player.png" width="49%" alt="Signing character beside the sentence and controls on Mac">
</p>

The iPhone and iPad screenshots come from the iPhone 17 Pro and iPad Pro 11-inch (M5) simulators. The Mac images show the native SwiftUI views at 1000 × 700 points.

## Compatible devices

| Device | Minimum system | Notes |
| --- | --- | --- |
| iPhone | iOS 17 | Use a physical device to test microphone and camera input. |
| iPad | iPadOS 17 | Rotate to landscape for side-by-side controls on wider displays. |
| Mac | macOS 14 | Requires a microphone for speech and a camera for recorded replies. |

Apple Translation requires iOS or iPadOS 18 or macOS 15 or later and a supported language pair. Installed voices and language packs vary by device. Local speech processing can take longer on older devices.

## Technology

| Layer | Implementation |
| --- | --- |
| Interface | Swift and SwiftUI with adaptive layouts and Reduce Motion support |
| Animation | SwiftUI Canvas, SIMD joint coordinates and timed pose interpolation |
| Speech | AVFoundation, Apple Speech and whisper.cpp with multilingual Whisper small Q5_1 |
| Language | Natural Language, a bundled phrasebook, Apple Translation and optional Sarvam services |
| Motion preparation | Python, MediaPipe, NumPy and Pillow, used only when rebuilding tracks |

## Build from source

On a Mac with Xcode 16 or later and a current SDK, run the following once. The project was verified with Xcode 27.3.

```sh
git clone https://github.com/dhruvgohil448/Aawaz-ssc.git
cd Aawaz-ssc
bash Tools/setup.sh
open Awaaz.xcodeproj
```

The setup script downloads the speech framework and model (about 245 MiB combined) and verifies their SHA-256 checksums. Keep the resulting files in place. The default app needs no API key.

Choose the **Awaaz** scheme, select **My Mac** or an iPhone or iPad simulator and press **⌘R**. For a physical iPhone or iPad, select your development team under Signing & Capabilities. On Mac you can also double-click **Run-Awaaz.command** after setup.


## Try it

1. Select **Skip**, then **Type**. Enter “I need water. My name is Riya.” and select **Show signs**. Awaaz plays I, WATER, NEED and MY NAME IS, then shows R, I, Y and A.
2. Try “Where is the school?” or “I am going to school tomorrow.” Use the slider to seek, change speed, expand or replay. With Reduce Motion enabled, press **Play** to start.
3. Try “મને પાણી જોઈએ છે” or “मुझे पानी चाहिए” in **Type**. Check the detected language in the editor. You can override the guess. The player keeps the original text and shows the English meaning used for sign selection.
4. Select **Speak**, choose a language or automatic detection, press **Start listening**, speak a complete sentence and press **Done**. Local recording runs for up to 55 seconds. The simulator uses a scripted voice demo. The automatically detected transcript and meaning can be edited by tapping the sentence.
5. **Listen** reads the original with the best available matching voice. **Auto-read** is on by default and starts speech with sign playback and replay. Turn it off for silent signing. When a matching voice is unavailable for offline speech, Awaaz can replay the current recording from memory. For typed text without a matching voice, **Listen in English** reads the English meaning. Custom replies also use installed voices.
6. **Reply in ISL** records up to five silent seconds for review. The user supplies the meaning. Only **Try sample** provides a scripted suggestion.

## Languages and privacy

See [language coverage](Language-Coverage.md) for the 121 Census groups and feature-level limits. Language support depends on the input method.

- **Offline voice** uses the bundled multilingual Whisper small Q5_1 model for automatic identification, transcription and English translation. The app exposes English and 14 Indian language IDs locally. The model can confuse similar languages, short sentences, names and dialects. Selecting English explicitly uses Apple’s on-device recognizer when available. Temporary microphone files are removed after processing or cancellation. The current offline recording stays in memory for playback until the sentence is replaced or the conversation ends. The app stores no transcript history.
- **Offline text** supports English and a limited set of phrases and sentence patterns in 13 Indian languages. Text outside the local phrasebook can use Apple Translation for supported pairs on macOS 15 or iOS 18 and later. A language pack may need downloading. Shared scripts can be ambiguous. The language menu overrides text detection. Only a few Romanized phrases are recognized.
- **Optional online mode** is off by default. Under **About → Optional online languages**, enter your own Sarvam API key and enable the switch. This sends recordings of up to 29 seconds to Sarvam for transcription. Non-English text outside the bundled phrasebook is sent for translation (2,000 characters maximum), and missing supported voices can use online speech synthesis. Online services may charge fees. The key is held in memory, never bundled or written to defaults. Clear it or quit to remove it.
- **Signing** combines 408 motion tracks, 26 fingerspelled letters and four illustrated examples. It handles a few word-order patterns and spells unfamiliar English words and individual digit names. Approximate romanization can change names. Non-Latin characters and symbols without a translation can appear as text only. The character cannot produce complete ISL grammar, facial expressions or spatial agreement. Tracking can lose finger contacts. These sequences need review by fluent Deaf ISL users. Do not rely on the demo as an interpreter.

## Assets and permitted use

The character’s 408 motion tracks were derived from recordings, including 407 from the ISL Dictionary of the Indian Sign Language Research and Training Centre, Department of Empowerment of Persons with Disabilities, Ministry of Social Justice and Empowerment, Govt. of India. [ISLRTC’s conditions](https://islrtc.nic.in/faq/) require attribution and prohibit resale and use for profiteering. The additional recording “need” is CC BY-SA 4.0. The RealSign reference images used to derive the alphabet poses are CC0. See [credits and sources](Awaaz/Media/Credits.txt) and the [motion manifest](Awaaz/Media/Signs/dictionary.json). Credits are also available in the app’s info sheet.

The [whisper.cpp Apple framework](https://github.com/ggml-org/whisper.cpp/releases/tag/b5907) and [multilingual small model](https://huggingface.co/ggerganov/whisper.cpp/blob/main/ggml-small-q5_1.bin) are installed by the setup script. See their [MIT notices](Awaaz/Media/Whisper-Licenses.txt). The framework is linked from Vendor. Use Xcode 16 or newer with a current SDK. The default app needs no online account.

## Development

- `Awaaz/Phrases.swift` turns typed text and speech transcripts into a timed sequence. `ConversationView.swift` controls playback. `InputView.swift` and `VoiceInput.swift` handle input.
- `SigningCharacter.swift` draws the original head and collar with articulated arms, wrists and fingers in SwiftUI Canvas. It interpolates poses on-device. The four original illustrated samples still use their bundled cartoon frames.
- `Media/Signs` contains motion data at 18 frames per second. Each manifest entry maps a lowercase word or expression to its file stem, frame count and original source. `Media/Letters` contains 26 static hand poses. Each `.pose` frame uses 44 joints × 3 coordinates × 2 bytes. Coordinates are little-endian signed 16-bit values in quarter units.
- Run `Tests/run.sh` on a Mac with Xcode or the Command Line Tools. It checks sentence planning, multilingual examples, fingerspelling, track sizes, joint positions and motion continuity at 60 Hz.

### Offline asset preparation

The prebuilt tracks are bundled. Neither Python nor reference footage is needed to build or run Awaaz. For developers regenerating motion, `Tools/track.py` takes 640×360 animated WebP references at 18 fps in `.build/References/Signs` and alphabet JPEGs in `.build/References/Letters`. Use the file stems from the manifest and uppercase letter names. With MediaPipe 0.10.21, NumPy 1.26 and Pillow installed, run `python3 Tools/track.py 0 1` from the project root. The two arguments select the worker index and worker count. Existing landmark files are reused. Run `python3 Tools/retarget.py` to fit the tracks to the character, adjust occluded alphabet poses, and update frame counts. Check any tracking warnings and review new signs with fluent ISL users.
