# Yofardev AI: showcase film, drawn stage (approved by the owner on 2026-12-27; the costume borrowed from a film was then taken out of the tour, for a public video)

16:9, 1920×1080, 60 fps, 47 bars at 96 BPM = 1:57.5. In English. Every frame of the
app is the real app (macOS window) recorded live; the voice is its own on-device
Phonon (Trevor), the sounds are its own. Replies, weather and news are scripted.
It replaces the November 2026 film, which shows the vector avatar. No footage is reused.

## Audience and story

- **Who**: developers and curious people landing on the GitHub README, often muted at first.
- **Idea**: "Somebody lives in this app." You can touch his world, and he takes you through it.
- **First three seconds**: a tap on the living-room lamp. The room goes dark, and so does his face.
- **Early proof**: at 13 s he waves, speaks, and his face follows what is said.
- **Peak**: one uncut take. "Show me what you can do." In a single reply he changes place,
  mood and costume mid-sentence.
- **Quiet beat**: the library in the storm, no music, before the peak.
- **Ending**: goodnight by the fire, then the wordmark, "Open source" and the repository address.

## Art direction

| Decision | Choice |
|---|---|
| Palette, type | Ink `#16121D`, the current place's accent; Fraunces (display), Manrope (labels), both bundled in the app |
| Framing | A plain phone frame, large; tight crops on the animated details; the place's own colours blurred behind |
| Signature move | The frame's light follows the scene: lamp off, the whole picture dims |
| Motion | Cuts on touches and words. Slow pushes. One whole-picture hit (the lightning) |
| Sound | The app's ambiences and touch sounds lead; score light, silent in the library, full in the tour |
| Muted | Lamp, faces, touches and the tour read without sound; his lines are the app's own captions |

## Beats (47 bars, 1:57.5)

| Bars | Time | Section → music role | What we see | On-screen text | Run |
|---|---|---|---|---|---|
| 1–3 | 0:00 | cold → intro | Tap: lamp off, his face goes dark. Tap: light again | "Somebody lives in this app." | `lamp` |
| 4–5 | 0:07 | title → hit | Wordmark over the lit room | "Yofardev AI" | `lamp` |
| 6–13 | 0:12 | listen → verse | He is greeted, waves, speaks; then good news and bad news: the face changes | "He talks." / "He takes it personally." | `hello` |
| 14–18 | 0:32 | tools → verse2 | A question about Tokyo's weather: tool chip, spoken answer | "He looks things up." | `weather` |
| 19–25 | 0:45 | touch → groove | Quick cuts, one touch each: owl, kettle, train curtain, café window, gull, squirrel, greenhouse plant | "Go on, touch things." | `touch_*` |
| 26–29 | 1:02 | storm → breakdown | Library at night. Rain, the pendulum, him. Lightning, then thunder | none | `storm` |
| 30–37 | 1:12 | tour → climax | "Show me what you can do." One uncut take | "One reply. One take." | `tour` |
| 38–42 | 1:32 | hood → verse | The painting comes apart into its real layers; facts | "Ten places. One Rive file." / "Voice on the device." / "Any LLM you like." | layers |
| 43–47 | 1:45 | finale → finale | Campfire: "Goodnight." End card on the last chord | "Open source" + repository address | `goodnight` |

## Lines

| Run | User | He says |
|---|---|---|
| `hello` 1 | Hey, anyone home? | Oh, hi! Come in, I was just talking to the cat. |
| `hello` 2 | I got the job! | You did? That's wonderful! |
| `hello` 3 | But I broke your mug. | Oh. Not the blue one. |
| `weather` | Do I need an umbrella in Tokyo? | Eighteen degrees and light rain. So, yes. |
| `tour` | Show me what you can do. | (library) Come in, it's pouring. (lightning, surprised) Did you see that? (mountain hut, sad) Brr. Too cold. (beach) Let's try the beach. (spaceship, Singularity) Or somewhere further. (hoodie, campfire) And back home. |
| `goodnight` | Goodnight! | (wave) Goodnight. I'll keep the fire going. |

## Capture

Backend: macOS window, proven on this app. The harness is `integration_test/film_capture_test.dart`
(one run per launch, `--dart-define=RUN=<run>`).
About 13 runs, one free 1920×1080 display, roughly 30 minutes.

Must be in `main` before the captures: moods, the calm library, the new spaceship sky, the
repainted details, and **changes of place, mood and costume within a reply** (the tour needs them).
Not promised on screen: held props, other clothes, seasons, weather outside. They are not drawn.

## Music

`storybook` score, new section map, same 96 BPM. Quiet: bars 1–3 and 26–29. Loud: 30–37.
Suno-style prompt for a drop-in: *"warm animated-film score, 96 BPM, D major, felt piano,
pizzicato strings, clarinet, light brushes, near silence at 1:02, joyful full strings from 1:12,
soft resolve at 1:45, instrumental"*.
