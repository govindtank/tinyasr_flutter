import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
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
  bool _isLoading = false;
  bool _modelLoaded = false;
  String _status = 'No model loaded';
  String _transcript = '';
  String _detectedLang = '';
  StreamSubscription<TinyAsrEvent>? _subscription;

  NativeModelsHolder? _models;
  NativeLidHolder? _lid;

  @override
  void dispose() {
    _subscription?.cancel();
    _models?.dispose();
    _lid?.dispose();
    _tiny.dispose();
    super.dispose();
  }

  Future<void> _loadModel() async {
    setState(() {
      _isLoading = true;
      _status = 'Loading model...';
    });

    try {
      // Paths to model files. In production, copy these from assets to the app's
      // documents directory at install time, or bundle them with the native lib.
      final dir = await TinyAsrAssetResolver.bundleDir;
      final asrPath = '$dir/en.tzf';
      final vadPath = '$dir/silero_vad.onnx';

      if (!File(asrPath).existsSync() || !File(vadPath).existsSync()) {
        setState(() {
          _status = 'Model files not found at $dir. '
              'Copy en.tzf and silero_vad.onnx from HuggingFace '
              'TelegramMessenger/TinyASR into the app bundle.';
          _isLoading = false;
        });
        return;
      }

      final holder = await _tiny.loadModel(
        asrPath: asrPath,
        vadPath: vadPath,
      );
      if (mounted) {
        setState(() {
          _models = holder;
          _modelLoaded = true;
          _status = 'Model loaded (${holder.languages.join(', ')})';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _status = 'Error: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadLid() async {
    try {
      final dir = await TinyAsrAssetResolver.bundleDir;
      final lidPath = '$dir/tinylid.bin';
      final vadPath = '$dir/silero_vad.onnx';

      if (!File(lidPath).existsSync()) {
        setState(() {
          _status = 'tinylid.bin not found at $dir';
        });
        return;
      }

      final lidBytes = await File(lidPath).readAsBytes();
      final vadBytes = File(vadPath).existsSync()
          ? await File(vadPath).readAsBytes()
          : <int>[];

      final lid = await _tiny.loadLidModel(
        modelBytes: lidBytes,
        vadBytes: vadBytes.isEmpty ? null : vadBytes,
      );
      if (mounted) {
        setState(() {
          _lid = lid;
          _status = 'Language ID loaded (${lid.languages.join(', ')})';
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

  Future<void> _transcribeStream() async {
    if (_models == null) return;

    // Simulated microphone stream: replace with real audio input (e.g. microphone plugin).
    final audioStream = _dummyAudioStream();

    setState(() {
      _transcript = '';
      _status = 'Streaming...';
    });

    _subscription = _tiny
        .transcribeStream(
          models: _models!,
          language: 'en',
          audio: audioStream,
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

  void _stopStream() {
    _subscription?.cancel();
    _subscription = null;
    setState(() => _status = 'Stopped');
  }

  // ---- Dummy audio stream for demonstration (silence + tone) ----
  Stream<List<double>> _dummyAudioStream() async* {
    // Generate 3 seconds of silence (16 kHz mono float)
    for (var i = 0; i < 3; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
      yield List<double>.filled(8000, 0.0); // 0.5 s of silence
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('TinyASR Flutter'),
        centerTitle: true,
      ),
      body: Padding(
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
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isLoading ? null : _loadModel,
                    icon: const Icon(Icons.download),
                    label: const Text('Load Model'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _modelLoaded ? null : _loadLid,
                    icon: const Icon(Icons.translate),
                    label: const Text('Load LID'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _modelLoaded ? _transcribeStream : null,
                    icon: const Icon(Icons.mic),
                    label: const Text('Stream Transcribe'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _modelLoaded
                          ? Colors.teal
                          : Colors.grey.shade700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: _subscription != null ? _stopStream : null,
                  icon: const Icon(Icons.stop),
                  label: const Text('Stop'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.redAccent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_detectedLang.isNotEmpty)
              Text(
                'Language: $_detectedLang',
                style: const TextStyle(fontSize: 14, color: Colors.lightBlue),
              ),
            const SizedBox(height: 12),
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
                        ? 'Load a model (en.tzf + silero_vad.onnx), then stream '
                        'audio.\n\nModel files are not bundled. Download from:\n'
                        'HuggingFace: TelegramMessenger/TinyASR\nYou need: '
                        'en.tzf, silero_vad.onnx, tinylid.bin',
                    style: const TextStyle(fontSize: 14, height: 1.5),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
