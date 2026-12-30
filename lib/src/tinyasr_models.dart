/// Data models for the TinyASR Flutter package.
///
/// The native C API returns JSON strings for transcription events. This file
/// defines the parsed Dart equivalents so callers never touch raw JSON.

/// A single word with timing information.
class TinyAsrWord {
  /// The word text (may include trailing punctuation).
  final String text;

  /// Start time in seconds.
  final double start;

  /// End time in seconds.
  final double end;

  /// Whether this word joins with the previous (no space before it).
  final bool join;

  TinyAsrWord({
    required this.text,
    required this.start,
    required this.end,
    this.join = false,
  });

  factory TinyAsrWord.fromJson(Map<String, dynamic> json) {
    return TinyAsrWord(
      text: json['text'] as String? ?? '',
      start: (json['start'] as num?)?.toDouble() ?? 0.0,
      end: (json['end'] as num?)?.toDouble() ?? 0.0,
      join: json['join'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'text': text,
    'start': start,
    'end': end,
    'join': join,
  };

  @override
  String toString() => 'TinyAsrWord(text: $text, $start-${end}s)';
}

/// A transcription event returned by streaming or file transcription.
///
/// [type] is one of: 'commit', 'replace', 'partial', 'eou'.
class TinyAsrEvent {
  /// Event type: 'commit' | 'replace' | 'partial' | 'eou'.
  final String type;

  /// Words associated with this event (commit / replace / partial).
  final List<TinyAsrWord> words;

  /// For 'partial': words that are open/not-yet-final.
  final List<TinyAsrWord> open;

  /// For 'partial': tail words after the last open word.
  final List<TinyAsrWord> tail;

  /// For 'eou': the timestamp where end-of-turn was detected.
  final double? at;

  /// For 'eou': end-of-turn probability (0..1). > 0.5 means sentence likely ended.
  final double? p;

  TinyAsrEvent({
    required this.type,
    this.words = const [],
    this.open = const [],
    this.tail = const [],
    this.at,
    this.p,
  });

  factory TinyAsrEvent.fromJson(Map<String, dynamic> json) {
    return TinyAsrEvent(
      type: json['type'] as String? ?? 'unknown',
      words: (json['words'] as List<dynamic>?)
              ?.map((e) => TinyAsrWord.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      open: (json['open'] as List<dynamic>?)
              ?.map((e) => TinyAsrWord.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      tail: (json['tail'] as List<dynamic>?)
              ?.map((e) => TinyAsrWord.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      at: (json['at'] as num?)?.toDouble(),
      p: (json['p'] as num?)?.toDouble(),
    );
  }

  /// True if this event carries finalized words (commit or replace).
  bool get isFinal => type == 'commit' || type == 'replace';

  /// True if this is a live partial update (not final).
  bool get isPartial => type == 'partial';

  @override
  String toString() => 'TinyAsrEvent(type: $type, words: ${words.length})';
}

/// Configuration for a transcription session or file.
class TinyAsrConfig {
  /// The language code (e.g. 'en', 'es', 'hi', 'uz-Cyrl'). Must be one of the
  /// model's languages (see [TinyAsrModels.languages]).
  final String language;

  /// Beam width for full-context passes. 0 = default (4), 1 = greedy (fastest).
  final int beam;

  /// Context-biasing title (highest priority), e.g. chat/contact name.
  final String? contextTitle;

  /// Context-biasing description/bio.
  final String? contextDescription;

  /// Context-biasing media caption.
  final String? contextCaption;

  /// Context-biasing score. <= 0 uses default (1.5).
  final double contextScore;

  const TinyAsrConfig({
    required this.language,
    this.beam = 0,
    this.contextTitle,
    this.contextDescription,
    this.contextCaption,
    this.contextScore = 0.0,
  });
}

/// Result of transcribing a complete audio file.
class TinyAsrFileResult {
  /// The language that was transcribed.
  final String language;

  /// All committed words with timestamps.
  final List<TinyAsrWord> words;

  /// The full transcript as plain text (words joined with spaces).
  String get transcript => words.map((w) => w.text).join(' ');

  /// Progress fraction (0..1) — mostly useful during streaming file pushes.
  final double progress;

  /// Decoded position in seconds.
  final double positionSeconds;

  TinyAsrFileResult({
    required this.language,
    required this.words,
    this.progress = 0.0,
    this.positionSeconds = 0.0,
  });

  factory TinyAsrFileResult.fromEvents(String language,
      List<TinyAsrEvent> events, {
        double progress = 0.0,
        double positionSeconds = 0.0,
      }) {
    final words = <TinyAsrWord>[];
    for (final e in events) {
      if (e.isFinal) {
        words.addAll(e.words);
      }
    }
    return TinyAsrFileResult(
      language: language,
      words: words,
      progress: progress,
      positionSeconds: positionSeconds,
    );
  }

  @override
  String toString() {
    final t = transcript.length > 60 ? '${transcript.substring(0, 60)}...' : transcript;
    return 'TinyAsrFileResult(lang: $language, words: ${words.length}, transcript: $t)';
  }
}

/// Result of spoken-language identification.
class TinyAsrLanguageResult {
  /// Detected language code (e.g. 'en', 'ru', 'uz-Cyrl').
  final String language;

  /// Probability of the detected language among candidates (0..1).
  final double probability;

  /// Whether speech was detected at all.
  final bool hasSpeech;

  TinyAsrLanguageResult({
    required this.language,
    required this.probability,
    required this.hasSpeech,
  });

  @override
  String toString() =>
      'TinyAsrLanguageResult(lang: $language, p: $probability, speech: $hasSpeech)';
}

/// A loaded TinyASR model bundle (ASR + VAD). Holds native resources that must
/// be disposed when no longer needed.
class TinyAsrModels {
  /// The language codes this model supports, in order.
  final List<String> languages;

  /// Chunk size in milliseconds the model expects (0 = default).
  final int chunkMs;

  TinyAsrModels({required this.languages, required this.chunkMs});

  @override
  String toString() => 'TinyAsrModels(langs: $languages, chunkMs: $chunkMs)';
}

/// Exception thrown by the TinyASR native layer.
class TinyAsrException implements Exception {
  final String message;
  TinyAsrException(this.message);

  @override
  String toString() => 'TinyAsrException: $message';
}
