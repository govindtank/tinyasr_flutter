# tinyasr_flutter

Offline, on-device speech-to-text for Flutter using **Telegram's TinyASR** (~Dec 2026 launch).

No API key, no network, no per-minute fees. ~35 MB per language model, 75+ languages,
streaming transcription with live partials, file transcription with word timestamps,
built-in Silero VAD, end-of-turn detection, and spoken-language identification (tinylid).

Apache 2.0 licensed (code + model weights) — safe for closed-source and paid apps.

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

## Real-world use cases

- **Field service / workforce**: voice notes transcribed offline in dead zones, synced when online
- **Healthcare**: doctor-patient dictation where audio must stay on-device (HIPAA-friendly)
- **Logistics**: drivers speak delivery exceptions hands-free; text dispatched on reconnect
- **EdTech**: pronunciation practice on low-end phones without data plans
- **Retail/restaurant**: floor staff log exceptions to ticket systems without cloud STT fees
- **Accessibility**: live voice-to-text for deaf/hard-of-hearing users without network
- **Journalism**: interview recordings transcribed on-device before upload

## Installation

Add to your `pubspec.yaml`:

```yaml
dependencies:
  tinyasr_flutter:
    git:
      url: https://github.com/govindtank/tinyasr_flutter.git
```

Or use a pub.dev release once published.

## Native build (required)

The Dart package binds to `libtinyasr` via `dart:ffi`. You must build the native shared library
for each target platform and bundle it with your app.

### Android

```bash
# From the package root
export ANDROID_HOME=~/Library/Android/sdk

cd android
rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android

# Build static libs for all ABIs, then link into shared libs
./build_lib.sh

# Output: native-libs/<abi>/libtinyasr_flutter_native.so
# Copy into your app: app/src/main/jniLibs/<abi>/libtinyasr_flutter_native.so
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

Place `libtinyasr_flutter_native.so` under `src/main/jniLibs/arm64-v8a/` (and other ABIs).

### iOS

```bash
cd ios
rustup target add aarch64-apple-ios x86_64-apple-ios
./build_lib.sh
# Output: native-libs/ios/libtinyasr_flutter_native.a
# Reference in your Podfile or Xcode project
```

### Model files

Download quantized models from HuggingFace: [`TelegramMessenger/TinyASR`](https://huggingface.co/TelegramMessenger/TinyASR)

You need per language:
- `<lang>.tzf` — the recognizer model (~30–38 MB)
- `silero_vad.onnx` — Silero VAD (~4 MiB)
- `tinylid.bin` — spoken-language ID (~4 MiB, optional)

Copy them into your Flutter app's assets or bundle directory, then load via:

```dart
final holder = await tiny.loadModel(
  asrPath: 'assets/models/en.tzf',
  vadPath: 'assets/models/silero_vad.onnx',
);
```

## Usage

```dart
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

final tiny = TinyAsr();

// 1. Load model
final holder = await tiny.loadModel(
  asrPath: '/path/to/en.tzf',
  vadPath: '/path/to/silero_vad.onnx',
);

// 2. Stream-transcribe live audio
final stream = tiny.transcribeStream(
  models: holder,
  language: 'en',
  audio: microphoneStream, // Stream<List<double>> at 16 kHz mono
);

await for (final event in stream) {
  if (event.type == 'commit') {
    print('Final: ${event.words.map((w) => w.text).join(' ')}');
  }
}

// 3. Transcribe a complete file
final result = await tiny.transcribeFile(
  models: holder,
  language: 'en',
  audio: pcmFloatSamples, // List<double> at 16 kHz mono
);
print(result.transcript);

// 4. Detect spoken language
final lid = await tiny.loadLidModel(modelBytes: tinylidBinBytes);
final detected = await tiny.detectLanguage(lid: lid, audio: pcmSamples);
print('${detected.language} p=${detected.probability}');

// 5. Clean up
holder.dispose();
lid.dispose();
tiny.dispose();
```

## Project structure

```
tinyasr_flutter/
├── lib/
│   ├── tinyasr_flutter.dart     # Public exports
│   ├── src/
│   │   ├── tinyasr_models.dart  # Data models (events, words, config, results)
│   │   ├── tinyasr_ffi.dart     # dart:ffi bindings to libtinyasr
│   │   └── tinyasr_impl.dart    # High-level Dart API (TinyAsr controller)
├── android/
│   ├── Cargo.toml               # Rust crate depending on tinyasr
│   ├── src/lib.rs               # Rust extern "C" shim (no re-exports)
│   ├── .cargo/config.toml       # NDK linker config
│   ├── build_lib.sh             # Build script for Android shared libs
│   ├── CMakeLists.txt           # CMake build (alternative)
│   └── native-libs/<abi>/       # Built .so files (output)
├── ios/
│   ├── build_lib.sh             # Build script for iOS static lib
│   └── Classes/                 # Swift/Obj-C plugin stub
├── native-libs/                 # Built shared libraries (output)
├── example/                     # Example Flutter app
└── README.md
```

## License

Apache 2.0 — code and model weights. See [`LICENSE`](LICENSE) and the
[TinyASR repo](https://github.com/dkaraush/tinyasr) for dataset attributions
(YODAS v3 CC BY 3.0, Silero VAD MIT).

## Status

Early release. The native shared library builds for Android arm64-v8a (verified).
iOS, x86_64 Android, and Flutter Web (WASM) builds are next. Test on physical devices
before production use.
