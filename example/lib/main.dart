import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

void main() {
  runApp(const TinyAsrExampleApp());
}

class TinyAsrExampleApp extends StatelessWidget {
  const TinyAsrExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TinyASR Flutter',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF121212),
        cardColor: const Color(0xFF1E1E1E),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final TinyAsr _tiny = TinyAsr();
  final AudioRecorder _recorder = AudioRecorder();

  int _selectedIndex = 0;
  bool _isLoading = false;
  bool _modelLoaded = false;
  bool _lidLoaded = false;
  bool _isRecording = false;
  String _status = 'No model loaded';
  String _transcript = '';
  String _detectedLang = '';
  StreamSubscription<TinyAsrEvent>? _subscription;

  NativeModelsHolder? _models;
  NativeLidHolder? _lid;

  // Paths to model files — set these after downloading from HuggingFace
  // TelegramMessenger/TinyASR
  String? _asrPath;
  String? _vadPath;
  String? _lidPath;

  @override
  void initState() {
    super.initState();
    _resolveModelPaths();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _recorder.dispose();
    _models?.dispose();
    _lid?.dispose();
    _tiny.dispose();
    super.dispose();
  }

  Future<void> _resolveModelPaths() async {
    // Look for models in the app's documents directory.
    // Users should copy en.tzf, silero_vad.onnx, tinylid.bin there.
    final dir = await TinyAsrAssetResolver.bundleDir;
    if (!mounted) return;
    setState(() {
      _asrPath = '$dir/en.tzf';
      _vadPath = '$dir/silero_vad.onnx';
      _lidPath = '$dir/tinylid.bin';
    });
  }

  Future<void> _loadModel() async {
    if (_asrPath == null || _vadPath == null) return;
    if (!File(_asrPath!).existsSync() || !File(_vadPath!).existsSync()) {
      setState(() {
        _status = 'Model files not found. Copy en.tzf + silero_vad.onnx from '
            'HuggingFace TelegramMessenger/TinyASR into app documents dir.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _status = 'Loading ASR model...';
    });

    try {
      final holder = await _tiny.loadModel(
        asrPath: _asrPath!,
        vadPath: _vadPath!,
      );
      if (mounted) {
        setState(() {
          _models = holder;
          _modelLoaded = true;
          _isLoading = false;
          _status =
              'Model loaded (${holder.languages.join(', ')}) — ready to transcribe';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _status = 'Model load error: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadLid() async {
    if (_lidPath == null || _vadPath == null) return;
    if (!File(_lidPath!).existsSync()) {
      setState(() {
        _status = 'tinylid.bin not found — language detection disabled.';
      });
      return;
    }

    try {
      final lidBytes = await File(_lidPath!).readAsBytes();
      final vadBytes = File(_vadPath!).existsSync()
          ? await File(_vadPath!).readAsBytes()
          : <int>[];

      final lid = await _tiny.loadLidModel(
        modelBytes: lidBytes,
        vadBytes: vadBytes.isEmpty ? null : vadBytes,
      );
      if (mounted) {
        setState(() {
          _lid = lid;
          _lidLoaded = true;
          _status =
              'Language ID loaded (${lid.languages.join(', ')}) — ready to detect';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _status = 'LID error: $e';
        });
      }
    }
  }

  // =========================================================================
  // USE CASE 1: Voice Notes / Dictation (streaming transcription)
  // =========================================================================
  Future<void> _startDictation() async {
    if (_models == null) return;

    // Request microphone permission
    final hasPermission = await _recorder.hasPermission();
    if (!hasPermission) {
      final granted = await _recorder.requestPermission();
      if (!granted) {
        setState(() => _status = 'Microphone permission denied');
        return;
      }
    }

    // Configure recording: 16 kHz mono, 16-bit PCM (WAV)
    const config = RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: 16000,
      numChannels: 1,
      bitRate: 128000,
    );

    final path = '${await _recorder.path()}/dictation.wav';
    await _recorder.start(config, path: path);

    setState(() {
      _isRecording = true;
      _transcript = '';
      _status = 'Recording... speak now';
    });

    // Stream audio from the recording file as it's being written
    _subscription = _tiny
        .transcribeStream(
          models: _models!,
          language: 'en',
          audio: _wavStreamFromFile(path),
          beam: 4,
        )
        .listen(
          (event) {
            if (!mounted) return;
            setState(() {
              if (event.type == 'commit' || event.type == 'replace') {
                for (final w in event.words) {
                  _transcript += '${w.text} ';
                }
              }
              _status = '${event.type.toUpperCase()}: ${event.words.length} words';
            });
          },
          onError: (e) {
            setState(() => _status = 'Stream error: $e');
          },
        );
  }

  void _stopDictation() async {
    await _recorder.stop();
    await _subscription?.cancel();
    _subscription = null;
    if (mounted) {
      setState(() {
        _isRecording = false;
        _status = _transcript.isEmpty ? 'No speech detected' : 'Dictation complete';
      });
    }
  }

  // Read a WAV file and yield 16 kHz mono float samples (skip 44-byte header)
  Stream<List<double>> _wavStreamFromFile(String path) async* {
    final file = File(path);
    if (!await file.exists()) return;
    final bytes = await file.readAsBytes();
    // WAV header is 44 bytes; data starts after that
    const headerSize = 44;
    final pcm16 = bytes.sublist(headerSize);
    const chunkSize = 16000; // 1 second of 16 kHz mono
    for (var i = 0; i < pcm16.length; i += chunkSize * 2) {
      // 2 bytes per sample (16-bit)
      final end = (i + chunkSize * 2 < pcm16.length) ? i + chunkSize * 2 : pcm16.length;
      final chunk = <double>[];
      for (var j = i; j < end; j += 2) {
        if (j + 1 < end) {
          final sample = (pcm16[j] | (pcm16[j + 1] << 8));
          final signed = sample > 32767 ? sample - 65536 : sample;
          chunk.add(signed / 32768.0);
        }
      }
      if (chunk.isNotEmpty) yield chunk;
      await Future.delayed(const Duration(milliseconds: 100));
    }
  }

  // =========================================================================
  // USE CASE 2: File Transcription (pre-recorded audio)
  // =========================================================================
  Future<void> _transcribeFile(Uint8List audioBytes) async {
    if (_models == null) return;

    setState(() {
      _status = 'Transcribing file...';
    });

    try {
      // Convert raw bytes to float32 samples (assumes 16-bit PCM mono at 16 kHz)
      final samples = <double>[];
      for (var i = 0; i + 1 < audioBytes.length; i += 2) {
        final sample = (audioBytes[i] | (audioBytes[i + 1] << 8));
        final signed = sample > 32767 ? sample - 65536 : sample;
        samples.add(signed / 32768.0);
      }

      final result = await _tiny.transcribeFile(
        models: _models!,
        language: 'en',
        audio: samples,
        beam: 4,
      );

      if (mounted) {
        setState(() {
          _transcript = result.transcript;
          _status =
              'File transcribed: ${result.words.length} words, ${result.positionSeconds.toStringAsFixed(1)}s';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _status = 'File transcription error: $e');
      }
    }
  }

  // =========================================================================
  // USE CASE 3: Language Detection (tinylid)
  // =========================================================================
  Future<void> _detectLanguage(Uint8List audioBytes) async {
    if (_lid == null) return;

    setState(() {
      _status = 'Detecting language...';
    });

    try {
      // Convert to float32 samples
      final samples = <double>[];
      for (var i = 0; i + 1 < audioBytes.length; i += 2) {
        final sample = (audioBytes[i] | (audioBytes[i + 1] << 8));
        final signed = sample > 32767 ? sample - 65536 : sample;
        samples.add(signed / 32768.0);
      }

      final detected = await _tiny.detectLanguage(
        lid: _lid!,
        audio: samples,
        candidates: _models?.languages,
      );

      if (mounted) {
        setState(() {
          _detectedLang = detected.language;
          _status =
              'Detected: ${detected.language} (p=${detected.probability.toStringAsFixed(2)})';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _status = 'Language detection error: $e');
      }
    }
  }

  void _clearTranscript() {
    setState(() {
      _transcript = '';
      _detectedLang = '';
      _status = 'Cleared';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('TinyASR Flutter'),
        centerTitle: true,
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          _buildVoiceNotesTab(),
          _buildFileTranscribeTab(),
          _buildLanguageDetectTab(),
          _buildSettingsTab(),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (i) => setState(() => _selectedIndex = i),
        backgroundColor: const Color(0xFF1E1E1E),
        selectedItemColor: Colors.teal,
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.mic), label: 'Voice Notes'),
          BottomNavigationBarItem(icon: Icon(Icons.file_present), label: 'File'),
          BottomNavigationBarItem(icon: Icon(Icons.translate), label: 'Language'),
          BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Tab 1: Voice Notes / Dictation
  // -------------------------------------------------------------------------
  Widget _buildVoiceNotesTab() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Status',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _status,
                    style: const TextStyle(fontSize: 16),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (!_modelLoaded)
            Center(
              child: Column(
                children: [
                  const Icon(Icons.error_outline, size: 48, color: Colors.grey),
                  const SizedBox(height: 8),
                  const Text(
                    'No model loaded',
                    style: TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: _loadModel,
                    icon: const Icon(Icons.download),
                    label: const Text('Load Model'),
                  ),
                ],
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isRecording ? null : _startDictation,
                    icon: const Icon(Icons.mic),
                    label: const Text(_isRecording ? 'Recording...' : 'Start Dictation'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isRecording ? Colors.redAccent : Colors.teal,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: _isRecording ? _stopDictation : null,
                  icon: const Icon(Icons.stop),
                  label: const Text('Stop'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.redAccent,
                  ),
                ),
              ],
            ),
          const SizedBox(height: 16),
          const Text(
            'Transcript',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF1E1E1E),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SingleChildScrollView(
                child: Text(
                  _transcript.isEmpty
                      ? 'Tap "Start Dictation" and speak. Transcribed text appears here offline.\n\n'
                          'Requires: en.tzf + silero_vad.onnx in app documents dir.\n'
                          'Download from: HuggingFace TelegramMessenger/TinyASR',
                  style: const TextStyle(fontSize: 14, height: 1.5),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _clearTranscript,
              icon: const Icon(Icons.delete),
              label: const Text('Clear'),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Tab 2: File Transcription
  // -------------------------------------------------------------------------
  Widget _buildFileTranscribeTab() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'File Transcription',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          const Text(
            'Transcribe a pre-recorded 16 kHz mono WAV/PCM file offline.\n'
            'Word timestamps are included in the result.',
            style: TextStyle(fontSize: 14, color: Colors.grey),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Status',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _status,
                    style: const TextStyle(fontSize: 16),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (!_modelLoaded)
            Center(
              child: Column(
                children: [
                  const Icon(Icons.error_outline, size: 48, color: Colors.grey),
                  const SizedBox(height: 8),
                  const Text('Load a model first in Settings'),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: _loadModel,
                    icon: const Icon(Icons.download),
                    label: const Text('Load Model'),
                  ),
                ],
              ),
            )
          else
            Column(
              children: [
                ElevatedButton.icon(
                  onPressed: () {
                    // In a real app, use a file picker to select a WAV file
                    _status = 'Use a file picker to select a WAV file, then call _transcribeFile()';
                    setState(() {});
                  },
                  icon: const Icon(Icons.file_present),
                  label: const Text('Select WAV File (demo)'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Note: This example shows the API. Integrate with file_picker to load real WAV files.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Transcript',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E1E1E),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SingleChildScrollView(
                      child: Text(
                        _transcript.isEmpty
                            ? 'Transcribed text from file appears here.\n\n'
                                'API: tiny.transcribeFile(models: holder, language: "en", audio: samples)',
                        style: const TextStyle(fontSize: 14, height: 1.5),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Tab 3: Language Detection
  // -------------------------------------------------------------------------
  Widget _buildLanguageDetectTab() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Spoken Language Detection',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          const Text(
            'Detect the spoken language in audio using tinylid (~4 MB model).\n'
            'Returns the language code and confidence probability.',
            style: TextStyle(fontSize: 14, color: Colors.grey),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Status',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _status,
                    style: const TextStyle(fontSize: 16),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (!_lidLoaded)
            Center(
              child: Column(
                children: [
                  const Icon(Icons.error_outline, size: 48, color: Colors.grey),
                  const SizedBox(height: 8),
                  const Text(
                    'Language ID not loaded',
                    style: TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: _loadLid,
                    icon: const Icon(Icons.download),
                    label: const Text('Load Language ID Model'),
                  ),
                ],
              ),
            )
          else
            Column(
              children: [
                ElevatedButton.icon(
                  onPressed: () {
                    _status = 'Use file picker to select audio, then call detectLanguage()';
                    setState(() {});
                  },
                  icon: const Icon(Icons.file_present),
                  label: const Text('Select Audio File (demo)'),
                ),
                const SizedBox(height: 8),
                if (_detectedLang.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.teal.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Detected: $_detectedLang',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.teal,
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                const Text(
                  'API: tiny.detectLanguage(lid: lidHolder, audio: samples, candidates: [\"en\",\"es\",\"hi\"])',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Tab 4: Settings
  // -------------------------------------------------------------------------
  Widget _buildSettingsTab() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Settings & Model Setup',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Model Files (download from HuggingFace)',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'TinyASR models are ~30–38 MB per language and are NOT bundled.\n'
                    'Download from: https://huggingface.co/TelegramMessenger/TinyASR',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Required:',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '• en.tzf — recognizer model (~30–38 MB)',
                    style: const TextStyle(fontSize: 13),
                  ),
                  Text(
                    '• silero_vad.onnx — Silero VAD (~4 MiB)',
                    style: const TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Optional:',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '• tinylid.bin — spoken language ID (~4 MiB)',
                    style: const TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'App documents dir: ${_asrPath?.split('/models').first ?? 'not resolved'}',
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _loadModel,
                  icon: const Icon(Icons.download),
                  label: const Text(_isLoading ? 'Loading...' : 'Load ASR Model'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _modelLoaded ? Colors.teal : Colors.grey.shade700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _lidLoaded ? null : _loadLid,
                  icon: const Icon(Icons.translate),
                  label: const Text(_lidLoaded ? 'LID Loaded' : 'Load LID Model'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _lidLoaded ? Colors.teal : Colors.grey.shade700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Native Build',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'This package requires native libtinyasr built per-platform:',
            style: TextStyle(fontSize: 13, color: Colors.grey),
          ),
          const SizedBox(height: 4),
          _buildCodeBox('Android: ./android/build_lib.sh  →  native-libs/arm64-v8a/libtinyasr_flutter_native.so'),
          const SizedBox(height: 4),
          _buildCodeBox('iOS: ./ios/build_lib.sh  →  native-libs/ios/libtinyasr_flutter_native.a'),
          const SizedBox(height: 16),
          const Text(
            'Performance',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            '• ~48× realtime on Samsung Z Fold7\n'
            '• ~155× realtime on Apple Silicon M5 Pro\n'
            '• ~120 MB RAM at runtime',
            style: TextStyle(fontSize: 13, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildCodeBox(String text) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF0D0D0D),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.grey.shade700),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colors.lightBlue),
      ),
    );
  }
}
