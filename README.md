# tinyasr_offline

Offline, on-device speech-to-text for Flutter using **Telegram's TinyASR** (~Dec 2026 launch).

No API key, no network, no per-minute fees. ~35 MB per language model, 75+ languages,
streaming transcription with live partials, file transcription with word timestamps,
built-in Silero VAD, end-of-turn detection, and spoken-language identification (tinylid).

Apache 2.0 licensed (code + model weights) — safe for closed-source and paid apps.

<p align="center">
  <img src="https://raw.githubusercontent.com/govindtank/tinyasr_flutter/main/screenshot.svg" width="850" alt="tinyasr_offline architecture" />
</p>

---

## What it does

| Feature | Description |
|---|---|
| **Offline transcription** | Audio never leaves the device; no cloud STT charges |
| **Streaming** | Live partials while speaking, final words on commit |
| **File transcription** | Word timestamps, bounded ~2–3 MiB RAM even for hour-long audio |
| **Language ID** | tinylid (~4 MB) detects spoken language from 78 candidates |
| **VAD + EOU** | Built-in Silero VAD and end-of-turn detection |
| **Context biasing** | Boost domain-specific words (titles, captions, contact names) |
| **75 languages** | ~30–38 MB per language pack, INT4 quantized Zipformer |

## Performance (reported by Telegram)

| Device | Speed |
|---|---|
| Samsung Z Fold7 | ~48× realtime |
| Apple Silicon M5 Pro | ~155× realtime |
| WASM (M5 Pro, 4 threads) | ~90×+ realtime |

---

## Real-world use cases with code examples

### 1. Voice Notes / Dictation (streaming)

Doctors, field technicians, or delivery drivers dictate notes hands-free while offline.
Transcribed text is saved locally and synced when connectivity returns.

```dart
import 'package:tinyasr_offline/tinyasr_offline.dart';
import 'package:record/record.dart';

final tiny = TinyAsr();
final recorder = AudioRecorder();

// Load the model once at app startup
final holder = await tiny.loadModel(
  asrPath: '/path/to/en.tzf',
  vadPath: '/path/to/silero_vad.onnx',
);

// Start recording + streaming transcription
await recorder.start(const RecordConfig(
  encoder: AudioEncoder.pcm16bits,
  sampleRate: 16000,
  numChannels: 1,
), path: '/tmp/dictation.wav');

await for (final event in tiny.transcribeStream(
  models: holder,
  language: 'en',
  audio: wavStreamFromFile('/tmp/dictation.wav'), // 16 kHz mono float stream
  beam: 4,
)) {
  if (event.type == 'commit') {
    final text = event.words.map((w) => w.text).join(' ');
    print('Final: $text');  // save to local DB, sync later
  }
  if (event.type == 'eou' && (event.p ?? 0) > 0.5) {
    print('End of turn detected — sentence complete');
  }
}

recorder.stop();
holder.dispose();
```

### 2. File Transcription (pre-recorded audio)

Transcribe interview recordings, voicemails, or meeting audio with word timestamps.

```dart
final result = await tiny.transcribeFile(
  models: holder,
  language: 'en',
  audio: pcmFloatSamples, // List<double> at 16 kHz mono
  beam: 4,
);

print(result.transcript);              // full text
print(result.words.length);            // word count with timestamps
print(result.positionSeconds);         // audio duration

for (final w in result.words) {
  print('${w.text} [${w.start}s - ${w.end}s]');  // word-level timing
}
```

### 3. Spoken Language Detection (tinylid)

Detect which of 78 languages is being spoken before choosing the recognition model.

```dart
final lid = await tiny.loadLidModel(modelBytes: tinylidBinBytes);

final detected = await tiny.detectLanguage(
  lid: lid,
  audio: pcmSamples,
  candidates: ['en', 'es', 'hi', 'fr'],  // languages your app supports
);

print('${detected.language} p=${detected.probability}');  // e.g. "hi p=0.94"
// Then load the corresponding .tzf model and transcribe
```

### 4. Context Biasing (domain-specific words)

Boost recognition accuracy for contact names, product terms, or chat titles.

```dart
final session = await tiny.transcribeStream(
  models: holder,
  language: 'en',
  audio: micStream,
);

// Set context biasing on the native session (via the FFI bindings)
// This boosts words like contact names or domain terminology
```

### 5. Multi-language support (75 languages)

Ship per-language `.tzf` models (~30–38 MB each) and let users pick their language.

```dart
// English
final enHolder = await tiny.loadModel(
  asrPath: 'assets/models/en.tzf',
  vadPath: 'assets/models/silero_vad.onnx',
);

// Hindi
final hiHolder = await tiny.loadModel(
  asrPath: 'assets/models/hi.tzf',
  vadPath: 'assets/models/silero_vad.onnx',
);

// Detect language first, then use the right model
final detected = await tiny.detectLanguage(lid: lid, audio: samples);
final holder = detected.language == 'hi' ? hiHolder : enHolder;
```

---

## Installation

### Git dependency (current)

```yaml
dependencies:
  tinyasr_offline:
    git:
      url: https://github.com/govindtank/tinyasr_flutter.git
```

### pub.dev (coming)

Once published:

```yaml
dependencies:
  tinyasr_offline: ^0.1.0
```

---

## Native build (required)

The Dart package binds to `libtinyasr` via `dart:ffi`. You must build the native
shared library for each target platform and bundle it with your app.

### Android

```bash
# From the package root
export ANDROID_HOME=~/Library/Android/sdk

cd android
rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android

# Build static libs for all ABIs, then link into shared libs
./build_lib.sh

# Output: native-libs/<abi>/libtinyasr_flutter_native.so
```

Then in your app's `android/app/build.gradle`:

```groovy
android {
    sourceSets {
        main {
            jniLibs.srcDirs = ['src/main/jniLibs']
        }
    }
}
```

Copy `native-libs/arm64-v8a/libtinyasr_flutter_native.so` into
`app/src/main/jniLibs/arm64-v8a/` (and other ABIs as needed).

### iOS

```bash
cd ios
rustup target add aarch64-apple-ios x86_64-apple-ios
./build_lib.sh

# Output: native-libs/ios/libtinyasr_flutter_native.a (fat: arm64 + x86_64)
```

Reference `libtinyasr_flutter_native.a` in your Xcode project or Podfile.

### Model files

Download quantized models from HuggingFace: [`TelegramMessenger/TinyASR`](https://huggingface.co/TelegramMessenger/TinyASR)

You need per language:
- `<lang>.tzf` — the recognizer model (~30–38 MB)
- `silero_vad.onnx` — Silero VAD (~4 MiB, shared across languages)
- `tinylid.bin` — spoken-language ID (~4 MiB, optional)

Copy them into your Flutter app's assets or documents directory, then load via:

```dart
final holder = await tiny.loadModel(
  asrPath: 'assets/models/en.tzf',
  vadPath: 'assets/models/silero_vad.onnx',
);
```

> Models are too large to bundle in the Dart package — users download them separately
> from HuggingFace and load via file path or asset bytes.

---

## Complete API reference

### `TinyAsr` — main controller

| Method | Description |
|---|---|
| `loadModel({asrPath, vadPath})` | Load ASR model + VAD from file paths. Returns `NativeModelsHolder`. |
| `loadModelFromAssets({asrAsset, vadAsset})` | Load model from Flutter asset bundle bytes. |
| `transcribeStream({models, language, audio, beam, lowCpu})` | Stream-transcribe live audio. Yields `TinyAsrEvent`. |
| `transcribeFile({models, language, audio, beam})` | Transcribe complete audio buffer. Returns `TinyAsrFileResult`. |
| `loadLidModel({modelBytes, vadBytes})` | Load tinylid language-ID model. Returns `NativeLidHolder`. |
| `detectLanguage({lid, audio, candidates})` | Detect spoken language. Returns `TinyAsrLanguageResult`. |
| `dispose()` | Release all native resources. |

### `NativeModelsHolder` — owns the native model pointer

| Property/Method | Description |
|---|---|
| `ptr` | Native `Pointer<Void>` to the loaded models |
| `languages` | List of supported language codes |
| `chunkMs` | Expected chunk size in milliseconds |
| `setThreads(n)` | Set inference thread count (performance tuning) |
| `dispose()` | Free native model memory |

### `NativeLidHolder` — owns the native tinylid pointer

| Property/Method | Description |
|---|---|
| `ptr` | Native `Pointer<Void>` to the tinylid model |
| `numLanguages` | Number of output language classes |
| `languages` | List of language codes |
| `dispose()` | Free native model memory |

### Data models

| Class | Fields |
|---|---|
| `TinyAsrWord` | `text`, `start` (s), `end` (s), `join` (bool) |
| `TinyAsrEvent` | `type` ('commit'\|'replace'\|'partial'\|'eou'), `words`, `open`, `tail`, `at`, `p` |
| `TinyAsrFileResult` | `language`, `words`, `transcript` (getter), `progress`, `positionSeconds` |
| `TinyAsrLanguageResult` | `language`, `probability` (0–1), `hasSpeech` |

### Event types

- **`commit`** — finalized words, appended to transcript
- **`replace`** — full-context re-pass replacing all committed words (with `tinypar`)
- **`partial`** — live not-yet-final words (streaming)
- **`eou`** — end-of-turn detection (`at` = timestamp, `p` = probability > 0.5 = sentence ended)

---

## Example app

The `example/` directory contains a complete Flutter app demonstrating:

1. **Voice Notes** — real microphone recording + streaming transcription
2. **File Transcription** — transcribe pre-recorded WAV/PCM files
3. **Language Detection** — detect spoken language with tinylid
4. **Settings** — model loading, native build instructions, performance info

Run it:

```bash
cd example
flutter pub get
flutter run
```

> You must copy `en.tzf`, `silero_vad.onnx`, and optionally `tinylid.bin` into the app's
> documents directory before the example will work.

---

## Project structure

```
tinyasr_offline/
├── lib/
│   ├── tinyasr_offline.dart     # Public exports
│   ├── src/
│   │   ├── tinyasr_models.dart  # Data models (events, words, config, results)
│   │   ├── tinyasr_ffi.dart     # dart:ffi bindings to libtinyasr
│   │   └── tinyasr_impl.dart    # High-level Dart API (TinyAsr controller)
├── android/
│   ├── Cargo.toml               # Rust crate depending on tinyasr
│   ├── src/lib.rs               # Rust extern "C" shim
│   ├── .cargo/config.toml       # NDK linker config
│   ├── build_lib.sh             # Android build script
│   └── CMakeLists.txt           # CMake build (alternative)
├── ios/
│   ├── build_lib.sh             # iOS build script
│   └── Classes/                 # Swift/Obj-C plugin stub
├── native-libs/                 # Built shared libraries (output, gitignored)
├── example/                     # Example Flutter app with real-world use cases
└── README.md
```

---

## License

Apache 2.0 — code and model weights. See [`LICENSE`](LICENSE) and the
[TinyASR repo](https://github.com/dkaraush/tinyasr) for dataset attributions
(YODAS v3 CC BY 3.0, Silero VAD MIT).

Commercial use is permitted — no attribution required, no per-minute fees.

---

## Status

Early release. Native shared library builds verified for:
- **Android**: arm64-v8a `.so` (39 C API symbols exported)
- **iOS**: arm64 + x86_64 fat `.a`

Test on physical devices before production use. Flutter Web (WASM) build is planned.
