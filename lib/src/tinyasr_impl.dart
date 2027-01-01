/// High-level Dart API over the TinyASR FFI bindings.
///
/// Provides model loading, streaming transcription, file transcription, and
/// spoken-language identification with proper resource management.
///
/// Typical usage:
/// ```dart
/// final tiny = TinyAsr();
/// final holder = await tiny.loadModel('en.tzf', 'silero_vad.onnx');
/// final stream = tiny.transcribeStream(models: holder, language: 'en');
/// await for (final event in stream) { print(event); }
/// holder.dispose();
/// ```
library tinyasr_offline.impl;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../tinyasr_offline.dart';
import 'tinyasr_models.dart';
import 'tinyasr_ffi.dart';

/// High-level controller for TinyASR transcription.
class TinyAsr {
  TinyAsr() : _bindings = TinyAsrBindings();

  final TinyAsrBindings _bindings;

  bool _disposed = false;

  /// Load a TinyASR model bundle from file paths.
  ///
  /// [asrPath] — path to the quantized ASR model (`.tzf`, int4, uncompressed).
  /// [vadPath] — path to the Silero VAD model (`silero_vad.onnx`, v5 or v6).
  ///
  /// Returns a [NativeModelsHolder] that keeps the native model alive.
  /// Call `dispose()` on the holder when done.
  Future<NativeModelsHolder> loadModel({
    required String asrPath,
    required String vadPath,
  }) async {
    if (_disposed) throw TinyAsrException('TinyAsr instance already disposed');

    final errBuf = _bindings.allocErr();
    try {
      final m = _bindings.loadFile(asrPath, vadPath, errBuf, 512);
      if (m.address == 0) {
        final reason = errBuf.cast<Utf8>().toDartString();
        throw TinyAsrException('Failed to load model: $reason');
      }

      final langCount = _bindings.langCount(m);
      final languages = <String>[];
      for (var i = 0; i < langCount; i++) {
        final code = _bindings.lang(m, i);
        if (code != null) languages.add(code);
      }

      final chunkMs = _bindings.chunkMs(m);
      return NativeModelsHolder(m, _bindings,
          languages: languages, chunkMs: chunkMs);
    } finally {
      _bindings.freeErrBuffers();
    }
  }

  /// Load a TinyASR model bundle from Flutter asset bundle bytes.
  ///
  /// Use this to ship models inside your Flutter app's `assets/` folder.
  Future<NativeModelsHolder> loadModelFromAssets({
    required String asrAsset,
    required String vadAsset,
  }) async {
    final asrBytes = (await rootBundle.load(asrAsset))
        .buffer
        .asUint8List();
    final vadBytes = (await rootBundle.load(vadAsset))
        .buffer
        .asUint8List();

    final errBuf = _bindings.allocErr();
    try {
      final m = _bindings.load(asrBytes, vadBytes, errBuf, 512);
      if (m.address == 0) {
        final reason = errBuf.cast<Utf8>().toDartString();
        throw TinyAsrException('Failed to load model from assets: $reason');
      }

      final langCount = _bindings.langCount(m);
      final languages = <String>[];
      for (var i = 0; i < langCount; i++) {
        final code = _bindings.lang(m, i);
        if (code != null) languages.add(code);
      }

      final chunkMs = _bindings.chunkMs(m);
      return NativeModelsHolder(m, _bindings,
          languages: languages, chunkMs: chunkMs);
    } finally {
      _bindings.freeErrBuffers();
    }
  }

  /// Stream-transcribe live audio.
  ///
  /// [models] — loaded model bundle ([NativeModelsHolder]).
  /// [language] — single language code (must be in [models.languages]).
  /// [audio] — stream of List<double> chunks at 16 kHz mono.
  /// [beam] — beam width (0 = default 4, 1 = greedy).
  /// [lowCpu] — pass 1 for low-CPU mode.
  ///
  /// Yields [TinyAsrEvent] objects: 'partial' (live), 'commit' (final words),
  /// 'replace' (full-context re-pass), 'eou' (end-of-turn).
  Stream<TinyAsrEvent> transcribeStream({
    required NativeModelsHolder models,
    required String language,
    required Stream<List<double>> audio,
    int beam = 0,
    int lowCpu = 0,
  }) async* {
    if (_disposed) throw TinyAsrException('TinyAsr instance already disposed');

    final errBuf = _bindings.allocErr();
    final session = _bindings.sessionNew(
        models.ptr, language, beam, lowCpu, errBuf, 512);
    if (session.address == 0) {
      final reason = errBuf.cast<Utf8>().toDartString();
      _bindings.freeErrBuffers();
      throw TinyAsrException('Failed to create session: $reason');
    }
    _bindings.freeErrBuffers();

    try {
      await for (final pcm in audio) {
        final json = _pushAudio(session, pcm);
        if (json != null) {
          yield* Stream.fromIterable(_parseEvents(json));
        }
      }

      final finishJson = _bindings.sessionFinish(session);
      if (finishJson != null) {
        yield* Stream.fromIterable(_parseEvents(finishJson));
      }
    } finally {
      _bindings.sessionFree(session);
    }
  }

  /// Transcribe a complete audio buffer in one go.
  ///
  /// [models] — loaded model bundle ([NativeModelsHolder]).
  /// [language] — single language code.
  /// [audio] — complete PCM float samples at 16 kHz mono.
  /// [beam] — beam width (0 = default 4).
  ///
  /// Returns [TinyAsrFileResult] with all committed words and the full transcript.
  Future<TinyAsrFileResult> transcribeFile({
    required NativeModelsHolder models,
    required String language,
    required List<double> audio,
    int beam = 0,
  }) async {
    if (_disposed) throw TinyAsrException('TinyAsr instance already disposed');

    final errBuf = _bindings.allocErr();
    final file = _bindings.fileNew(models.ptr, language, beam, errBuf, 512);
    if (file.address == 0) {
      final reason = errBuf.cast<Utf8>().toDartString();
      _bindings.freeErrBuffers();
      throw TinyAsrException('Failed to create file transcription: $reason');
    }
    _bindings.freeErrBuffers();

    final events = <TinyAsrEvent>[];
    try {
      const chunkSize = 16000; // 1 second at 16 kHz
      for (var i = 0; i < audio.length; i += chunkSize) {
        final end = (i + chunkSize < audio.length) ? i + chunkSize : audio.length;
        _pushAudioFile(file, audio.sublist(i, end));
      }

      _bindings.fileFinish(file);

      String? piece;
      while ((piece = _bindings.fileNext(file)) != null) {
        try {
          final decoded = jsonDecode(piece!);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is Map) {
                events.add(
                    TinyAsrEvent.fromJson(item.cast<String, dynamic>()));
              }
            }
          } else if (decoded is Map) {
            events.add(TinyAsrEvent.fromJson(decoded.cast<String, dynamic>()));
          }
        } on FormatException {
          // Ignore malformed pieces.
        }
      }

      final lang = _bindings.fileLang(file) ?? language;
      return TinyAsrFileResult.fromEvents(lang, events,
          progress: _bindings.fileProgress(file),
          positionSeconds: _bindings.filePosition(file));
    } finally {
      _bindings.fileFree(file);
    }
  }

  /// Detect the spoken language in audio using tinylid.
  ///
  /// [lid] — loaded tinylid model pointer ([NativeLidHolder]).
  /// [audio] — PCM float samples at 16 kHz mono (first 30 s used).
  /// [candidates] — language codes the host can use. Empty = all known.
  Future<TinyAsrLanguageResult> detectLanguage({
    required NativeLidHolder lid,
    required List<double> audio,
    List<String>? candidates,
  }) async {
    if (_disposed) throw TinyAsrException('TinyAsr instance already disposed');

    final candStr = (candidates?.isNotEmpty == true)
        ? candidates!.join(',')
        : '';
    final langOut = calloc<Uint8>(32);
    final pOut = calloc<Float>(1);
    try {
      final nSamples = audio.length;
      final result = _bindings.lidDetect(
          lid.ptr, audio, nSamples, candStr, langOut.cast<Utf8>(), 32, pOut);

      if (result == -1) {
        throw TinyAsrException(
            'Language detection failed (invalid arguments)');
      }
      if (result == 0) {
        return TinyAsrLanguageResult(
          language: '',
          probability: 0.0,
          hasSpeech: false,
        );
      }

      final detected = langOut.cast<Utf8>().toDartString();
      return TinyAsrLanguageResult(
        language: detected,
        probability: pOut.value,
        hasSpeech: detected.isNotEmpty,
      );
    } finally {
      calloc.free(langOut);
      calloc.free(pOut);
    }
  }

  /// Load a tinylid language-ID model from bytes.
  ///
  /// [modelBytes] — raw bytes of the tinylid.bin model file.
  /// [vadBytes] — optional Silero VAD bytes for speech-only detection.
  Future<NativeLidHolder> loadLidModel({
    required List<int> modelBytes,
    List<int>? vadBytes,
  }) async {
    if (_disposed) throw TinyAsrException('TinyAsr instance already disposed');

    final lid = _bindings.lidLoad(modelBytes);
    if (lid.address == 0) {
      throw TinyAsrException('Failed to load tinylid model');
    }

    if (vadBytes != null && vadBytes.isNotEmpty) {
      final rc = _bindings.lidSetVad(lid, vadBytes);
      if (rc != 0) {
        _bindings.lidFree(lid);
        throw TinyAsrException('Failed to set VAD for tinylid (rc=$rc)');
      }
    }

    return NativeLidHolder(lid, _bindings);
  }

  /// Dispose all native resources held by this TinyAsr instance.
  void dispose() {
    _disposed = true;
    _bindings.freeErrBuffers();
  }

  // ---- Private helpers ----

  Iterable<TinyAsrEvent> _parseEvents(String json) {
    try {
      final decoded = jsonDecode(json);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => TinyAsrEvent.fromJson(e.cast<String, dynamic>()));
      }
      if (decoded is Map) {
        return [TinyAsrEvent.fromJson(decoded.cast<String, dynamic>())];
      }
    } on FormatException {
      // Ignore unparseable JSON.
    }
    return const [];
  }

  String? _pushAudio(Pointer<Void> session, List<double> pcm) {
    return _bindings.sessionPush(session, pcm, pcm.length);
  }

  void _pushAudioFile(Pointer<Void> file, List<double> pcm) {
    _bindings.filePush(file, pcm, pcm.length);
  }
}

/// Holds a native TinyASR model pointer so it stays alive across calls.
class NativeModelsHolder {
  final Pointer<Void> ptr;
  final TinyAsrBindings _bindings;

  /// Language codes this model supports, in order.
  final List<String> languages;

  /// Chunk size in milliseconds the model expects.
  final int chunkMs;

  NativeModelsHolder(this.ptr, this._bindings,
      {required this.languages, required this.chunkMs});

  /// Number of languages this model supports.
  int get langCount => languages.length;

  /// Set the number of threads for inference (performance tuning).
  void setThreads(int threads) => _bindings.setThreads(ptr, threads);

  void dispose() {
    if (ptr.address != 0) {
      _bindings.free(ptr);
    }
  }
}

/// Holds a native tinylid model pointer.
class NativeLidHolder {
  final Pointer<Void> ptr;
  final TinyAsrBindings _bindings;

  /// Number of output language classes.
  int get numLanguages => _bindings.lidNumLanguages(ptr);

  /// Language codes, in order.
  List<String> get languages {
    final result = <String>[];
    for (var i = 0; i < numLanguages; i++) {
      final code = _bindings.lidLanguage(ptr, i);
      if (code != null) result.add(code);
    }
    return result;
  }

  NativeLidHolder(this.ptr, this._bindings);

  void dispose() {
    if (ptr.address != 0) {
      _bindings.lidFree(ptr);
    }
  }
}

/// Resolves where to look for bundled model files on the current platform.
class TinyAsrAssetResolver {
  /// Returns the directory where bundled native libs and models can be found.
  static Future<String> get bundleDir async {
    if (Platform.isAndroid) {
      final dir = await getApplicationDocumentsDirectory();
      return dir.path;
    }
    if (Platform.isIOS || Platform.isMacOS) {
      final dir = await getApplicationSupportDirectory();
      return dir.path;
    }
    return Directory.current.path;
  }

  /// Full path to a model file inside the bundle directory.
  static Future<String> modelPath(String filename) async {
    final dir = await bundleDir;
    return p.join(dir, filename);
  }
}
