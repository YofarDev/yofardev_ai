# Yofardev AI

[![CI](https://github.com/YofarDev/yofardev_ai/actions/workflows/ci.yml/badge.svg)](https://github.com/YofarDev/yofardev_ai/actions/workflows/ci.yml)

An open-source Flutter app that gives an AI assistant a voice, an expressive Rive avatar, and a world to inhabit. Type a message or use speech input on supported platforms; the assistant streams its reply, speaks it aloud, and acts along with the conversation.

[Android releases](https://github.com/YofarDev/yofardev_ai/releases) · [Web demo](https://yofardev-ai.web.app) (limited features) · [Buy me some tokens on Ko-fi](https://ko-fi.com/yofardev)

Bring your own LLM: connect a cloud or local server through an OpenAI-compatible API. The voice runs on-device; the language model runs wherever your configured endpoint lives.

## A look at the app

<p align="center">
  <a href="film/yofardev-ai-film.mp4"><img src="film/poster.jpg" width="100%" alt="Yofardev AI showcase film: open the two-minute video" /></a>
</p>

<p align="center"><b><a href="film/yofardev-ai-film.mp4">▶ Watch the showcase film</a></b> (2 min): every app frame is a real capture, with the app's own on-device voice and an original score. How it was made: <a href="film/README.md">film/README.md</a>.</p>

<p align="center">
  <img src="screenshots/stage-living-room.png" width="24%" alt="The Rive avatar in the living room, with the stage composer and history controls" />
  <img src="screenshots/weather-tablet.png" width="24%" alt="The assistant checking the weather on its tablet, with a running-tool indicator" />
  <img src="screenshots/campfire-story.png" width="24%" alt="The assistant telling a story beside a rainy campfire, with a speech caption" />
  <img src="screenshots/beach-sunset.png" width="24%" alt="The avatar on the beach at sunset, with animated wildlife" />
</p>

Actual app captures from the Rive rework, recorded on macOS with scripted conversations. See [screenshot sources](screenshots/README.md).

## Features

### A character and a living stage

- **Expressive Rive avatar:** facial expressions, blinking, gaze, gestures, and speech-driven lip sync aligned with the sentence text and audio.
- **Ten interactive scenes:** living room, campfire, beach, deep space, café, mountain hut, forest cabin, train compartment, library, and greenhouse. Tap props, drag scene controls, and meet the resident wildlife.
- **Animated journeys:** the avatar walks into the next scene through a pop-up storybook, a forest path, a rocket, or a portal, depending on the destination.
- **A changing world:** time of day, rain, fog, moon phases, seasonal details, and ambient sound. Own-location weather can update the world when configured and permission is already granted.
- **Wardrobe and personality:** hats, tops, glasses, colour variants, and costumes (each with a signature move; Batman, RoboCop and the Singularity also change the voice), plus personas that influence the assistant's replies and body language.

### Conversation and voice

- **Streaming replies and queued speech**, with a stop control to interrupt the assistant.
- **On-device Phonon TTS** for French and English (Trevor in English, Marius in French): the model is bundled in the app, so speech works offline with nothing to download.
- **Text or microphone input** on supported platforms, plus image attachments when the selected model supports vision.
- **Live speech captions**, local chat history, generated chat titles, and editable memory carried between conversations.
- **Multiple LLM configurations**, with task-specific choices for the assistant, title generation, function calling, and memory extraction.
- **French and English UI**, scene-aware glass surfaces, screen-reader actions, reduced-motion support, and adaptive rendering quality.

### Tools

The assistant can look up weather, search the web, read web pages, retrieve popular news, calculate, count characters, set alarms where supported, and change its appearance or scene. Tool availability depends on the platform, configured services, and model support for function calling.

## Get started

Install an Android APK from [Releases](https://github.com/YofarDev/yofardev_ai/releases), or build from source below. No API keys are bundled.

1. Open the stage's **More menu → Settings**.
2. In **Task LLM Configuration**, add an LLM configuration with your provider's base URL, model name, and API key (if required), then select it for the assistant. Use an OpenAI-compatible endpoint that supports streaming chat completions and JSON responses; use a model with tool support for function calling, or turn **Use tools** off in its configuration (small local models often call them for no reason).
3. Check the voice status in Settings. The bundled Phonon model is installed and loaded in the background on first launch; once ready, speech generation works offline. LLM replies still need access to your chosen server.
4. Optionally open **Function Calling Configuration**, enter credentials for the services you want, and enable them:

   | Service | Configuration |
   | --- | --- |
   | [OpenWeather](https://openweathermap.org/api) | API key for weather |
   | [New York Times](https://developer.nytimes.com/) | API key for popular news |
   | [Google Custom Search](https://developers.google.com/custom-search/v1/overview) | API key and search engine ID for web search |

5. Return to the stage and send a message. The More menu also contains the scene picker and caption toggle.

Chat history, memory, and settings are saved locally. Prompts and attached images are sent to the LLM endpoint you configure; enabled online tools contact their respective services.

## Build from source

You need Flutter **3.50+** (Dart 3.14+) and the toolchain for your target platform (Android SDK for Android, Xcode for macOS/iOS; iOS 18+, macOS 15+, Android API 24+).

```bash
git clone --depth 1 https://github.com/YofarDev/yofardev_ai.git
cd yofardev_ai
flutter pub get
flutter run
```

That gives you the whole app, answering in text. To let it speak, install the voice before building:

1. Accept the terms of [Phonon 40M multilingual](https://huggingface.co/gradium/phonon-40m-multilingual) (CC BY-NC 4.0, free account) and create a read token.
2. Run `HF_TOKEN=<your token> ./scripts/fphonon.sh`. It downloads about 75 MB for Android and Linux, and checks every file.
3. For iOS and macOS, also export the Core ML bundle on a Mac: see [docs/voice.md](docs/voice.md).

To build an Android release APK:

```bash
flutter build apk --release
```

Generated Dart files and Rive assets are committed. After changing annotated models or localization files, regenerate them:

```bash
dart run build_runner build --delete-conflicting-outputs
flutter gen-l10n
```

The bundled `.riv` files are ready to use. To change the vector art or animation, see the [Rive source guide](rive/README.md) and [asset contract](rive/CONTRACT.md); rebuilding them uses `./scripts/frive.sh` and requires the Rive CLI and `uv`.

## Platforms and limitations

| Platform | Status |
| --- | --- |
| Android | Primary target for the full experience. |
| macOS | Used for development and integration captures. Text chat, Rive, and Phonon are exercised; microphone input is disabled. |
| iOS | Project files are present; not validated end to end. |
| Windows / Linux | Build targets are present; not validated end to end. |
| Web | Limited demo; native voice and other platform-dependent features are not equivalent to the mobile app. |

Model support for structured replies, tools, and images varies by provider. Tool results also depend on external APIs and their availability. French and English are the app's spoken languages; other languages stay text-only. Rendering tiers adapt to device load, battery saver, and thermal conditions, so effects may differ between devices.

## Development

The app uses feature-based Clean Architecture under `lib/features/`, with shared services and design components in `lib/core/`. Flutter BLoC/Cubit handles state, Freezed handles models, `Result<T>` represents failures, get_it provides dependencies, and go_router handles navigation. Rive drives the avatar, scenes, and animated UI controls.

Before finishing a change:

```bash
./scripts/fverify.sh --fix
```

The local quality gate checks formatting, analyzes the app, and runs tests, including the architecture rules. [CI](.github/workflows/ci.yml) runs the same gate on every push and pull request. See [docs/](docs/README.md) for how the avatar, the voice and the Rive pipeline work, [AGENTS.md](AGENTS.md) for project conventions, and [scripts/README.md](scripts/README.md) for scaffolding, localization, and asset tools.

## Earlier demo

The [original YouTube demo](https://www.youtube.com/watch?v=UXpE2vQsJhY) shows an earlier version, before the Rive avatar and stage rework.

## Support

If you enjoy the app or want to support its development, [buy me some tokens on Ko-fi](https://ko-fi.com/yofardev). Bug reports and contributions are welcome through [GitHub issues](https://github.com/YofarDev/yofardev_ai/issues) and pull requests.

## License

[MIT](LICENSE).
