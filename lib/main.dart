import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'api.dart';

void main() {
  runApp(const StudioApp());
}

const background = Color(0xFF0F172A);
const surface = Color(0xFF1E293B);
const border = Color(0xFF334155);
const violet = Color(0xFF6366F1);
const pink = Color(0xFFEC4899);

class StudioApp extends StatelessWidget {
  const StudioApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Digi Studio',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: violet,
          brightness: Brightness.dark,
          surface: surface,
        ),
        scaffoldBackgroundColor: background,
        useMaterial3: true,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      home: const StudioPage(),
    );
  }
}

class StudioPage extends StatefulWidget {
  const StudioPage({super.key});

  @override
  State<StudioPage> createState() => _StudioPageState();
}

class _StudioPageState extends State<StudioPage> {
  final _prompt = TextEditingController();
  final _message = TextEditingController();
  final _scroll = ScrollController();
  final _speech = stt.SpeechToText();
  final _history = <Map<String, String>>[];
  String _local = const String.fromEnvironment(
    'LOCAL_URL',
    defaultValue: 'http://192.168.1.100:5009',
  );
  String _cloud = const String.fromEnvironment(
    'CLOUD_URL',
    defaultValue:
        'http://ee471-mp4-cemirhan4.belgiumcentral.azurecontainer.io:8000',
  );
  Uint8List? _original;
  Uint8List? _display;
  String? _resolution;
  bool _gray = false;
  bool _busy = false;
  bool _listening = false;
  String _activity = '';

  StudioApi get _api => StudioApi(_local, _cloud);

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _local = prefs.getString('local_url') ?? _local;
      _cloud = prefs.getString('cloud_url') ?? _cloud;
    });
  }

  @override
  void dispose() {
    _speech.cancel();
    _prompt.dispose();
    _message.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _notice(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _perform(String activity, Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _activity = activity;
    });
    try {
      await action();
    } catch (error) {
      _notice(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _activity = '';
        });
      }
    }
  }

  void _scrollChat() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send() async {
    final text = _message.text.trim();
    if (text.isEmpty || _busy) return;
    if (_listening) await _speech.stop();
    final previous = _history
        .skip(_history.length > 6 ? _history.length - 6 : 0)
        .toList();
    setState(() {
      _history.add({'role': 'user', 'content': text});
      _message.clear();
    });
    _scrollChat();
    await _perform('Thinking…', () async {
      try {
        final reply = await _api.chat(text, previous);
        if (!mounted) return;
        setState(() {
          _history.add({'role': 'assistant', 'content': reply});
        });
        _scrollChat();
      } catch (_) {
        if (mounted) {
          setState(() {
            _history.removeLast();
            _message.text = text;
          });
        }
        rethrow;
      }
    });
  }

  Future<void> _paint() async {
    final prompt = _prompt.text.trim();
    if (prompt.isEmpty) {
      _notice('Write or copy a painting prompt first.');
      return;
    }
    await _perform('Painting your prompt…', () async {
      final image = await _api.paint(prompt);
      if (!mounted) return;
      setState(() {
        _original = image;
        _display = image;
        _resolution = null;
        _gray = false;
      });
    });
  }

  Future<void> _getResolution() async {
    final image = _original;
    if (image == null) return;
    await _perform('Checking resolution…', () async {
      final result = await _api.resolution(image);
      if (!mounted) return;
      setState(() => _resolution = result);
      _notice('Cloud resolution: $result');
    });
  }

  Future<void> _colorize() async {
    final image = _original;
    if (image == null) return;
    await _perform('Converting to grayscale…', () async {
      final result = await _api.grayscale(image);
      if (!mounted) return;
      setState(() {
        _display = result;
        _gray = true;
      });
    });
  }

  Future<void> _toggleMic() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    try {
      final available = await _speech.initialize(
        onStatus: (status) {
          if (mounted) {
            setState(() => _listening = status == 'listening');
          }
        },
        onError: (error) {
          if (mounted) {
            setState(() => _listening = false);
            _notice('Speech recognition: ${error.errorMsg}');
          }
        },
      );
      if (!available) {
        _notice('Speech recognition unavailable. Check microphone permission.');
        return;
      }
      if (!mounted) return;
      setState(() => _listening = true);
      await _speech.listen(
        onResult: (result) {
          if (!mounted) return;
          _message.text = result.recognizedWords;
          _message.selection = TextSelection.collapsed(
            offset: _message.text.length,
          );
        },
        listenOptions: stt.SpeechListenOptions(partialResults: true),
      );
    } catch (error) {
      if (mounted) setState(() => _listening = false);
      _notice(error.toString());
    }
  }

  Future<void> _settings() async {
    final local = TextEditingController(text: _local);
    final cloud = TextEditingController(text: _cloud);
    final updated = await showDialog<List<String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Server settings'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: local,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Local AI URL'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: cloud,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Cloud Django URL',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, [local.text, cloud.text]),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    local.dispose();
    cloud.dispose();
    if (updated == null || !mounted) return;
    setState(() {
      _local = updated[0].trim();
      _cloud = updated[1].trim();
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('local_url', _local);
    await prefs.setString('cloud_url', _cloud);
  }

  Widget _bubble(Map<String, String> item) {
    final user = item['role'] == 'user';
    final content = item['content']!;
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(maxWidth: 300),
        decoration: BoxDecoration(
          color: user ? violet : surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: user ? violet : border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(content),
            if (!user)
              TextButton.icon(
                onPressed: _busy ? null : () => _prompt.text = content,
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('Use as prompt'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: background,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Digi Studio', style: TextStyle(fontWeight: FontWeight.bold)),
            Text('AI image & chat', style: TextStyle(fontSize: 12)),
          ],
        ),
        leading: const Icon(Icons.palette_outlined, color: pink, size: 30),
        actions: [
          IconButton(
            onPressed: _busy ? null : _settings,
            tooltip: 'Server settings',
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 240,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B1120),
                    border: Border.all(color: border),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_display != null)
                        Image.memory(_display!, fit: BoxFit.contain)
                      else
                        const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.image_outlined,
                                size: 48,
                                color: Colors.white54,
                              ),
                              SizedBox(height: 10),
                              Text('Generated artwork will appear here'),
                            ],
                          ),
                        ),
                      if (_gray)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Chip(
                            label: const Text('Grayscale'),
                            deleteIcon: const Icon(Icons.restore),
                            onDeleted: _busy
                                ? null
                                : () {
                                    setState(() {
                                      _display = _original;
                                      _gray = false;
                                    });
                                  },
                          ),
                        ),
                      Positioned(
                        bottom: 10,
                        right: 10,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: pink),
                          onPressed: _busy ? null : _paint,
                          icon: const Icon(Icons.brush),
                          label: const Text('Paint'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _prompt,
                  minLines: 1,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: 'Painting prompt',
                    hintText:
                        'A moonlit village painted in swirling brushstrokes…',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy || _original == null
                            ? null
                            : _getResolution,
                        icon: const Icon(Icons.aspect_ratio),
                        label: const Text('Resolution'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _busy || _original == null
                            ? null
                            : _colorize,
                        icon: const Icon(Icons.monochrome_photos),
                        label: const Text('Colorize'),
                      ),
                    ),
                  ],
                ),
                if (_resolution != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Cloud resolution: $_resolution'),
                  ),
                if (_busy)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      children: [
                        const LinearProgressIndicator(),
                        const SizedBox(height: 6),
                        Text(_activity),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  'Conversation',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Container(
                  height: 225,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B1120),
                    border: Border.all(color: border),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: ListView(
                    controller: _scroll,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          child: const Text(
                            'Hello! Ask me for an art prompt, or tap the microphone to speak.',
                          ),
                        ),
                      ),
                      ..._history.map(_bubble),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: _listening ? Colors.redAccent : border,
                      ),
                      onPressed: _busy ? null : _toggleMic,
                      tooltip: _listening ? 'Stop recording' : 'Voice input',
                      icon: Icon(_listening ? Icons.mic : Icons.mic_none),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _message,
                        maxLength: 2000,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                          hintText: 'Speak or type a message',
                          counterText: '',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _busy ? null : _send,
                      tooltip: 'Send message',
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
