# Awaaz on iPhone and iPad

Simulator screenshots from iPhone 17 Pro and iPad Pro 11-inch (M5), running iOS and iPadOS 26.5. Select a screenshot to inspect it. The final three rows use isolated previews of the app’s recording, translation and camera views. They show how those states look. Live recognition, permissions and audio routing still need physical device testing.

| Screen | iPhone | iPad |
| --- | --- | --- |
| Welcome | [<img src="iPhone/Welcome-1.png" width="138" alt="Welcome on iPhone">](iPhone/Welcome-1.png) | [<img src="iPad/Welcome-1.png" width="206" alt="Welcome on iPad">](iPad/Welcome-1.png) |
| Meet Mira | [<img src="iPhone/Welcome-2.png" width="138" alt="Meet Mira on iPhone">](iPhone/Welcome-2.png) | [<img src="iPad/Welcome-2.png" width="206" alt="Meet Mira on iPad">](iPad/Welcome-2.png) |
| Reply with a sign | [<img src="iPhone/Welcome-3.png" width="138" alt="Reply with a sign on iPhone">](iPhone/Welcome-3.png) | [<img src="iPad/Welcome-3.png" width="206" alt="Reply with a sign on iPad">](iPad/Welcome-3.png) |
| Conversation | [<img src="iPhone/Home.png" width="138" alt="Conversation on iPhone">](iPhone/Home.png) | [<img src="iPad/Home.png" width="206" alt="Conversation on iPad">](iPad/Home.png) |
| Expanded player | [<img src="iPhone/Expanded.png" width="138" alt="Expanded player on iPhone">](iPhone/Expanded.png) | [<img src="iPad/Expanded.png" width="206" alt="Expanded player on iPad">](iPad/Expanded.png) |
| Type a sentence | [<img src="iPhone/Type.png" width="138" alt="Type a sentence on iPhone">](iPhone/Type.png) | [<img src="iPad/Type.png" width="206" alt="Type a sentence on iPad">](iPad/Type.png) |
| Edit in Marathi | [<img src="iPhone/Edit.png" width="138" alt="Edit in Marathi on iPhone">](iPhone/Edit.png) | [<img src="iPad/Edit.png" width="206" alt="Edit in Marathi on iPad">](iPad/Edit.png) |
| Hindi result | [<img src="iPhone/HindiResult.png" width="138" alt="Hindi result on iPhone">](iPhone/HindiResult.png) | [<img src="iPad/HindiResult.png" width="206" alt="Hindi result on iPad">](iPad/HindiResult.png) |
| Speech setup | [<img src="iPhone/Speech.png" width="138" alt="Speech setup on iPhone">](iPhone/Speech.png) | [<img src="iPad/Speech.png" width="206" alt="Speech setup on iPad">](iPad/Speech.png) |
| Sample speech | [<img src="iPhone/SpeechDemo.png" width="138" alt="Sample speech on iPhone">](iPhone/SpeechDemo.png) | [<img src="iPad/SpeechDemo.png" width="206" alt="Sample speech on iPad">](iPad/SpeechDemo.png) |
| Greeting result | [<img src="iPhone/Greeting.png" width="138" alt="Greeting result on iPhone">](iPhone/Greeting.png) | [<img src="iPad/Greeting.png" width="206" alt="Greeting result on iPad">](iPad/Greeting.png) |
| About | [<img src="iPhone/About.png" width="138" alt="About on iPhone">](iPhone/About.png) | [<img src="iPad/About.png" width="206" alt="About on iPad">](iPad/About.png) |
| Privacy | [<img src="iPhone/Privacy.png" width="138" alt="Privacy on iPhone">](iPhone/Privacy.png) | [<img src="iPad/Privacy.png" width="206" alt="Privacy on iPad">](iPad/Privacy.png) |
| Sign to voice | [<img src="iPhone/Signing.png" width="138" alt="Sign to voice on iPhone">](iPhone/Signing.png) | [<img src="iPad/Signing.png" width="206" alt="Sign to voice on iPad">](iPad/Signing.png) |
| Sign examples | [<img src="iPhone/Examples.png" width="138" alt="Sign examples on iPhone">](iPhone/Examples.png) | [<img src="iPad/Examples.png" width="206" alt="Sign examples on iPad">](iPad/Examples.png) |
| Ten-sign demo | [<img src="iPhone/Demo.png" width="138" alt="Ten-sign demo on iPhone">](iPhone/Demo.png) | [<img src="iPad/Demo.png" width="206" alt="Ten-sign demo on iPad">](iPad/Demo.png) |
| Spoken result | [<img src="iPhone/Spoken.png" width="138" alt="Spoken result on iPhone">](iPhone/Spoken.png) | [<img src="iPad/Spoken.png" width="206" alt="Spoken result on iPad">](iPad/Spoken.png) |
| Type a reply | [<img src="iPhone/TypeReply.png" width="138" alt="Type a reply on iPhone">](iPhone/TypeReply.png) | [<img src="iPad/TypeReply.png" width="206" alt="Type a reply on iPad">](iPad/TypeReply.png) |
| Reply result | [<img src="iPhone/ReplyResult.png" width="138" alt="Reply result on iPhone">](iPhone/ReplyResult.png) | [<img src="iPad/ReplyResult.png" width="206" alt="Reply result on iPad">](iPad/ReplyResult.png) |
| Listening (preview) | [<img src="iPhone/Recording.png" width="138" alt="Listening (preview) on iPhone">](iPhone/Recording.png) | [<img src="iPad/Recording.png" width="206" alt="Listening (preview) on iPad">](iPad/Recording.png) |
| Translation (preview) | [<img src="iPhone/Translating.png" width="138" alt="Translation (preview) on iPhone">](iPhone/Translating.png) | [<img src="iPad/Translating.png" width="206" alt="Translation (preview) on iPad">](iPad/Translating.png) |
| Camera startup (preview) | [<img src="iPhone/Camera.png" width="138" alt="Camera startup (preview) on iPhone">](iPhone/Camera.png) | [<img src="iPad/Camera.png" width="206" alt="Camera startup (preview) on iPad">](iPad/Camera.png) |

## Playback

Select **Sign → Try sign to voice demo**. A matching installed voice speaks each of five phrases as its group of signs starts. The caption follows the listener’s language, and the label below Mira identifies the current sign. Pause or drag the timeline to examine a pose. The complete message appears once, without repeating the audio. The demo uses isolated dictionary tracks and does not test continuous camera recognition.

The conversation player uses the default Apple speaking rate at 1×. Speech and signing use the same playback multiplier. They can finish at different times because spoken language and ISL have different word order and duration.

## Audio diagnostics

The simulator emitted an empty-buffer diagnostic during an isolated AVSpeechSynthesizer.write call even when the callback ignored every buffer. Awaaz skips terminal buffers before writing audio. The earlier unsafeForcedSync warning was absent from the repeated iPhone greeting and UI run after moving voice lookup and session work onto dispatch queues. The other reported service messages did not recur in those runs.
