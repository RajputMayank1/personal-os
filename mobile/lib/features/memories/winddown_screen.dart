import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/reminders.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart';
import '../study/sound.dart';
import 'memories_data.dart';
import 'selfie_screen.dart';

/// A short night routine: tomorrow's top 3, one good thing, the night
/// selfie, then a calm sound and slow breathing until you put the phone down.
class WindDownScreen extends StatefulWidget {
  const WindDownScreen({super.key});
  @override
  State<WindDownScreen> createState() => _WindDownScreenState();
}

class _WindDownScreenState extends State<WindDownScreen> {
  int _step = 0;
  List<Task> _tomorrow = [];
  final _task = TextEditingController();
  final _good = TextEditingController();
  bool _selfieDone = false;
  MemorySettings? _s;
  String _sound = 'night';

  // Breathing: 4 in, 6 out.
  Timer? _breath;
  bool _in = true;
  int _left = 0;

  String get _t1 => addDays(todayIso(), 1);

  @override
  void initState() {
    super.initState();
    _loadTasks();
    MemorySettings.load().then((s) {
      if (mounted) setState(() => _s = s);
    });
    Memories.selfies().then((all) {
      if (mounted) setState(() => _selfieDone = all.any((s) => s.date == todayIso() && s.slot == 'night'));
    });
  }

  @override
  void dispose() {
    _task.dispose();
    _good.dispose();
    _breath?.cancel();
    StudySound.stop();
    WakelockPlus.disable();
    super.dispose();
  }

  Future<void> _loadTasks() async {
    try {
      final r = await Api.instance.topTasks(_t1);
      if (mounted) setState(() => _tomorrow = r);
    } catch (_) {}
  }

  Future<void> _addTask() async {
    final v = _task.text.trim();
    if (v.isEmpty) return;
    try {
      await Api.instance.addTopTask(v.length > 200 ? v.substring(0, 200) : v, _t1);
      _task.clear();
      await _loadTasks();
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
  }

  Future<void> _next() async {
    if (_step == 1 && _good.text.trim().isNotEmpty) {
      await Memories.addJarNote(_good.text.trim());
      _good.clear();
    }
    setState(() => _step++);
    if (_step == 3) _startCalm();
  }

  void _startCalm() {
    StudySound.playMusic(_sound);
    WakelockPlus.enable();
    _left = 5 * 60;
    _in = true;
    var phase = 0;
    _breath = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      phase++;
      setState(() {
        _left--;
        if (_in && phase >= 4 || !_in && phase >= 6) {
          _in = !_in;
          phase = 0;
        }
      });
      if (_left <= 0) {
        t.cancel();
        StudySound.stop();
        WakelockPlus.disable();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AreaPage(
      title: 'Wind down',
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: KeyedSubtree(
          key: ValueKey(_step),
          child: switch (_step) {
            0 => _page(p, '1 of 4', 'Tomorrow\'s top 3', 'Write them down so your head can let go of them.', [
                for (final t in _tomorrow) ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.radio_button_unchecked), title: Text(t.title, style: TextStyle(color: p.text))),
                if (_tomorrow.length < 3)
                  TextField(
                    controller: _task,
                    autofocus: _tomorrow.isEmpty,
                    textCapitalization: TextCapitalization.sentences,
                    onSubmitted: (_) => _addTask(),
                    decoration: InputDecoration(hintText: 'One thing for tomorrow', suffixIcon: IconButton(icon: const Icon(Icons.add), onPressed: _addTask)),
                  ),
              ]),
            1 => _page(p, '2 of 4', 'One good thing', 'Something from today, however small. It goes into your gratitude jar.', [
                TextField(controller: _good, maxLength: 300, minLines: 2, maxLines: 4, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: 'Chai with Papa on the terrace…')),
              ]),
            2 => _page(p, '3 of 4', 'Night selfie', _selfieDone ? 'Done for tonight. 🌙' : 'One photo before bed, for your selfie journal.', [
                if (!_selfieDone)
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      if (await takeSelfie(context, slot: 'night')) setState(() => _selfieDone = true);
                    },
                    icon: const Icon(Icons.photo_camera_front_outlined),
                    label: const Text('Take it'),
                  ),
              ]),
            _ => _calm(p),
          },
        ),
      ),
    );
  }

  Widget _page(Palette p, String step, String title, String hint, List<Widget> body) => ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 40), children: [
        Text(step, style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1)),
        const SizedBox(height: 4),
        Text(title, style: TextStyle(color: p.text, fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(hint, style: TextStyle(color: p.muted)),
        const SizedBox(height: 16),
        ...body,
        const SizedBox(height: 24),
        Row(children: [
          if (_step > 0) TextButton(onPressed: () => setState(() => _step--), child: const Text('Back')),
          const Spacer(),
          FilledButton(onPressed: _next, child: Text(_step == 2 ? 'Lights off' : 'Next')),
        ]),
        if (_step == 0 && _s != null && Reminders.supported) ...[const SizedBox(height: 24), _reminder(p)],
      ]);

  Widget _reminder(Palette p) => GlassCard(
        child: SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: const Text('Remind me to wind down'),
          subtitle: Text(_s!.windDown ? 'Every night at ${_s!.windDownTime}, tap to change' : 'Off'),
          value: _s!.windDown,
          onChanged: (v) async {
            if (v) {
              await Reminders.requestPermission();
              if (!mounted) return;
              final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(_s!.windDownTime.substring(0, 2)), minute: int.parse(_s!.windDownTime.substring(3, 5))));
              if (t != null) _s!.windDownTime = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
            }
            _s!.windDown = v;
            await _s!.save();
            setState(() {});
          },
        ),
      );

  Widget _calm(Palette p) {
    final done = _left <= 0;
    final mm = (_left ~/ 60).toString(), ss = (_left % 60).toString().padLeft(2, '0');
    return Container(
      color: Colors.black,
      width: double.infinity,
      child: SafeArea(
        child: Column(children: [
          const Spacer(),
          AnimatedContainer(
            duration: Duration(seconds: _in ? 4 : 6),
            curve: Curves.easeInOut,
            width: done ? 120 : (_in ? 220 : 110),
            height: done ? 120 : (_in ? 220 : 110),
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [p.accent.withValues(alpha: 0.7), p.accent2.withValues(alpha: 0.15)])),
          ),
          const SizedBox(height: 28),
          Text(done ? 'Good night 🌙' : (_in ? 'Breathe in' : 'Breathe out'), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(done ? 'Put the phone down. Tomorrow is planned.' : '$mm:$ss', style: const TextStyle(color: Colors.white54)),
          const Spacer(),
          if (!done)
            Wrap(spacing: 8, children: [
              for (final s in studyTracks.where((s) => s.id != 'off'))
                ChoiceChip(
                  label: Text(s.label),
                  selected: _sound == s.id,
                  onSelected: (_) {
                    setState(() => _sound = s.id);
                    StudySound.playMusic(s.id);
                  },
                ),
            ]),
          TextButton(
            onPressed: () {
              _breath?.cancel();
              StudySound.stop();
              Navigator.pop(context);
            },
            child: const Text('Done', style: TextStyle(color: Colors.white70)),
          ),
          const SizedBox(height: 16),
        ]),
      ),
    );
  }
}

/// True from an hour before the wind-down time until 4 am.
bool windDownHour(DateTime now, String hhmm) {
  final m = now.hour * 60 + now.minute;
  final at = int.parse(hhmm.substring(0, 2)) * 60 + int.parse(hhmm.substring(3, 5));
  return m >= at - 60 || m < 4 * 60;
}

