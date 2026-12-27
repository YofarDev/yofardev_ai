# Yofardev AI: showcase film

A two-minute film of the app, 1920×1080 at 60 fps. Every shot of the app is the real app, recorded
live from its macOS window. The voice is its own on-device voice and the touch sounds are its own.
The replies and the weather are scripted, so that a take can be shot again.

`PLAN.md` holds the story, the shot list and the lines. `yofardev-ai-film.mp4` is the web copy and
`poster.jpg` its picture in the main README; the master, the captures and the generated music stay out of git.

## Rebuild it

The build uses the `app-showcase-film` skill (`S=~/.claude/skills/app-showcase-film`).
Install the voice weights first (`./scripts/fphonon.sh`, see `docs/voice.md`).

```bash
$S/pipeline/build.sh --film film/stage doctor     # dependencies
$S/capture/macos.sh --film film/stage lamp        # one take, by run name
$S/pipeline/build.sh --film film/stage stills     # one frame per section
$S/pipeline/build.sh --film film/stage preview    # half size, with sound
$S/pipeline/build.sh --film film/stage            # the film and its checks
```

The runs are in `integration_test/film_capture_test.dart`. The takes need a free 1920×1080 display.

## The edit

- `video/src/plans.ts`: the cuts. Each one hangs on an event logged by the harness.
- `video/src/sections.ts`: the sections, rounded to whole bars. The score follows them.
- `video/src/audio.ts`: which take's sound plays where, and the added hits.
- `video/src/scenes/`: the pictures. `Hood.tsx` pulls apart the living room's own painted layers,
  copied from `rive/ghibli/rig/assets/`.
