# Language coverage in Awaaz

The [Census of India 2011 language tables, Statement 1](https://censusindia.gov.in/nada/index.php/catalog/42458/download/46089/C-16_25062018.pdf#page=8) group mother tongues into 121 languages. The figures below count people reporting a mother tongue in each group in 2011. They do not measure current use, fluency, or sign language use. Local names and varieties can overlap with a larger census group. For example, the Hindi count includes Bhojpuri and other varieties. Support for Hindi does not establish support for each of them.

## What works without connectivity

- English goes directly to the ISL planner. The 13 additional phrasebook languages have common requests, questions, nouns and short sentence patterns. The device can also provide Apple translation for supported pairs after language packs are installed. This Mac reported Hindi–English support. The simulator can differ.
- The speech column indicates a language ID in the bundled multilingual Whisper model that the app accepts, including automatic detection. It does not certify recognition quality. Short phrases, accents and mixed languages can cause errors. Choose the language manually when necessary.
- Read-aloud reflects installed system voices on the test Mac. It varies by device. The language selector applies to input. Listen uses the original sentence. The translation and signing process does not create a new regional sign language.

## Scheduled languages

With an API key and explicit opt-in, [Sarvam transcription](https://docs.sarvam.ai/api-reference/speech-to-text/transcribe) and [text translation](https://docs.sarvam.ai/api-reference/text/translate-text) cover the 22 scheduled languages below. [Online speech output](https://docs.sarvam.ai/api-reference/text-to-speech/convert) covers a smaller set. These are documented capabilities, not live service tests. A dash means the corresponding route is unavailable in this build or on this Mac.

| Language | People | Offline phrasebook | Offline speech input | Local voice | Online voice |
|---|---:|---|---|---|---|
| Hindi | 528,347,193 | Yes | Yes | Yes | Yes |
| Bengali | 97,237,669 | Yes | Yes | Yes | Yes |
| Marathi | 83,026,680 | Yes | Yes | — | Yes |
| Telugu | 81,127,740 | Yes | Yes | Yes | Yes |
| Tamil | 69,026,881 | Yes | Yes | Yes | Yes |
| Gujarati | 55,492,554 | Yes | Yes | — | Yes |
| Urdu | 50,772,631 | Yes | Yes | — | — |
| Kannada | 43,706,512 | Yes | Yes | Yes | Yes |
| Odia | 37,521,324 | Yes | — | — | Yes |
| Malayalam | 34,838,819 | Yes | Yes | — | Yes |
| Punjabi | 33,124,726 | Yes | Yes | — | Yes |
| Assamese | 15,311,351 | Yes | Yes | — | — |
| Maithili | 13,583,464 | — | — | — | — |
| Santali | 7,368,192 | — | — | — | — |
| Kashmiri | 6,797,587 | — | — | — | — |
| Nepali | 2,926,168 | Yes | Yes | — | — |
| Sindhi | 2,772,264 | — | Yes | — | — |
| Dogri | 2,596,767 | — | — | — | — |
| Konkani | 2,256,502 | — | — | — | — |
| Manipuri | 1,761,079 | — | — | — | — |
| Bodo | 1,482,929 | — | — | — | — |
| Sanskrit | 24,821 | — | Yes | — | — |

## Other census groups

English has offline typing, microphone input, read-aloud and an optional online route. The remaining 98 groups have no dedicated translation route in this build. The five largest gaps in the table account for 19,093,103 people in the 2011 figures. Where these languages are used, community review of everyday requests and hand movements should precede rollout. The census ranking alone cannot identify the language needed in a particular village.

| Language group | People | Awaaz coverage |
|---|---:|---|
| Bhili/Bhilodi | 10,413,637 | No dedicated route |
| Gondi | 2,984,453 | No dedicated route |
| Kurukh/Oraon | 1,988,350 | No dedicated route |
| Khandeshi | 1,860,236 | No dedicated route |
| Tulu | 1,846,427 | No dedicated route |
| Khasi | 1,431,344 | No dedicated route |
| Ho | 1,421,418 | No dedicated route |
| Garo | 1,145,323 | No dedicated route |
| Mundari | 1,128,228 | No dedicated route |
| Tripuri | 1,011,294 | No dedicated route |
| Kui | 941,488 | No dedicated route |
| Lushai/Mizo | 830,846 | No dedicated route |
| Halabi | 766,297 | No dedicated route |
| Korku | 727,133 | No dedicated route |
| Miri/Mishing | 629,954 | No dedicated route |
| Karbi/Mikir | 528,503 | No dedicated route |
| Munda | 505,922 | No dedicated route |
| Savara | 409,549 | No dedicated route |
| Koya | 407,423 | No dedicated route |
| Nissi/Dafla | 406,532 | No dedicated route |
| Kharia | 297,614 | No dedicated route |
| Ao | 260,008 | No dedicated route |
| English | 259,678 | English input and read-aloud |
| Adi | 248,834 | No dedicated route |
| Konyak | 244,477 | No dedicated route |
| Mao | 240,205 | No dedicated route |
| Malto | 234,991 | No dedicated route |
| Bhotia | 229,954 | No dedicated route |
| Thado | 229,340 | No dedicated route |
| Kisan | 206,100 | No dedicated route |
| Tangkhul | 187,276 | No dedicated route |
| Tibetan | 182,685 | No dedicated route |
| Lotha | 179,467 | No dedicated route |
| Khond/Kondh | 155,548 | No dedicated route |
| Angami | 152,796 | No dedicated route |
| Rabha | 139,986 | No dedicated route |
| Dimasa | 137,184 | No dedicated route |
| Kolami | 128,451 | No dedicated route |
| Kabui | 122,931 | No dedicated route |
| Coorgi/Kodagu | 113,857 | No dedicated route |
| Lahnda | 108,791 | No dedicated route |
| Hmar | 98,988 | No dedicated route |
| Chakru/Chokri | 91,216 | No dedicated route |
| Kuki | 83,968 | No dedicated route |
| Kinnauri | 83,561 | No dedicated route |
| Yimchungre | 83,259 | No dedicated route |
| Bishnupuriya | 79,646 | No dedicated route |
| Paite | 79,507 | No dedicated route |
| Sangtam | 76,000 | No dedicated route |
| Chang | 66,852 | No dedicated route |
| Rengma | 65,328 | No dedicated route |
| Zeliang | 63,529 | No dedicated route |
| Khiemnungan | 61,983 | No dedicated route |
| Konda | 60,699 | No dedicated route |
| Wancho | 59,154 | No dedicated route |
| Arabic/Arbi | 54,947 | No dedicated route |
| Phom | 54,416 | No dedicated route |
| Parji | 52,349 | No dedicated route |
| Zemi | 50,925 | No dedicated route |
| Liangmei | 49,811 | No dedicated route |
| Lepcha | 47,331 | No dedicated route |
| Koda/Kora | 47,268 | No dedicated route |
| Mishmi | 44,100 | No dedicated route |
| Vaiphei | 42,748 | No dedicated route |
| Lakher | 42,429 | No dedicated route |
| Khezha | 41,625 | No dedicated route |
| Gadaba | 40,976 | No dedicated route |
| Limbu | 40,835 | No dedicated route |
| Halam | 38,915 | No dedicated route |
| Tangsa | 38,624 | No dedicated route |
| Mogh | 36,665 | No dedicated route |
| Koch | 36,434 | No dedicated route |
| Lalung | 33,921 | No dedicated route |
| Maram | 32,460 | No dedicated route |
| Deori | 32,376 | No dedicated route |
| Shina | 32,247 | No dedicated route |
| Nocte | 30,839 | No dedicated route |
| Juang | 30,378 | No dedicated route |
| Nicobarese | 29,099 | No dedicated route |
| Pawi | 28,639 | No dedicated route |
| Korwa | 28,453 | No dedicated route |
| Bhumij | 27,506 | No dedicated route |
| Anal | 27,217 | No dedicated route |
| Zou | 26,545 | No dedicated route |
| Maring | 25,814 | No dedicated route |
| Afghani/Kabuli/Pashto | 21,677 | No dedicated route |
| Pochury | 21,654 | No dedicated route |
| Tamang | 20,154 | No dedicated route |
| Jatapu | 20,028 | No dedicated route |
| Chakhesang | 19,846 | No dedicated route |
| Gangte | 16,542 | No dedicated route |
| Sherpa | 16,012 | No dedicated route |
| Rai | 15,644 | No dedicated route |
| Kom | 15,108 | No dedicated route |
| Ladakhi | 14,952 | No dedicated route |
| Balti | 13,774 | No dedicated route |
| Monpa | 13,703 | No dedicated route |
| Lahauli | 11,574 | No dedicated route |
| Sema | 10,802 | No dedicated route |
