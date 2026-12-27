# Yofardev AI

[![CI](https://github.com/YofarDev/yofardev_ai/actions/workflows/ci.yml/badge.svg)](https://github.com/YofarDev/yofardev_ai/actions/workflows/ci.yml)

An open-source Flutter app that gives an AI assistant a voice, an animated avatar, and places to live in. Type a message or use speech input on supported platforms; the assistant streams its reply, speaks it aloud, and acts along with the conversation.

[Android releases](https://github.com/YofarDev/yofardev_ai/releases) · [Web demo](https://yofardev-ai.web.app) (limited features) · [Buy me some tokens on Ko-fi](https://ko-fi.com/yofardev)

Bring your own LLM: connect a cloud or local server through an OpenAI-compatible API. The voice runs on-device; the language model runs wherever your configured endpoint lives.

## A look at the app

[![Watch the two-minute film: "Somebody lives in this app."](film/stage/poster.jpg)](film/stage/yofardev-ai-film.mp4)

*Two minutes, with sound. Every shot of the app is the real app, recorded live; the replies are scripted ([how it was made](film/stage/README.md)).*

The stage is drawn in a retro anime style: painted places, one character, and light that falls on them from the scene around.

<p align="center">
  <img src="screenshots/living-room.jpg" width="19%" alt="The avatar waves hello in a living room at night, a cat asleep behind" />
  <img src="screenshots/campfire.jpg" width="19%" alt="A campfire at night, with an owl on a branch" />
  <img src="screenshots/library.jpg" width="19%" alt="A library on a rainy evening, with a grandfather clock and a lamp" />
  <img src="screenshots/cafe.jpg" width="19%" alt="A café with rain on the window; the avatar gives the weather" />
  <img src="screenshots/mountain-hut.jpg" width="19%" alt="A mountain hut under the snow; the avatar looks sad and cold" />
</p>
<p align="center">
  <img src="screenshots/train.jpg" width="19%" alt="A train compartment, its curtains closing" />
  <img src="screenshots/beach.jpg" width="19%" alt="A beach, with a gull taking off" />
  <img src="screenshots/forest.jpg" width="19%" alt="A sunlit forest with a squirrel on a branch" />
  <img src="screenshots/ship.jpg" width="19%" alt="A cabin in space, with the Singularity costume" />
  <img src="screenshots/greenhouse.jpg" width="19%" alt="A greenhouse full of plants" />
</p>

Frames of the app running on macOS, with scripted replies.

## Features

### A character and a living stage

- **Animated Rive avatar:** breathing, blinking, head movement, a wave, moods that show on the face and speech-driven lip sync, lit by the place they are in.
- **Ten places:** campfire, living room, mountain hut, train compartment, library, café, beach, forest cabin, spaceship and greenhouse.
- **Things to touch:** stir the embers, switch the lamp off and watch the light change on the avatar, close the train curtains. The owl, the cat and other residents react, and each place has its own ambient sound.
- **Costumes:** Batman, RoboCop and the Singularity, each with its own movement and voice.
- **Personas** that influence the assistant's replies.

### Conversation and voice

- **Streaming replies and queued speech**, with a stop control to interrupt the assistant.
- **On-device Phonon TTS** for French and English (Trevor in English, Marius in French): the model is bundled in the app, so speech works offline with nothing to download.
- **Text or microphone input** on supported platforms, plus image attachments when the selected model supports vision.
- **Live speech captions**, local chat history, generated chat titles, and editable memory carried between conversations.
- **Multiple LLM configurations**, with task-specific choices for the assistant (which also runs the tools), title generation, and memory extraction.
- **French and English UI**, glass surfaces tinted by the current place, screen-reader actions, and reduced-motion support.

### Tools

The assistant can look up weather, search the web, read web pages, retrieve popular news, calculate, count characters, set alarms where supported, and change its costume or place. Tool availability depends on the platform, configured services, and model support for function calling.

## Get started

Install an Android APK from [Releases](https://github.com/YofarDev/yofardev_ai/releases), or build from source below. No API keys are bundled.

1. Open the stage's **More menu → Settings**.
2. In **Task LLM Configuration**, add an LLM configuration with your provider's base URL, model name, and API key (if required), then select it for the assistant. Use an OpenAI-compatible endpoint that supports streaming chat completions and JSON responses; use a model with tool support for function calling, or turn **Use tools** off in its configuration (small local models often call them for no reason).
3. Check the voice status in Settings. The bundled Phonon model is installed and loaded in the background on first launch; once ready, speech generation works offline. LLM replies still need access to your chosen server.
4. Optionally open **Function Calling**, enter credentials for the services you want, and enable them:

   | Service | Configuration |
   | --- | --- |
   | [OpenWeather](https://openweathermap.org/api) | API key for weather |
   | [New York Times](https://developer.nytimes.com/) | API key for popular news |
   | [Google Custom Search](https://developers.google.com/custom-search/v1/overview) | API key and search engine ID for web search |

5. Return to the stage and send a message. The More menu also contains the place picker (**Scenes**) and caption toggle.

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

The bundled `.riv` files are ready to use. The stage is built from painted layers: see the [stage source guide](rive/ghibli/README.md) (`rive/ghibli/build.sh`, requires `uv` and `myotion`) and the [asset contract](rive/CONTRACT.md). The animated UI controls have their own `.riv` file, described in the [Rive source guide](rive/README.md).

## Platforms and limitations

| Platform | Status |
| --- | --- |
| Android | Primary target for the full experience. |
| macOS | Used for development and integration captures. Text chat, Rive, and Phonon are exercised; microphone input is disabled. |
| iOS | Project files are present; not validated end to end. |
| Windows / Linux | Build targets are present; not validated end to end. |
| Web | Limited demo; native voice and other platform-dependent features are not equivalent to the mobile app. |

Model support for structured replies, tools, and images varies by provider. Tool results also depend on external APIs and their availability. French and English are the app's spoken languages; other languages stay text-only.

## Development

The app uses feature-based Clean Architecture under `lib/features/`, with shared services and design components in `lib/core/`. Flutter BLoC/Cubit handles state, Freezed handles models, `Result<T>` represents failures, get_it provides dependencies, and go_router handles navigation. Rive draws the stage (the place and the avatar, in one file) and the animated UI controls; the stage's behaviour is plain Dart.

Before finishing a change:

```bash
./scripts/fverify.sh --fix
```

The local quality gate checks formatting, analyzes the app, and runs tests, including the architecture rules. [CI](.github/workflows/ci.yml) runs the same gate on every push and pull request. See [docs/](docs/README.md) for how the avatar, the voice and the Rive pipeline work, [AGENTS.md](AGENTS.md) for project conventions, and [scripts/README.md](scripts/README.md) for scaffolding, localization, and asset tools.

## Earlier versions

The avatar and places used to be vector art. The [first showcase film](https://github.com/YofarDev/yofardev_ai/blob/780014d2/film/yofardev-ai-film.mp4) shows that version ([how it was made](https://github.com/YofarDev/yofardev_ai/blob/780014d2/film/README.md)), and the [original YouTube demo](https://www.youtube.com/watch?v=UXpE2vQsJhY) an even earlier one.

## Support

If you enjoy the app or want to support its development, [buy me some tokens on Ko-fi](https://ko-fi.com/yofardev). Bug reports and contributions are welcome through [GitHub issues](https://github.com/YofarDev/yofardev_ai/issues) and pull requests.

## License

[MIT](LICENSE).
