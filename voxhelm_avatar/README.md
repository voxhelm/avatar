# voxhelm_avatar

SVG talking avatar widget for Flutter with viseme-driven lip-sync and idle blink animation.

## Quick Start

```dart
import 'package:voxhelm_avatar/voxhelm_avatar.dart';

// 1. Load SVG viseme set (15 frames per character)
final visemeSet = await VisemeSet.fromAssetBundle(context, 'assets/heads/young_woman');
// Or from API: VisemeSet.fromUrl('http://localhost:7432/api/head/young_woman/svgs')
// Or from map: VisemeSet.fromMap({'sil': '<svg>...</svg>', 'PP': '<svg>...</svg>', ...})

// 2. Create controllers
final visemeCtrl = VisemeController();
final blinkCtrl = BlinkController()..start();

// 3. Set a timeline (from your audio pipeline)
visemeCtrl.setTimeline(PhonemeTimeline.fromJson(timelineData));

// 4. Build the widget
VoxhelmAvatar(
  visemeSet: visemeSet,
  controller: visemeCtrl,
  blinkController: blinkCtrl,
  size: 200,
  borderRadius: BorderRadius.circular(16),
)

// 5. Drive from audio position (call this each frame)
visemeCtrl.tick(audioPlayer.position.inMilliseconds / 1000.0);
```

## Architecture

The package has no audio dependency. Your app owns audio playback and feeds
the current position to `VisemeController.tick()`.

```
Your App                          voxhelm_avatar
┌─────────────────┐              ┌──────────────────────┐
│ Audio Player     │──position──▶│ VisemeController      │
│ WebSocket stream │──events───▶│   .tick(seconds)      │
│                  │             │   .bindStream(stream) │
└─────────────────┘              │   .currentViseme ─────┼──▶ VoxhelmAvatar
                                 ├──────────────────────┤      (SVG switching
                                 │ BlinkController       │       + blink overlay)
                                 │   .start() / .stop()  │
                                 └──────────────────────┘
```

## API Reference

### Models

#### `PhonemeEvent`
A single viseme event in a timeline.

| Field | Type | Description |
|-------|------|-------------|
| `t` | `double` | Time in seconds from audio start |
| `viseme` | `String` | Viseme key (sil, PP, FF, TH, DD, kk, CH, SS, nn, RR, aa, E, I, O, U) |
| `phoneme` | `String?` | Raw ARPAbet phoneme (debug) |

#### `PhonemeTimeline`
A list of `PhonemeEvent`s with binary-search lookup.

```dart
final timeline = PhonemeTimeline.fromJson(jsonList);
String viseme = timeline.visemeAtTime(1.5); // → "aa"
```

Also supports legacy format: `PhonemeTimeline.fromLegacy(frames)` for
`{viseme, start_ms, end_ms}` format.

#### `VisemeSet`
15 SVG strings keyed by viseme name.

```dart
// From Flutter assets
final set = await VisemeSet.fromAssetBundle(context, 'assets/heads/young_woman');

// From Voxhelm server API
final set = await VisemeSet.fromUrl('http://localhost:7432/api/head/young_woman/svgs');

// From individual SVG files on a CDN
final set = await VisemeSet.fromBaseUrl('https://cdn.example.com/heads/young_woman');

// From raw map
final set = VisemeSet.fromMap({'sil': '<svg>...</svg>', ...});

set['aa']      // SVG string for the "aa" viseme
set.isComplete // true if all 15 visemes loaded
set.count      // number of loaded visemes
```

### Controllers

#### `VisemeController`
Drives viseme frame switching. Two modes:

**Timeline mode** (pre-built timeline, ticked by audio position):
```dart
final ctrl = VisemeController();
ctrl.setTimeline(timeline);

// In your audio callback:
ctrl.tick(audioPositionSeconds);
```

**Stream mode** (real-time events from WebSocket):
```dart
ctrl.bindStream(phonemeEventStream);
```

Read the current viseme: `ctrl.currentViseme` (String).
Listen for changes: `ctrl.addListener(callback)`.

#### `BlinkController`
Idle eye-blink animation. 200ms blink cycle on a random 4-9 second interval.

```dart
final blink = BlinkController()..start();
blink.eyeClosedness // 0.0 (open) to 1.0 (closed)
blink.stop();
```

### Widget

#### `VoxhelmAvatar`

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `visemeSet` | `VisemeSet` | required | SVG frames |
| `controller` | `VisemeController` | required | Viseme driver |
| `blinkController` | `BlinkController?` | null | Blink animation |
| `size` | `double` | 200 | Width and height |
| `borderRadius` | `BorderRadius?` | null | Clip radius |
| `backgroundColor` | `Color` | #1A1A1A | Background |
| `leftEyeCenter` | `Offset` | (210, 240) | Left eye in 512x512 SVG space |
| `rightEyeCenter` | `Offset` | (302, 240) | Right eye in 512x512 SVG space |
| `eyeRadiusX` | `double` | 30 | Eye horizontal radius |
| `eyeRadiusY` | `double` | 28 | Eye vertical radius (max when closed) |
| `eyelidColor` | `Color` | #F5C4A1 | Eyelid fill (match skin tone) |

## Timeline Format

The timeline JSON expected by `PhonemeTimeline.fromJson()`:

```json
[
  {"t": 0.000, "v": "sil", "ph": "SIL"},
  {"t": 0.050, "v": "E",   "ph": "HH"},
  {"t": 0.120, "v": "aa",  "ph": "AH"},
  {"t": 0.450, "v": "sil", "ph": "SIL"}
]
```

This is the exact format produced by the `voxhelm speak` CLI command and
the Voxhelm server's `POST /api/speak` endpoint.

## Generating Assets

Use the [Voxhelm CLI](../docs/cli_usage.md) to generate SVG heads and
audio timelines:

```bash
pip install -e .
voxhelm generate --preset young_woman
voxhelm speak --head young_woman --text "Hello world"
voxhelm validate --head young_woman
```

## Avatar creator

`package:voxhelm_avatar/avatar_creator.dart` is a drop-in flow for making a
talking avatar from a text description: the user describes a look, reviews a
generated portrait (or tries again), approves it, and waits about a minute
while the lip-sync frames are made. It has no Scaffold, no app bar and no
dependency on any app state, auth or server: colours and text come from the
ambient `Theme`, and all generation and storage go through a small interface
your app implements.



### Embed it

```dart
import 'package:voxhelm_avatar/avatar_creator.dart';

final draft = await Navigator.of(context).push<AvatarDraft>(MaterialPageRoute(
  builder: (context) => Scaffold(
    appBar: AppBar(title: const Text('Create avatar')),
    body: AvatarCreator(
      backend: MyAvatarBackend(api),          // your AvatarCreatorBackend
      currentAvatarUrl: profile.avatarUrl,    // optional, shown until a new one exists
      initialDescription: profile.avatarPrompt,
      onSaved: (d) => Navigator.of(context).pop(d),
      onCancel: () => Navigator.of(context).pop(),
    ),
  ),
));
if (draft?.avatarUrl != null) {
  // Store it / refresh your UI. draft.avatarUrl is the resting frame (sil.png);
  // the other frames sit beside it, so VisemeSet.fromCdnUrl(dirname) animates it.
}
```

| Parameter | Meaning |
| --- | --- |
| `backend` (required) | Your `AvatarCreatorBackend`. |
| `onSaved` (required) | Called once with the result (see below). |
| `onCancel` | Shows a Cancel button on the first step. |
| `initialDescription` | Pre-fills the description. |
| `currentAvatarUrl` | Shown until a new portrait exists. |
| `suggestions` | Example descriptions shown as chips (`[]` hides them). |
| `imageProviderBuilder` | Loads preview images; defaults to `AvatarImages.provider`, so a caching builder installed there is used here too. |
| `pollInterval` | How often a generating draft is polled (default 2 s). |
| `allowFinishInBackground` | Offer "Finish in background" while frames are made (default true). |

`onSaved` receives an `AvatarDraft` that is:

* `ready`: finished; `avatarUrl` is set.
* `generatingFrames`: the user chose "Finish in background"; the backend keeps going.
* `baseReady`: your backend's `finalizeDraft` chose to finish later (for example
  once the record that will own the avatar has been created).

### Implement the backend

```dart
abstract class AvatarCreatorBackend {
  Future<AvatarDraft> createDraft(String description); // start the base portrait
  Future<AvatarDraft> fetchDraft(String draftId);      // polled while generating
  Future<AvatarDraft> finalizeDraft(String draftId);   // user approved the base
}
```

Throw `AvatarCreatorException('message')` to show a message as is (rate limits,
"try a different description"); any other error shows a generic "check your
connection" message, and the user can always retry or go back: the flow has no
dead ends. Repeated poll failures and generations that never settle (5 minutes)
end with a message too.

`AvatarDraft.fromJson` reads the JSON shape `{draft_id, status, description,
progress, total, preview_url, avatar_url, error}` with status names
`generating_base`, `base_ready`, `generating_frames`, `ready`, `failed`, so an
HTTP backend is usually a few lines. The generation itself is the Python
pipeline in this repo (`voxhelm.core.photo_generator`: one text-to-image base,
then 16 identity-locked edits for the visemes, blink and brows-up frames);
run it in a worker and serve the PNGs from any static host.

### Custom UI

`AvatarCreatorController` is the same flow without widgets (`generate`,
`approve`, `startOver`, `stopPolling`, and `phase` / `draft` / `error` /
`busy` to listen to) if you want a different layout.

### Example and tests

`example/lib/creator_main.dart` is a runnable demo with an in-memory backend
(`cd example && flutter run -t lib/creator_main.dart`). Tests:
`test/creator/` (controller and widget) and `example/test/creator_demo_test.dart`.
