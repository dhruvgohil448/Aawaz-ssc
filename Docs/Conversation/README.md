# Conversation design

Mira’s face and hands carry the message. The signing area stays free of text, with the current sign directly below it. The sentence remains selectable and editable. When a translation is available, the original comes first and its English meaning follows.

<p>
  <img src="Start.png" width="30%" alt="Mira waiting for Play with Reduce Motion enabled in iOS">
  <img src="Result.png" width="30%" alt="Playback of I need water with Water highlighted">
  <img src="Hindi.png" width="30%" alt="Hindi sentence with its English translation">
</p>

[iPhone](iPhone.png) · [Dark mode](Dark.png) · [Landscape](Landscape.png) · [Recording](Recording.png) · [Translating](Translating.png) · [Expanded player](Expanded.png) · [Largest Dynamic Type](DynamicType.png) · [iPad](iPad.png) · [iPad landscape](iPadLandscape.png)

## Visual system

| Element | Treatment |
| --- | --- |
| Type | Rounded system title for the sentence and Awaaz wordmark, headline for sign cues, subheadline for source, language and input labels. Use monospaced digits for time. |
| Color | Mint stage on white in light appearance, deep sea green on charcoal in dark appearance. Reuse Awaaz’s ink, secondary text and teal. Reserve the red microphone for live capture. |
| Spacing | Use 4 pt within text groups, 8 pt between related controls and 12–16 pt between groups. Use 24 pt phone margins, tightening to 16 pt in narrow windows and increasing to 40 pt on large screens. |
| Interaction | Give buttons at least 44 pt of target space. Use labeled circles for Type, Speak and Sign. Keep the playback slider native for adjustable VoiceOver actions. |
| Motion | Crossfade the active sign over 160 ms. Animate the recording countdown only when the second changes. Leave recorded hand motion on the playback clock. Reduce Motion turns off automatic signing, press scaling and decorative transitions. Play remains available. |

## Conversation states

- **Recording** shows the microphone, time remaining and the latest words. Automatic detection explains when it will identify the language. Done ends capture. Cancel discards it. Open Other options to switch to the demo, typing or signing.
- **Translating** keeps the source sentence, language direction and Cancel visible while an installed translator is working. Phrasebook matches go straight to the result.
- **Playback** highlights the active sign by shape and color. Long sequences show one cue at a time. Fingerspelling shows a letter and its position. The full message sits below playback, followed by the English translation when applicable, the sign summary and replies.

In portrait the input row stays within reach while the conversation scrolls. Wide windows pair Mira with the transcript and controls. Accessibility text sizes put the controls in the scroll area, stack the actions and give the timeline its own row.

## Verification notes

The iPhone and iPad captures come from Simulator. The recording and translation previews use sample data in a separate build. The app still requires a physical device for live speech. The Hindi result comes from the actual typed-input flow using the bundled phrasebook.

Local tests for phrase mapping, motion and playback passed. Simulator checks cover the accessible names for Type, Speak and Sign, the changing cue exposed to VoiceOver, scrubbing, speed, expansion, rotation, the largest Dynamic Type category, and editing and clearing a multilingual conversation. Apple’s standalone accessibility description audit passed. The combined audit timed out. The calculated primary text and secondary text contrast ratios against the light canvas are 14.46∶1 and 6.79∶1. The active sign text against its mint background is 5.24∶1.

With Reduce Motion enabled in iPhone Simulator Settings, the greeting and a new sample stayed paused until Play was pressed. The test restored the original setting afterward. Spoken VoiceOver traversal and live speech still need physical-device verification.
