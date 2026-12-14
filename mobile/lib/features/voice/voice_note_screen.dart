import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/glass.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../habits/habits_store.dart';
import '../quicklog/parse.dart';
import '../pro/pro_gate.dart';
import '../quicklog/quicklog_save.dart';
import 'voice_text.dart';

/// Talk about your day and it becomes entries: mood, energy and stress,
/// spending, tasks (today's or tomorrow's), habits, wins and notes. The
/// phone's own speech recognizer writes down what you say; then the AI (with
/// Pro) or the app's own reader picks out the entries, and you check them
/// before anything is saved. No audio leaves the phone.
class VoiceNoteScreen extends StatefulWidget {
  const VoiceNoteScreen({super.key, required this.habits});
  final HabitsStore habits;

  @override
  State<VoiceNoteScreen> createState() => _VoiceNoteScreenState();
}

enum _Step { talk, read, review }

class _VoiceNoteScreenState extends State<VoiceNoteScreen> {
  final _stt = SpeechToText();
  final _c = TextEditingController();
  final _pieces = <String>[];
  String _partial = '';
  bool _ready = false, _wantListening = false, _listening = false, _busy = false;
  String? _problem;
  _Step _step = _Step.talk;
  Parsed? _parsed;
  bool _byAi = false;
  final _off = <int>{};

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _wantListening = false;
    _stt.cancel();
    _c.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    try {
      _ready = await _stt.initialize(onStatus: _onStatus, onError: _onError);
    } catch (_) {
      _ready = false;
    }
    if (!mounted) return;
    setState(() => _problem = _ready ? null : "Your phone's speech recognition isn't available. You can type instead.");
    if (_ready) _start();
  }

  void _onStatus(String status) {
    if (!mounted) return;
    final on = status == SpeechToText.listeningStatus;
    setState(() => _listening = on);
    // Android stops after a pause. Keep going until you tap stop.
    if (status == SpeechToText.doneStatus && _wantListening) _listen();
  }

  void _onError(SpeechRecognitionError e) {
    if (!mounted) return;
    if (e.errorMsg.contains('permission')) {
      setState(() {
        _wantListening = false;
        _problem = 'SelfStacker needs the microphone to hear you. Allow it in your phone settings, or type instead.';
      });
    }
    // "No match" and timeouts just mean a pause; _onStatus starts again.
  }

  Future<void> _start() async {
    setState(() {
      _wantListening = true;
      _problem = null;
    });
    await _listen();
    // If the microphone never opens, say so rather than waiting forever.
    Future<void>.delayed(const Duration(seconds: 6), () {
      if (mounted && _wantListening && !_listening && _heard.isEmpty) {
        setState(() => _problem = "Can't hear you yet. Check that the microphone is allowed, or type instead.");
      }
    });
  }

  Future<void> _listen() async {
    if (!_wantListening || _stt.isListening) return;
    try {
      await _stt.listen(
        onResult: _onResult,
        listenOptions: SpeechListenOptions(
          listenMode: ListenMode.dictation,
          partialResults: true,
          autoPunctuation: true,
          cancelOnError: false,
          listenFor: const Duration(minutes: 5),
          pauseFor: const Duration(seconds: 6),
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _wantListening = false);
    }
  }

  void _onResult(SpeechRecognitionResult r) {
    if (!mounted) return;
    setState(() {
      if (r.finalResult) {
        if (r.recognizedWords.trim().isNotEmpty) _pieces.add(r.recognizedWords);
        _partial = '';
      } else {
        _partial = r.recognizedWords;
      }
    });
  }

  String get _heard => joinSpoken([..._pieces, _partial]);

  Future<void> _stop() async {
    _wantListening = false;
    await _stt.stop();
    // Give the recognizer a moment to send its last words.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    setState(() {
      _c.text = _heard;
      _partial = '';
      _listening = false;
      _step = _Step.read;
    });
  }

  void _typeInstead() {
    _wantListening = false;
    _stt.cancel();
    setState(() {
      _c.text = _heard;
      _step = _Step.read;
    });
  }

  Future<void> _read() async {
    final text = _c.text.trim();
    if (text.isEmpty) return;
    setState(() => _busy = true);
    Parsed? parsed;
    var byAi = false;
    if (Pro.ai) {
      final r = await Server.call('voice', {
        'text': text.length > maxSpoken ? text.substring(0, maxSpoken) : text,
        'habits': [for (final h in widget.habits.habits) {'id': h.id, 'name': h.name, 'kind': h.kind}],
      });
      if (r['ok'] == true && r['parsed'] is Map) {
        parsed = parsedFromJson(Map<String, dynamic>.from(r['parsed'] as Map));
        byAi = true;
      } else if (mounted) {
        toast(context, '${r['error'] ?? "Couldn't reach the AI."} The app read it instead.');
      }
    }
    if (parsed == null) {
      final refs = [for (final h in widget.habits.habits) HabitRef(h.id, h.name, h.kind)];
      parsed = markTomorrow(parseLog(spokenForReader(text), habits: refs));
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _parsed = parsed;
      _byAi = byAi;
      _off.clear();
      _step = _Step.review;
    });
  }

  Future<void> _save() async {
    final p = _parsed!;
    final items = [for (final (i, it) in p.items.indexed) if (!_off.contains(i)) it];
    if (items.isEmpty) return;
    setState(() => _busy = true);
    try {
      final msg = await saveQuickLog(items);
      if (!mounted) return;
      toast(context, msg);
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        toast(context, e.toString().replaceFirst('Exception: ', ''));
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AreaPage(
      title: 'Talk about your day',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 60),
        children: switch (_step) {
          _Step.talk => _talk(context.pal),
          _Step.read => _edit(context.pal),
          _Step.review => _review(context.pal),
        },
      ),
    );
  }

  List<Widget> _talk(Palette p) {
    final heard = _heard;
    return [
      GlassCard(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          Text(
            'How did today go? Say how you felt, what you spent, what you did and what you need to do tomorrow.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: !_ready ? null : (_wantListening ? _stop : _start),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: _listening ? 112 : 100,
              height: _listening ? 112 : 100,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: _wantListening ? [p.bad, p.accent2] : [p.accent, p.accent2]),
                boxShadow: [if (_listening) BoxShadow(color: p.accent.withValues(alpha: 0.45), blurRadius: 28, spreadRadius: 4)],
              ),
              child: Icon(_wantListening ? Icons.stop_rounded : Icons.mic, color: Colors.white, size: 44),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            !_ready ? '' : (_wantListening ? (_listening ? 'Listening… tap to finish' : 'One moment…') : 'Tap to talk'),
            style: TextStyle(color: p.text, fontWeight: FontWeight.w600),
          ),
          if (_problem != null) ...[
            const SizedBox(height: 10),
            Text(_problem!, textAlign: TextAlign.center, style: TextStyle(color: p.warn, fontSize: 13)),
          ],
        ]),
      ),
      if (heard.isNotEmpty) ...[
        const SizedBox(height: 12),
        GlassCard(child: Text(heard, style: TextStyle(color: p.text, height: 1.45))),
      ],
      const SizedBox(height: 12),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        TextButton.icon(onPressed: _typeInstead, icon: const Icon(Icons.keyboard_outlined, size: 18), label: Text(heard.isEmpty ? 'Type instead' : 'Edit the text')),
        if (heard.isNotEmpty && !_wantListening) TextButton(onPressed: _stop, child: const Text('Done')),
      ]),
      const SizedBox(height: 8),
      Text(
        "Your phone turns speech into text. No recording is kept or sent anywhere. You'll check everything before it's saved.",
        textAlign: TextAlign.center,
        style: TextStyle(color: p.muted, fontSize: 12),
      ),
    ];
  }

  List<Widget> _edit(Palette p) => [
        GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardTitle('What you said'),
            TextField(
              controller: _c,
              autofocus: _c.text.isEmpty,
              minLines: 4,
              maxLines: 12,
              maxLength: maxSpoken,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Felt tired but okay. Spent 300 on lunch. Tomorrow I need to call the bank.'),
            ),
            const SizedBox(height: 8),
            Row(children: [
              FilledButton.icon(
                onPressed: _busy ? null : _read,
                icon: const Icon(Icons.auto_awesome, size: 18),
                label: Text(_busy ? 'Reading…' : 'Turn into entries'),
              ),
              const SizedBox(width: 8),
              if (_ready)
                TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () {
                          _pieces
                            ..clear()
                            ..add(_c.text);
                          setState(() => _step = _Step.talk);
                          _start();
                        },
                  icon: const Icon(Icons.mic, size: 18),
                  label: const Text('Say more'),
                ),
            ]),
            if (!(Pro.pro && Pro.ai)) ...[
              const SizedBox(height: 8),
              Text(
                Pro.ai ? 'The AI reads what you said ($freeAiPerDay free a day, unlimited with Pro) and picks up more, like how you felt.' : "The app's own reader picks out the entries.",
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
            ],
          ]),
        ),
      ];

  List<Widget> _review(Palette p) {
    final parsed = _parsed!;
    final left = parsed.items.length - _off.length;
    return [
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle(parsed.items.isEmpty ? 'Nothing to log yet' : 'Here is what I picked up'),
          if (parsed.items.isEmpty)
            Text('Try saying how you felt, an amount you spent, or something you need to do.', style: TextStyle(color: p.muted, fontSize: 13)),
          for (final (i, it) in parsed.items.indexed)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: !_off.contains(i),
              onChanged: (v) => setState(() => v == true ? _off.remove(i) : _off.add(i)),
              title: Text('${it.icon}  ${it.label}', style: TextStyle(color: p.text)),
              subtitle: it.source.isEmpty ? null : Text('“${it.source}”', style: TextStyle(color: p.muted, fontSize: 12)),
            ),
          if (parsed.unknown.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Not sure about: ${parsed.unknown.map((u) => '“$u”').join(', ')}', style: TextStyle(color: p.muted, fontSize: 12)),
            ),
          const SizedBox(height: 10),
          Row(children: [
            if (parsed.items.isNotEmpty)
              FilledButton(onPressed: _busy || left == 0 ? null : _save, child: Text(_busy ? 'Saving…' : 'Save $left')),
            const SizedBox(width: 8),
            TextButton(onPressed: _busy ? null : () => setState(() => _step = _Step.read), child: const Text('Edit the text')),
          ]),
          const SizedBox(height: 4),
          Text(
            _byAi ? 'The AI read this. Untick anything that\'s wrong.' : 'Untick anything that\'s wrong. Mood, spending and tasks go to today; tasks for tomorrow go to tomorrow.',
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
        ]),
      ),
    ];
  }
}
