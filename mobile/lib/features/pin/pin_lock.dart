import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../pro/pro_gate.dart';

/// Privacy PIN, the same one as on the website (privacy_pins, checked and
/// slowed down in the database). The app locks when it opens and again when
/// it has been away for the chosen time; nothing behind it is shown until the
/// PIN is right.
class PinStatus {
  const PinStatus({this.enabled = false, this.length = 4, this.lockMinutes = 1});
  final bool enabled;
  final int length;
  final int lockMinutes;

  factory PinStatus.from(dynamic d) => d is Map && d['enabled'] == true
      ? PinStatus(enabled: true, length: (d['length'] as num?)?.toInt() ?? 4, lockMinutes: (d['lock_minutes'] as num?)?.toInt() ?? 0)
      : const PinStatus();
}

const lockChoices = {0: 'Straight away', 1: 'After 1 minute', 5: 'After 5 minutes', 15: 'After 15 minutes', 60: 'After 1 hour'};

bool isPin(String s) => RegExp(r'^\d{4,8}$').hasMatch(s);

String _wait(num s) => s >= 90 ? '${(s / 60).ceil()} minutes' : '${s.round().clamp(1, 999)} seconds';

class PinLock {
  PinLock._();
  static final status = ValueNotifier(const PinStatus());
  static final locked = ValueNotifier(false);
  static DateTime? _away;

  static Future<PinStatus> refresh() async {
    try {
      status.value = PinStatus.from(await Rows.instance.rpc('privacy_pin_status'));
    } catch (_) {}
    return status.value;
  }

  /// When the app opens: locked if there's a PIN.
  static Future<void> start() async {
    final s = await refresh();
    locked.value = s.enabled;
  }

  static void away() => _away ??= DateTime.now();

  static void back() {
    final since = _away;
    _away = null;
    final s = status.value;
    if (!s.enabled || since == null || locked.value) return;
    if (DateTime.now().difference(since).inSeconds >= s.lockMinutes * 60) locked.value = true;
  }

  /// Returns null when right, otherwise what to show.
  static Future<String?> unlock(String pin) async {
    if (!isPin(pin)) return 'Wrong PIN';
    final r = await Rows.instance.rpc('verify_privacy_pin', {'p_pin': pin});
    if (r is Map && r['ok'] == true) {
      locked.value = false;
      return null;
    }
    final wait = (r is Map ? r['wait'] as num? : null) ?? 0;
    if (wait > 0) return 'Too many wrong tries. Try again in ${_wait(wait)}.';
    final left = (r is Map ? r['left'] as num? : null) ?? 0;
    return left > 0 && left <= 2 ? 'Wrong PIN. $left ${left == 1 ? 'try' : 'tries'} before a short wait.' : 'Wrong PIN';
  }

  /// Forgot the PIN: works within 10 minutes of signing in again.
  static Future<bool> resetAfterSignIn() async {
    final ok = await Rows.instance.rpc('reset_privacy_pin_after_sign_in') == true;
    if (ok) {
      await refresh();
      locked.value = false;
    }
    return ok;
  }
}

/// Covers [child] with the lock screen whenever the PIN is needed.
class PinGate extends StatefulWidget {
  const PinGate({super.key, required this.child, this.onSignOut});
  final Widget child;
  final VoidCallback? onSignOut;

  @override
  State<PinGate> createState() => _PinGateState();
}

class _PinGateState extends State<PinGate> with WidgetsBindingObserver {
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PinLock.start().whenComplete(() => mounted ? setState(() => _checked = true) : null);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) PinLock.away();
    if (state == AppLifecycleState.resumed) PinLock.back();
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked) return const Scaffold(backgroundColor: Colors.transparent, body: Aurora(child: Center(child: CircularProgressIndicator())));
    return ValueListenableBuilder(
      valueListenable: PinLock.locked,
      builder: (context, locked, _) => locked ? _LockScreen(onSignOut: widget.onSignOut) : widget.child,
    );
  }
}

class _LockScreen extends StatefulWidget {
  const _LockScreen({this.onSignOut});
  final VoidCallback? onSignOut;
  @override
  State<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<_LockScreen> {
  String? _error;
  bool _busy = false;
  bool _forgot = false;
  final _pad = GlobalKey<PinPadState>();

  Future<void> _submit(String pin) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    String? err;
    try {
      err = await PinLock.unlock(pin);
    } catch (_) {
      err = "Couldn't check your PIN. Check your connection and try again.";
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
    if (err != null) {
      HapticFeedback.heavyImpact();
      _pad.currentState?.shake();
    }
  }

  Future<void> _reset() async {
    bool ok = false;
    try {
      ok = await PinLock.resetAfterSignIn();
    } catch (_) {}
    if (!mounted) return;
    if (!ok) setState(() => _error = 'Sign out and sign in again first, then turn it off within 10 minutes.');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Aurora(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(children: [
                  GradientIcon('🔒', size: 64, colors: [p.accent, p.accent2]),
                  const SizedBox(height: 16),
                  Text('SelfStacker is locked', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: p.text)),
                  const SizedBox(height: 4),
                  Text('Enter your PIN', style: TextStyle(color: p.muted)),
                  const SizedBox(height: 24),
                  PinPad(key: _pad, length: PinLock.status.value.length, busy: _busy, onComplete: _submit),
                  SizedBox(
                    height: 44,
                    child: Center(child: _error == null ? null : Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: p.bad, fontSize: 13))),
                  ),
                  if (!_forgot)
                    TextButton(onPressed: () => setState(() => _forgot = true), child: const Text('Forgot your PIN?'))
                  else
                    GlassCard(
                      child: Column(children: [
                        Text('Sign out, sign in again, then tap “Turn off PIN” here within 10 minutes. Your data stays as it is.', textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 13)),
                        const SizedBox(height: 10),
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          if (widget.onSignOut != null) OutlinedButton(onPressed: widget.onSignOut, child: const Text('Sign out')),
                          const SizedBox(width: 8),
                          FilledButton(onPressed: _reset, child: const Text('Turn off PIN')),
                        ]),
                      ]),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dots and a number pad. Calls [onComplete] once [length] digits are in.
class PinPad extends StatefulWidget {
  const PinPad({super.key, required this.length, required this.onComplete, this.busy = false});
  final int length;
  final bool busy;
  final ValueChanged<String> onComplete;
  @override
  State<PinPad> createState() => PinPadState();
}

class PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  String _pin = '';
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  void shake() {
    setState(() => _pin = '');
    _shake.forward(from: 0);
  }

  void clear() => setState(() => _pin = '');

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _press(String k) {
    if (widget.busy) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (k == 'del') {
        if (_pin.isNotEmpty) _pin = _pin.substring(0, _pin.length - 1);
      } else if (_pin.length < widget.length) {
        _pin += k;
      }
    });
    if (k != 'del' && _pin.length == widget.length) {
      final v = _pin;
      Future.delayed(const Duration(milliseconds: 120), () => widget.onComplete(v));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(children: [
      AnimatedBuilder(
        animation: _shake,
        builder: (context, child) {
          final t = _shake.value;
          final dx = t == 0 ? 0.0 : 12 * (1 - t) * (((t * 8).floor().isEven) ? 1 : -1);
          return Transform.translate(offset: Offset(dx, 0), child: child);
        },
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < widget.length; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              margin: const EdgeInsets.symmetric(horizontal: 7),
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < _pin.length ? p.accent : Colors.transparent,
                border: Border.all(color: i < _pin.length ? p.accent : p.muted, width: 1.5),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 28),
      for (final row in const [
        ['1', '2', '3'],
        ['4', '5', '6'],
        ['7', '8', '9'],
        ['', '0', 'del'],
      ])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (final k in row)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: k.isEmpty
                    ? const SizedBox(width: 72, height: 72)
                    : SizedBox(
                        width: 72,
                        height: 72,
                        child: Material(
                          color: k == 'del' ? Colors.transparent : p.glass,
                          shape: CircleBorder(side: BorderSide(color: k == 'del' ? Colors.transparent : p.glassBorder)),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => _press(k),
                            child: Center(
                              child: k == 'del'
                                  ? Icon(Icons.backspace_outlined, color: p.muted)
                                  : Text(k, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w500, color: p.text)),
                            ),
                          ),
                        ),
                      ),
              ),
          ]),
        ),
    ]);
  }
}

/// Asks for a PIN in a sheet. Returns it, or null when dismissed.
Future<String?> askPin(BuildContext context, {required String title, String? hint, int? length}) => showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _AskPin(title: title, hint: hint, length: length),
    );

class _AskPin extends StatefulWidget {
  const _AskPin({required this.title, this.hint, this.length});
  final String title;
  final String? hint;
  final int? length;
  @override
  State<_AskPin> createState() => _AskPinState();
}

class _AskPinState extends State<_AskPin> {
  late int _len = widget.length ?? 4;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(widget.title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.text)),
          if (widget.hint != null) ...[const SizedBox(height: 4), Text(widget.hint!, textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 13))],
          if (widget.length == null) ...[
            const SizedBox(height: 12),
            SegmentedButton<int>(
              segments: const [ButtonSegment(value: 4, label: Text('4 digits')), ButtonSegment(value: 6, label: Text('6 digits'))],
              selected: {_len},
              onSelectionChanged: (s) => setState(() => _len = s.first),
            ),
          ],
          const SizedBox(height: 20),
          PinPad(key: ValueKey(_len), length: _len, onComplete: (v) => Navigator.pop(context, v)),
        ]),
      ),
    );
  }
}

/// The Privacy lock card in Settings.
class PinSettingsCard extends StatefulWidget {
  const PinSettingsCard({super.key});
  @override
  State<PinSettingsCard> createState() => _PinSettingsCardState();
}

class _PinSettingsCardState extends State<PinSettingsCard> {
  @override
  void initState() {
    super.initState();
    PinLock.refresh().then((_) => mounted ? setState(() {}) : null);
  }

  Future<void> _turnOn() async {
    if (!requirePro(context, 'pin')) return;
    final a = await askPin(context, title: 'Choose a PIN', hint: 'You’ll enter it when SelfStacker opens.');
    if (a == null || !mounted) return;
    final b = await askPin(context, title: 'Enter it again', length: a.length);
    if (b == null || !mounted) return;
    if (a != b) return toast(context, "Those PINs didn't match. Try again.");
    await _save(a, null, PinLock.status.value.enabled ? PinLock.status.value.lockMinutes : 1, 'Privacy lock is on');
  }

  Future<void> _change() async {
    final s = PinLock.status.value;
    final cur = await askPin(context, title: 'Current PIN', length: s.length);
    if (cur == null || !mounted) return;
    final a = await askPin(context, title: 'New PIN');
    if (a == null || !mounted) return;
    final b = await askPin(context, title: 'Enter it again', length: a.length);
    if (b == null || !mounted) return;
    if (a != b) return toast(context, "Those PINs didn't match. Try again.");
    await _save(a, cur, s.lockMinutes, 'PIN changed');
  }

  Future<void> _save(String next, String? current, int minutes, String done) async {
    try {
      final ok = await Rows.instance.rpc('set_privacy_pin', {'p_new': next, 'p_current': current, 'p_lock_minutes': minutes});
      if (!mounted) return;
      if (ok != true) return toast(context, 'Your current PIN is wrong');
      await PinLock.refresh();
      if (mounted) toast(context, done);
    } catch (e) {
      if (mounted) toast(context, '$e'.contains('wait') ? 'Too many wrong tries. Wait a few minutes.' : "Couldn't save your PIN. Please try again.");
    }
    if (mounted) setState(() {});
  }

  Future<void> _minutes(int m) async {
    if (await attempt(context, () async {
      await Rows.instance.rpc('set_privacy_lock_minutes', {'p_lock_minutes': m});
      await PinLock.refresh();
    }, done: 'Saved')) {
      if (mounted) setState(() {});
    }
  }

  Future<void> _off() async {
    final pin = await askPin(context, title: 'Enter your PIN to turn it off', length: PinLock.status.value.length);
    if (pin == null || !mounted) return;
    try {
      final ok = await Rows.instance.rpc('remove_privacy_pin', {'p_pin': pin});
      await PinLock.refresh();
      if (mounted) toast(context, ok == true ? 'Privacy lock is off' : 'Wrong PIN');
    } catch (_) {
      if (mounted) toast(context, "Couldn't turn it off. Please try again.");
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = PinLock.status.value;
    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle('Privacy lock', trailing: s.enabled ? Pill('On', color: p.good) : null),
        Text(
          s.enabled
              ? 'SelfStacker asks for your ${s.length}-digit PIN when it opens. It’s the same PIN as on the website.'
              : 'Ask for a PIN when SelfStacker opens, so someone holding your phone can’t read your journal or money.',
          style: TextStyle(color: p.muted, fontSize: 13),
        ),
        const SizedBox(height: 12),
        if (!s.enabled)
          FilledButton.icon(onPressed: _turnOn, icon: const Icon(Icons.lock_outline, size: 18), label: const Text('Set a PIN'))
        else ...[
          DropdownButtonFormField<int>(
            initialValue: lockChoices.containsKey(s.lockMinutes) ? s.lockMinutes : 0,
            decoration: const InputDecoration(labelText: 'Lock again'),
            items: [for (final e in lockChoices.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => v == null ? null : _minutes(v),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton(onPressed: _change, child: const Text('Change PIN')),
            OutlinedButton(onPressed: () => PinLock.locked.value = true, child: const Text('Lock now')),
            TextButton(onPressed: _off, style: TextButton.styleFrom(foregroundColor: p.bad), child: const Text('Turn off')),
          ]),
        ],
      ]),
    );
  }
}
