import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/config.dart';
import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/reminders.dart';
import '../../core/theme.dart';
import '../../data/api.dart';
import '../capture/capture_parse.dart';

/// Notes and reminders said to Google Assistant ("Hey Google, add a note in
/// SelfStacker…") or Gemini (AppFunctions, saved even with the app closed). Android hands them to MainActivity, which keeps
/// them in a small queue on the phone (android/…/voice/VoiceInbox.kt); this
/// saves each one to the account as a note or a task, then takes it off the
/// queue. Nothing is lost when the phone is offline: it stays queued.
class VoiceItem {
  const VoiceItem({required this.id, required this.kind, required this.text, this.title, this.date, this.time, this.source = 'assistant'});

  factory VoiceItem.from(Map<Object?, Object?> m) => VoiceItem(id: '${m['id']}', kind: '${m['kind'] ?? 'note'}', text: '${m['text'] ?? ''}', title: _str(m['title']), date: _str(m['date']), time: _str(m['time']), source: _str(m['source']) ?? 'assistant');

  final String id;

  /// note or remind
  final String kind;
  final String text;
  final String? title;

  /// yyyy-mm-dd and HH:mm, when the assistant worked them out itself.
  final String? date, time;
  final String source;

  static String? _str(Object? v) {
    final s = v?.toString().trim();
    return s == null || s.isEmpty || s == 'null' ? null : s;
  }
}

final _remindPrefix = RegExp(r"^(?:(?:please\s+)?(?:remind me|set a reminder|add a reminder|create a reminder|reminder)\s*(?:to|for|about|that)?\s+|to\s+)", caseSensitive: false);

/// HH:mm from "17:00", "17:00:00", "5:30 PM".
String? voiceTime(String? s) {
  if (s == null) return null;
  final m = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?\s*([ap]\.?m\.?)?$', caseSensitive: false).firstMatch(s.trim());
  if (m == null) return null;
  var h = int.parse(m[1]!);
  final min = int.parse(m[2]!);
  final ap = m[3]?.toLowerCase().replaceAll('.', '');
  if (ap == 'pm' && h < 12) h += 12;
  if (ap == 'am' && h == 12) h = 0;
  if (h > 23 || min > 59) return null;
  return '${h.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
}

String? _voiceDate(String? s) {
  final m = s == null ? null : RegExp(r'^(\d{4}-\d{2}-\d{2})').firstMatch(s.trim());
  return m?[1];
}

/// What a spoken request becomes: a note, or a task with a due time.
Capture? voiceCapture(VoiceItem v, String today) {
  final text = v.text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.isEmpty && (v.title ?? '').isEmpty) return null;
  if (v.kind != 'remind') {
    final title = v.title == null || v.title == text ? null : v.title;
    final body = text.isEmpty ? v.title! : text;
    final cap = body.isEmpty ? body : body[0].toUpperCase() + body.substring(1);
    return NoteCapture(title: title, body: cap.length > 5000 ? cap.substring(0, 5000) : cap);
  }
  // "pay rent tomorrow at 5pm" → a task due tomorrow 17:00. The words "remind
  // me to" make the capture parser file it as a task, never as money or a log.
  final said = text.isEmpty ? v.title! : text;
  final parsed = parseCapture('remind me to ${said.replaceFirst(_remindPrefix, '')}', CaptureContext(today: today));
  final t = parsed is TaskCapture ? parsed : TaskCapture(title: said);
  final date = _voiceDate(v.date);
  final time = voiceTime(v.time);
  final due = date != null && date.compareTo(today) >= 0 ? date : t.dueDate ?? (time != null ? today : null);
  return TaskCapture(title: t.title, dueDate: due, dueTime: time ?? t.dueTime, priority: t.priority, repeat: t.repeat, tags: t.tags);
}

/// The toast after saving, e.g. "Reminder set: Pay rent, Tue 14 Dec at 5:00 PM".
String voiceSavedMessage(Capture c, String today) => switch (c) {
  TaskCapture(dueDate: final d?, dueTime: final t?) => 'Reminder set: ${c.title}, ${_when(d, today)} at ${_ampm(t)}',
  TaskCapture(dueDate: final d?) => 'Added to your tasks for ${_when(d, today)}: ${c.title}',
  TaskCapture() => 'Added to your tasks: ${c.title}. Say a time next time to get a reminder.',
  NoteCapture() => 'Note saved from your assistant',
  _ => 'Saved',
};

String _when(String d, String today) => d == today
    ? 'today'
    : d == addDays(today, 1)
    ? 'tomorrow'
    : shortDate(d);

String _ampm(String hhmm) {
  final h = int.parse(hhmm.substring(0, 2));
  final m = hhmm.substring(3, 5);
  return '${h % 12 == 0 ? 12 : h % 12}:$m ${h < 12 ? 'AM' : 'PM'}';
}

class VoiceInbox {
  VoiceInbox._();

  static const _channel = MethodChannel('selfstacker/voice');

  static bool get supported => !kIsWeb && Platform.isAndroid;

  static bool _busy = false, _again = false;
  static _Resume? _resume;

  /// Saves what's waiting now, and whatever arrives while the app is open.
  /// [onSaved] gets a line to show and whether a task was added.
  static void attach(void Function(String message, bool task) onSaved) {
    if (!supported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') unawaited(drain(onSaved));
    });
    // Gemini saves while the app is in the background: pick those up on return.
    detachResume();
    _resume = _Resume(() => drain(onSaved));
    WidgetsBinding.instance.addObserver(_resume!);
    unawaited(drain(onSaved));
  }

  static void detach() {
    if (!supported) return;
    _channel.setMethodCallHandler(null);
    detachResume();
  }

  static void detachResume() {
    if (_resume != null) WidgetsBinding.instance.removeObserver(_resume!);
    _resume = null;
  }

  static Future<void> drain(void Function(String message, bool task) onSaved) async {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      do {
        _again = false;
        final raw = await _channel.invokeListMethod<Map<Object?, Object?>>('pending') ?? const [];
        for (final m in raw) {
          final v = VoiceItem.from(m);
          final today = todayIso();
          final c = voiceCapture(v, today);
          try {
            if (c != null) await _save(c);
            // A reminder Gemini set while the app was closed has its own alert;
            // task reminders cover the next week, so drop that alert then.
            final covered = c is TaskCapture && c.dueTime != null && c.dueDate != null && c.dueDate!.compareTo(addDays(today, 7)) <= 0;
            await _channel.invokeMethod('done', {'id': v.id, 'keepAlarm': c != null && !covered});
            if (c != null) onSaved(voiceSavedMessage(c, today), c is TaskCapture);
          } catch (e) {
            // Offline or signed out: it stays queued for next time.
            debugPrint('Voice item not saved yet: $e');
            return;
          }
        }
      } while (_again);
    } catch (e) {
      debugPrint('Voice inbox: $e');
    } finally {
      _busy = false;
    }
  }

  static Future<void> _save(Capture c) async {
    switch (c) {
      case TaskCapture():
        await Rows.instance.insert('tasks', {'title': c.title, 'due_date': c.dueDate, 'due_time': c.dueTime, 'priority': c.priority, 'repeat': c.repeat, 'tags': c.tags});
        if (c.dueTime != null) await _remindAboutTasks();
      case NoteCapture():
        await Rows.instance.insert('notes', {'title': c.title, 'body': c.body, 'labels': c.labels});
      default:
        break;
    }
  }

  /// Asking for a reminder switches on task reminders, so it actually arrives.
  static Future<void> _remindAboutTasks() async {
    final s = await Reminders.settings();
    if (!s.tasks) {
      s.tasks = true;
      await s.save();
      await Reminders.requestPermission();
    }
    await Reminders.reschedule();
  }
}

class _Resume with WidgetsBindingObserver {
  _Resume(this.onResume);
  final VoidCallback onResume;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) onResume();
  }
}

/// Settings: what to say to Google Assistant and Gemini.
class VoiceAssistantCard extends StatelessWidget {
  const VoiceAssistantCard({super.key});

  static const examples = [('📝', '"Hey Google, add a note in SelfStacker"'), ('📝', '"Hey Google, write down gift ideas for Riya in SelfStacker"'), ('⏰', '"Hey Google, remind me to pay rent tomorrow at 5 PM in SelfStacker"')];

  @override
  Widget build(BuildContext context) {
    if (!VoiceInbox.supported && !Config.demo) return const SizedBox.shrink();
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CardTitle('Google Assistant & Gemini'),
            Text('Ask your assistant to save a note or set a reminder. Say "in SelfStacker" so it knows where to put it. Reminders become tasks with an alert at that time.', style: TextStyle(color: p.muted, fontSize: 12)),
            const SizedBox(height: 10),
            for (final (emoji, line) in examples)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(emoji, style: const TextStyle(fontSize: 15)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(line, style: TextStyle(color: p.text, fontSize: 13)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
