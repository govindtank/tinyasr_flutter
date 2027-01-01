/// FFI bindings to Telegram's TinyASR C API.
///
/// Mirrors `include/tinyasr.h` and `include/tinylid.h` from the tinyasr repo.
/// All opaque handles use `Pointer<Void>`. Callers manage lifetimes via
/// explicit dispose calls.
library tinyasr_offline.ffi;

// ignore_for_file: argument_type_not_assignable

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

class TinyAsrNative {
  static DynamicLibrary? _lib;
  static bool _loaded = false;

  static DynamicLibrary loadLibrary({String? path}) {
    if (_loaded && _lib != null) return _lib!;
    final libPath = path ?? _defaultLibraryPath();
    try {
      _lib = DynamicLibrary.open(libPath);
    } on Exception {
      _lib = DynamicLibrary.process();
    }
    _loaded = true;
    return _lib!;
  }

  static String _defaultLibraryPath() {
    final dir = Directory.current.path;
    if (Platform.isAndroid) {
      return '$dir/libtinyasr.so';
    }
    if (Platform.isIOS || Platform.isMacOS) {
      return '$dir/libtinyasr.dylib';
    }
    return '$dir/libtinyasr.${Platform.isWindows ? 'dll' : 'so'}';
  }
}

class _RawBindings {
  late final DynamicLibrary _lib;

  // ---- Models ----
  late final Uint32 Function() _version;
  late final Pointer<Void> Function(
      Pointer<Uint8>, Uint64, Pointer<Uint8>, Uint64, Pointer<Uint8>, Uint64)
      _load;
  late final Pointer<Void> Function(
      Pointer<Utf8>, Pointer<Utf8>, Pointer<Uint8>, Uint64) _loadFile;
  late final Void Function(Pointer<Void>) _free;
  late final Uint32 Function(Pointer<Void>) _chunkMs;
  late final Uint32 Function(Pointer<Void>) _langCount;
  late final Pointer<Utf8> Function(Pointer<Void>, Uint32) _lang;
  late final Void Function(Pointer<Void>, Uint32) _setThreads;

  // ---- Sessions ----
  late final Pointer<Void> Function(
      Pointer<Void>, Pointer<Utf8>, Uint32, Int32, Pointer<Uint8>, Uint64)
      _sessionNew;
  late final Pointer<Utf8> Function(
      Pointer<Void>, Pointer<Float>, Uint64) _sessionPush;
  late final Pointer<Utf8> Function(Pointer<Void>) _sessionFinish;
  late final Pointer<Utf8> Function(Pointer<Void>) _sessionLang;
  late final Void Function(
      Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Double)
      _sessionSetContext;
  late final Void Function(Pointer<Void>) _sessionFree;

  // ---- Files ----
  late final Pointer<Void> Function(
      Pointer<Void>, Pointer<Utf8>, Uint32, Pointer<Uint8>, Uint64) _fileNew;
  late final Void Function(
      Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Double)
      _fileSetContext;
  late final Void Function(Pointer<Void>, Pointer<Float>, Uint64) _filePush;
  late final Void Function(Pointer<Void>) _fileFinish;
  late final Pointer<Utf8> Function(Pointer<Void>) _fileLang;
  late final Pointer<Utf8> Function(Pointer<Void>) _fileNext;
  late final Float Function(Pointer<Void>) _fileProgress;
  late final Float Function(Pointer<Void>) _filePosition;
  late final Void Function(Pointer<Void>) _fileFree;

  // ---- Language ID ----
  late final Pointer<Void> Function(Pointer<Uint8>, Uint64) _lidLoad;
  late final Void Function(Pointer<Void>) _lidFree;
  late final Uint32 Function(Pointer<Void>) _lidNumLanguages;
  late final Pointer<Utf8> Function(Pointer<Void>, Uint32) _lidLanguage;
  late final Int32 Function(
      Pointer<Void>, Pointer<Float>, Uint64, Uint32, Int32,
      Pointer<Float>) _lidPredict;
  late final Int32 Function(
      Pointer<Void>, Pointer<Float>, Uint64, Pointer<Utf8>,
      Pointer<Utf8>, Uint64, Pointer<Float>) _lidDetect;
  late final Int32 Function(Pointer<Void>, Pointer<Uint8>, Uint64)
      _lidSetVad;

  _RawBindings(this._lib) {
    _version = _getFn('tinyasr_version');
    _load = _getFn('tinyasr_load');
    _loadFile = _getFn('tinyasr_load_file');
    _free = _getFn('tinyasr_free');
    _chunkMs = _getFn('tinyasr_chunk_ms');
    _langCount = _getFn('tinyasr_lang_count');
    _lang = _getFn('tinyasr_lang');
    _setThreads = _getFn('tinyasr_set_threads');

    _sessionNew = _getFn('tinyasr_session_new');
    _sessionPush = _getFn('tinyasr_session_push');
    _sessionFinish = _getFn('tinyasr_session_finish');
    _sessionLang = _getFn('tinyasr_session_lang');
    _sessionSetContext = _getFn('tinyasr_session_set_context');
    _sessionFree = _getFn('tinyasr_session_free');

    _fileNew = _getFn('tinyasr_file_new');
    _fileSetContext = _getFn('tinyasr_file_set_context');
    _filePush = _getFn('tinyasr_file_push');
    _fileFinish = _getFn('tinyasr_file_finish');
    _fileLang = _getFn('tinyasr_file_lang');
    _fileNext = _getFn('tinyasr_file_next');
    _fileProgress = _getFn('tinyasr_file_progress');
    _filePosition = _getFn('tinyasr_file_position');
    _fileFree = _getFn('tinyasr_file_free');

    _lidLoad = _getFn('tinylid_load');
    _lidFree = _getFn('tinylid_free');
    _lidNumLanguages = _getFn('tinylid_num_languages');
    _lidLanguage = _getFn('tinylid_language');
    _lidPredict = _getFn('tinylid_predict');
    _lidDetect = _getFn('tinylid_detect');
    _lidSetVad = _getFn('tinylid_set_vad');
  }

  T _getFn<T extends Function>(String name) {
    // ignore: must_be_a_native_function_type
    return _lib.lookupFunction<T, T>(name);
  }

  int version() => _version() as int;

  Pointer<Void> load(List<int> asr, List<int> vad,
      Pointer<Uint8> errBuf, int errLen) {
    final asrPtr = _toNativeBytes(asr);
    final vadPtr = _toNativeBytes(vad);
    try {
        return _load(asrPtr, asr.length, vadPtr, vad.length, errBuf, errLen);
    } finally {
      calloc.free(asrPtr);
      calloc.free(vadPtr);
    }
  }

  Pointer<Void> loadFile(String asrPath, String vadPath,
      Pointer<Uint8> errBuf, int errLen) {
    return _loadFile(
        asrPath.toNativeUtf8(), vadPath.toNativeUtf8(), errBuf, errLen);
  }

  void free(Pointer<Void> m) => _free(m);

  int chunkMs(Pointer<Void> m) => _chunkMs(m) as int;

  int langCount(Pointer<Void> m) => _langCount(m) as int;

  String? lang(Pointer<Void> m, int i) {
    final ptr = _lang(m, i);
    if (ptr.address == 0) return null;
    return ptr.toDartString();
  }

  void setThreads(Pointer<Void> m, int threads) {
    _setThreads(m, threads);
  }

  Pointer<Void> sessionNew(Pointer<Void> m, String lang,
      int beam, int lowCpu, Pointer<Uint8> errBuf, int errLen) {
    return _sessionNew(
        m,
        lang.toNativeUtf8(),
        beam,
        lowCpu,
        errBuf,
        errLen,
    );
  }

  String? sessionPush(Pointer<Void> s, List<double> pcm, int n) {
    final ptr = calloc<Float>(n);
    final list = ptr.asTypedList(n);
    for (var i = 0; i < n; i++) {
      list[i] = pcm[i];
    }
    try {
        final result = _sessionPush(s, ptr, n);
      if (result.address == 0) return null;
      return result.toDartString();
    } finally {
      calloc.free(ptr);
    }
  }

  String? sessionFinish(Pointer<Void> s) {
    final ptr = _sessionFinish(s);
    if (ptr.address == 0) return null;
    return ptr.toDartString();
  }

  String? sessionLang(Pointer<Void> s) {
    final ptr = _sessionLang(s);
    if (ptr.address == 0) return null;
    return ptr.toDartString();
  }

  void sessionSetContext(Pointer<Void> s,
      {String? title, String? description, String? caption, double score = 0}) {
    _sessionSetContext(
        s,
        title?.toNativeUtf8() ?? nullptr,
        description?.toNativeUtf8() ?? nullptr,
        caption?.toNativeUtf8() ?? nullptr,
        score,
    );
  }

  void sessionFree(Pointer<Void> s) => _sessionFree(s);

  Pointer<Void> fileNew(Pointer<Void> m, String lang, int beam,
      Pointer<Uint8> errBuf, int errLen) {
    return _fileNew(
        m,
        lang.toNativeUtf8(),
        beam,
        errBuf,
        errLen,
    );
  }

  void fileSetContext(Pointer<Void> f,
      {String? title, String? description, String? caption, double score = 0}) {
    _fileSetContext(
        f,
        title?.toNativeUtf8() ?? nullptr,
        description?.toNativeUtf8() ?? nullptr,
        caption?.toNativeUtf8() ?? nullptr,
        score,
    );
  }

  void filePush(Pointer<Void> f, List<double> pcm, int n) {
    final ptr = calloc<Float>(n);
    final list = ptr.asTypedList(n);
    for (var i = 0; i < n; i++) {
      list[i] = pcm[i];
    }
    _filePush(f, ptr, n);
    calloc.free(ptr);
  }

  void fileFinish(Pointer<Void> f) => _fileFinish(f);

  String? fileLang(Pointer<Void> f) {
    final ptr = _fileLang(f);
    if (ptr.address == 0) return null;
    return ptr.toDartString();
  }

  String? fileNext(Pointer<Void> f) {
    final ptr = _fileNext(f);
    if (ptr.address == 0) return null;
    return ptr.toDartString();
  }

  double fileProgress(Pointer<Void> f) => _fileProgress(f) as double;
  double filePosition(Pointer<Void> f) => _filePosition(f) as double;
  void fileFree(Pointer<Void> f) => _fileFree(f);

  Pointer<Void> lidLoad(List<int> modelBytes) {
    final ptr = _toNativeBytes(modelBytes);
    try {
        return _lidLoad(ptr, modelBytes.length);
    } finally {
      calloc.free(ptr);
    }
  }

  void lidFree(Pointer<Void> m) => _lidFree(m);

  int lidNumLanguages(Pointer<Void> m) => _lidNumLanguages(m) as int;

  String? lidLanguage(Pointer<Void> m, int i) {
    final ptr = _lidLanguage(m, i);
    if (ptr.address == 0) return null;
    return ptr.toDartString();
  }

  int lidPredict(Pointer<Void> m, List<double> audio, int n,
      int sampleRate, int exact, Pointer<Float> probsOut) {
    final ptr = calloc<Float>(n);
    final list = ptr.asTypedList(n);
    for (var i = 0; i < n; i++) {
      list[i] = audio[i];
    }
    try {
        return _lidPredict(
              m, ptr, n,
              sampleRate, exact, probsOut)
          as int;
    } finally {
      calloc.free(ptr);
    }
  }

  int lidDetect(Pointer<Void> m, List<double> audio, int n,
      String candidates, Pointer<Utf8> langOut, int langLen,
      Pointer<Float> pOut) {
    final ptr = calloc<Float>(n);
    final list = ptr.asTypedList(n);
    for (var i = 0; i < n; i++) {
      list[i] = audio[i];
    }
    try {
        return _lidDetect(
              m, ptr, n,
              candidates.toNativeUtf8(), langOut, langLen, pOut)
          as int;
    } finally {
      calloc.free(ptr);
    }
  }

  int lidSetVad(Pointer<Void> m, List<int> vadBytes) {
    final ptr = _toNativeBytes(vadBytes);
    try {
        return _lidSetVad(ptr, m, vadBytes.length) as int;
    } finally {
      calloc.free(ptr);
    }
  }

  Pointer<Uint8> _toNativeBytes(List<int> bytes) {
    final ptr = calloc<Uint8>(bytes.length);
    final list = ptr.asTypedList(bytes.length);
    for (var i = 0; i < bytes.length; i++) {
      list[i] = bytes[i];
    }
    return ptr;
  }
}

class TinyAsrBindings {
  final _b = _RawBindings(TinyAsrNative.loadLibrary());

  final List<Pointer<Uint8>> _errBuffers = [];

  Pointer<Uint8> allocErr([int len = 512]) {
    final ptr = calloc<Uint8>(len);
    _errBuffers.add(ptr);
    return ptr;
  }

  void freeErrBuffers() {
    for (final p in _errBuffers) calloc.free(p);
    _errBuffers.clear();
  }

  int get version => _b.version();
  Pointer<Void> load(List<int> asr, List<int> vad,
      Pointer<Uint8> errBuf, int errLen) => _b.load(asr, vad, errBuf, errLen);
  Pointer<Void> loadFile(String asrPath, String vadPath,
      Pointer<Uint8> errBuf, int errLen) =>
      _b.loadFile(asrPath, vadPath, errBuf, errLen);
  void free(Pointer<Void> m) => _b.free(m);
  int chunkMs(Pointer<Void> m) => _b.chunkMs(m);
  int langCount(Pointer<Void> m) => _b.langCount(m);
  String? lang(Pointer<Void> m, int i) => _b.lang(m, i);
  void setThreads(Pointer<Void> m, int threads) => _b.setThreads(m, threads);

  Pointer<Void> sessionNew(Pointer<Void> m, String lang,
      int beam, int lowCpu, Pointer<Uint8> errBuf, int errLen) =>
      _b.sessionNew(m, lang, beam, lowCpu, errBuf, errLen);
  String? sessionPush(Pointer<Void> s, List<double> pcm, int n) =>
      _b.sessionPush(s, pcm, n);
  String? sessionFinish(Pointer<Void> s) => _b.sessionFinish(s);
  String? sessionLang(Pointer<Void> s) => _b.sessionLang(s);
  void sessionSetContext(Pointer<Void> s,
      {String? title, String? description, String? caption, double score = 0}) =>
      _b.sessionSetContext(s,
          title: title, description: description, caption: caption, score: score);
  void sessionFree(Pointer<Void> s) => _b.sessionFree(s);

  Pointer<Void> fileNew(Pointer<Void> m, String lang, int beam,
      Pointer<Uint8> errBuf, int errLen) =>
      _b.fileNew(m, lang, beam, errBuf, errLen);
  void fileSetContext(Pointer<Void> f,
      {String? title, String? description, String? caption, double score = 0}) =>
      _b.fileSetContext(f,
          title: title, description: description, caption: caption, score: score);
  void filePush(Pointer<Void> f, List<double> pcm, int n) =>
      _b.filePush(f, pcm, n);
  void fileFinish(Pointer<Void> f) => _b.fileFinish(f);
  String? fileLang(Pointer<Void> f) => _b.fileLang(f);
  String? fileNext(Pointer<Void> f) => _b.fileNext(f);
  double fileProgress(Pointer<Void> f) => _b.fileProgress(f);
  double filePosition(Pointer<Void> f) => _b.filePosition(f);
  void fileFree(Pointer<Void> f) => _b.fileFree(f);

  Pointer<Void> lidLoad(List<int> modelBytes) => _b.lidLoad(modelBytes);
  void lidFree(Pointer<Void> m) => _b.lidFree(m);
  int lidNumLanguages(Pointer<Void> m) => _b.lidNumLanguages(m);
  String? lidLanguage(Pointer<Void> m, int i) => _b.lidLanguage(m, i);
  int lidPredict(Pointer<Void> m, List<double> audio, int n,
      int sampleRate, int exact, Pointer<Float> probsOut) =>
      _b.lidPredict(m, audio, n, sampleRate, exact, probsOut);
  int lidDetect(Pointer<Void> m, List<double> audio, int n,
      String candidates, Pointer<Utf8> langOut, int langLen,
      Pointer<Float> pOut) =>
      _b.lidDetect(m, audio, n, candidates, langOut, langLen, pOut);
  int lidSetVad(Pointer<Void> m, List<int> vadBytes) =>
      _b.lidSetVad(m, vadBytes);
}
