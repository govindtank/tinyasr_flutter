/// Flutter package for Telegram's TinyASR — offline, on-device speech-to-text.
///
/// No API key, no network, no per-minute fees. ~35 MB per language model,
/// 75+ languages, streaming transcription with live partials, file transcription
/// with word timestamps, built-in Silero VAD, end-of-turn detection, and
/// spoken-language identification (tinylid).
///
/// Apache 2.0 licensed (code + model weights) — safe for closed-source and
/// paid apps.
library tinyasr_flutter;

export 'src/tinyasr_models.dart';
export 'src/tinyasr_impl.dart';
