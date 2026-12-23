import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/glass.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../pro/pro_gate.dart';

/// One line of a chat with the coach.
class ChatLine {
  const ChatLine(this.role, this.text, [this.suggestions = const []]);
  final String role; // 'user' or 'coach'
  final String text;
  final List<String> suggestions;

  Map<String, dynamic> toJson() => {'role': role, 'text': text, if (suggestions.isNotEmpty) 'suggestions': suggestions};
  static ChatLine fromJson(Map<String, dynamic> j) => ChatLine('${j['role']}', '${j['text']}', [for (final s in (j['suggestions'] as List? ?? const [])) '$s']);
}

/// Questions to start with, before the coach has suggested any.
const starterQuestions = [
  'Why is my sleep off lately?',
  'What should I focus on this week?',
  'Which habit is helping my mood most?',
  'Am I spending more than usual?',
];

const _key = 'coach_chat_v1';

/// Keeps the last 40 lines of the chat on the phone.
Future<List<ChatLine>> loadChat() async {
  final raw = (await SharedPreferences.getInstance()).getString(_key);
  if (raw == null) return [];
  try {
    return [for (final j in jsonDecode(raw) as List) ChatLine.fromJson(Map<String, dynamic>.from(j as Map))];
  } catch (_) {
    return [];
  }
}

Future<void> saveChat(List<ChatLine> lines) async {
  final keep = lines.length > 40 ? lines.sublist(lines.length - 40) : lines;
  await (await SharedPreferences.getInstance()).setString(_key, jsonEncode([for (final l in keep) l.toJson()]));
}

/// Ask the coach anything about what you log. The coach answers from your
/// last weeks of data and offers three follow-up questions to tap.
class CoachChatScreen extends StatefulWidget {
  const CoachChatScreen({super.key});

  @override
  State<CoachChatScreen> createState() => _CoachChatScreenState();
}

class _CoachChatScreenState extends State<CoachChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  List<ChatLine> _lines = [];
  bool _thinking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    loadChat().then((l) {
      if (mounted) setState(() => _lines = l);
      _toEnd();
    });
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });

  Future<void> _ask(String text) async {
    final q = text.trim();
    if (q.isEmpty || _thinking) return;
    _input.clear();
    setState(() {
      _lines = [..._lines, ChatLine('user', q)];
      _thinking = true;
      _error = null;
    });
    _toEnd();
    final turns = _lines.length > 10 ? _lines.sublist(_lines.length - 10) : _lines;
    final r = await Server.call('chat', {
      'messages': [for (final l in turns) {'role': l.role, 'text': l.text}],
    });
    if (!mounted) return;
    setState(() {
      _thinking = false;
      if (r['ok'] == true) {
        _lines = [..._lines, ChatLine('coach', '${r['reply']}', [for (final s in (r['suggestions'] as List? ?? const [])) '$s'])];
      } else {
        _error = '${r['error'] ?? "The coach couldn't answer just now."}';
      }
    });
    saveChat(_lines);
    _toEnd();
  }

  Future<void> _clear() async {
    setState(() {
      _lines = [];
      _error = null;
    });
    await saveChat([]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('Ask the coach'),
        actions: [if (_lines.isNotEmpty) IconButton(tooltip: 'New chat', onPressed: _clear, icon: const Icon(Icons.edit_note_rounded))],
      ),
      body: Aurora(
        child: ProGate(
        feature: 'coach',
        detail: 'Ask anything about your sleep, habits, mood, focus or money, and get answers from what you log.',
        child: SafeArea(
          top: false,
          child: Column(children: [
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  if (_lines.isEmpty) _intro(p),
                  for (final (i, l) in _lines.indexed) ...[
                    _Bubble(line: l),
                    if (l.role == 'coach' && i == _lines.length - 1 && !_thinking && l.suggestions.isNotEmpty) _chips(l.suggestions),
                  ],
                  if (_thinking) const _Typing(),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_error!, style: TextStyle(color: p.bad, fontSize: 13)),
                    ),
                ],
              ),
            ),
            _bar(p),
          ]),
        ),
      ),
      ),
    );
  }

  Widget _intro(Palette p) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('YOUR COACH', style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.6)),
          const SizedBox(height: 6),
          Text('What would you like to know?', style: TextStyle(color: p.text, fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.6, height: 1.1)),
          const SizedBox(height: 8),
          Text('Answers come from your last few weeks of check-ins, habits, sleep, focus and spending.', style: TextStyle(color: p.muted, fontSize: 14)),
          const SizedBox(height: 18),
          GlassCard(
            padding: const EdgeInsets.all(8),
            child: Column(children: [
              for (final q in starterQuestions)
                ListTile(
                  dense: true,
                  leading: Icon(Icons.auto_awesome_outlined, color: p.accent2, size: 20),
                  title: Text(q, style: TextStyle(color: p.text, fontWeight: FontWeight.w500)),
                  trailing: Icon(Icons.north_east_rounded, color: p.muted, size: 18),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  onTap: () => _ask(q),
                ),
            ]),
          ),
        ]),
      );

  Widget _chips(List<String> items) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in items) ActionChip(avatar: const Icon(Icons.subdirectory_arrow_right_rounded, size: 16), label: Text(s), shape: const StadiumBorder(), onPressed: () => _ask(s)),
        ]),
      );

  Widget _bar(Palette p) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: GlassCard(
          padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: _ask,
                decoration: const InputDecoration(hintText: 'Ask about your week…', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false),
              ),
            ),
            IconButton.filled(tooltip: 'Send', onPressed: _thinking ? null : () => _ask(_input.text), icon: const Icon(Icons.arrow_upward_rounded)),
          ]),
        ),
      );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.line});
  final ChatLine line;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final mine = line.role == 'user';
    final text = Text(line.text, style: TextStyle(color: mine ? p.onAccent : p.text, fontSize: 15, height: 1.4));
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: EdgeInsets.only(top: 8, bottom: 4, left: mine ? 48 : 0, right: mine ? 0 : 24),
          child: mine
              ? Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(color: p.accent, borderRadius: const BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20), bottomLeft: Radius.circular(20), bottomRight: Radius.circular(6))),
                  child: text,
                )
              : GlassCard(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('COACH', style: TextStyle(color: p.accent2, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
                    const SizedBox(height: 4),
                    text,
                  ]),
                ),
        ),
      ),
    );
  }
}

class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent2)),
            const SizedBox(width: 10),
            Text('Looking at your data…', style: TextStyle(color: p.muted, fontSize: 13)),
          ]),
        ),
      ),
    );
  }
}
