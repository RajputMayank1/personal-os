import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/prefs.dart';
import '../../core/reminders.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../backup/data_screen.dart';
import '../pin/pin_lock.dart';
import '../pro/pro_screen.dart';
import '../streaks/streak_settings.dart';
import '../voice/voice_inbox.dart';

const _currencies = {'INR': '₹ Indian rupee', 'USD': '\$ US dollar', 'EUR': '€ Euro', 'GBP': '£ British pound', 'AED': 'AED UAE dirham', 'SGD': 'S\$ Singapore dollar', 'AUD': 'A\$ Australian dollar', 'CAD': 'C\$ Canadian dollar', 'JPY': '¥ Japanese yen'};
const _zones = {
  'Asia/Kolkata': 'India (IST)',
  'Asia/Dubai': 'Dubai',
  'Asia/Singapore': 'Singapore',
  'Asia/Tokyo': 'Tokyo',
  'Europe/London': 'London',
  'Europe/Berlin': 'Berlin',
  'America/New_York': 'New York',
  'America/Chicago': 'Chicago',
  'America/Los_Angeles': 'Los Angeles',
  'Australia/Sydney': 'Sydney',
};

/// Profile, appearance, daily goals, which areas show, and the account.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.onSignOut});
  final VoidCallback? onSignOut;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with Loader {
  Map<String, dynamic> _profile = {};
  Map<String, dynamic> _settings = {};
  ReminderSettings _rem = ReminderSettings();

  @override
  Future<void> fetch() async {
    final r = await Future.wait([Rows.instance.list('profiles'), Rows.instance.list('user_settings')]);
    _profile = r[0].isEmpty ? {} : r[0].first;
    _settings = r[1].isEmpty ? {} : r[1].first;
    _rem = await Reminders.settings();
  }

  Future<void> _setReminder(void Function(ReminderSettings) change) async {
    final wasAny = _rem.any;
    change(_rem);
    if (_rem.any && !wasAny && Reminders.supported && !await Reminders.requestPermission()) {
      if (mounted) toast(context, 'Allow notifications for SelfStacker in your phone settings to get reminders.');
    }
    await _rem.save();
    setState(() {});
    await Reminders.reschedule();
  }

  Future<String?> _pickTime(String current) async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(current.substring(0, 2)), minute: int.parse(current.substring(3, 5))));
    return t == null ? null : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  Widget _remindersCard(BuildContext context) {
    final p = context.pal;
    Widget row(String emoji, String title, String sub, bool on, ValueChanged<bool> set, {String? time, ValueChanged<String>? setTime}) => SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          dense: true,
          secondary: Text(emoji, style: const TextStyle(fontSize: 20)),
          title: Row(children: [
            Text(title, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
            if (time != null && on) ...[
              const SizedBox(width: 8),
              ActionChip(
                visualDensity: VisualDensity.compact,
                label: Text(time),
                onPressed: () async {
                  final t = await _pickTime(time);
                  if (t != null) setTime!(t);
                },
              ),
            ],
          ]),
          subtitle: Text(sub, style: TextStyle(color: p.muted, fontSize: 12)),
          value: on,
          onChanged: set,
        );
    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const CardTitle('Reminders'),
        Text(
          Reminders.supported ? 'Scheduled on this phone, so they work offline.' : 'Reminders work in the Android and iPhone app.',
          style: TextStyle(color: p.muted, fontSize: 12),
        ),
        const SizedBox(height: 4),
        row('🌙', 'Check-in', 'Every evening', _rem.checkin, (v) => _setReminder((r) => r.checkin = v), time: _rem.checkinTime, setTime: (t) => _setReminder((r) => r.checkinTime = t)),
        row('✅', 'Habits', 'Every morning', _rem.habits, (v) => _setReminder((r) => r.habits = v), time: _rem.habitsTime, setTime: (t) => _setReminder((r) => r.habitsTime = t)),
        row('🔁', 'Bills', 'At 9:00 on the day a bill is due', _rem.bills, (v) => _setReminder((r) => r.bills = v)),
        row('📋', 'Tasks', 'At the time a task is due', _rem.tasks, (v) => _setReminder((r) => r.tasks = v)),
      ]),
    );
  }

  Future<void> _editProfile() async {
    final v = await showFormSheet(context, title: 'Profile', fields: [
      const FormFieldSpec('display_name', 'Username', hint: 'What should we call you?'),
      const FormFieldSpec('currency', 'Currency', kind: FieldKind.choice, options: _currencies),
      FormFieldSpec('timezone', 'Time zone', kind: FieldKind.choice, options: {..._zones, if (_profile['timezone'] != null && !_zones.containsKey(_profile['timezone'])) '${_profile['timezone']}': '${_profile['timezone']}'}),
    ], initial: {
      'display_name': _profile['display_name'],
      'currency': (_profile['currency'] as String?)?.trim() ?? 'INR',
      'timezone': _profile['timezone'] ?? 'Asia/Kolkata',
    });
    if (v == null || !mounted) return;
    if (await attempt(context, () => Rows.instance.update('profiles', {}, v), done: 'Saved. Some screens update next time you open them.')) {
      AppClock.setZone(v['timezone'] as String?);
      reload();
    }
  }

  /// Change just the username (profiles.display_name): shown on Today, in the menu and on share cards.
  Future<void> _editUsername() async {
    final current = (_profile['display_name'] as String?)?.trim();
    final v = await showFormSheet(context, title: 'Change username', saveLabel: 'Save username', fields: const [
      FormFieldSpec('display_name', 'Username', required: true, hint: 'Up to 40 characters'),
    ], initial: {'display_name': current});
    if (v == null || !mounted) return;
    final name = '${v['display_name']}'.trim();
    if (name.length > 40) return toast(context, 'Keep your username to 40 characters or fewer.');
    if (name == current) return;
    if (await attempt(context, () => Rows.instance.update('profiles', {}, {'display_name': name}), done: 'Username changed')) reload();
  }

  Future<void> _editGoals() async {
    final s = _settings;
    final v = await showFormSheet(context, title: 'Daily goals', fields: const [
      FormFieldSpec('water_goal_ml', 'Water', kind: FieldKind.number, suffix: 'ml', min: 250, max: 10000, decimals: false),
      FormFieldSpec('steps_goal', 'Steps', kind: FieldKind.number, min: 500, max: 100000, decimals: false),
      FormFieldSpec('sleep_h', 'Sleep', kind: FieldKind.number, suffix: 'hours', min: 3, max: 14),
      FormFieldSpec('deep_work_goal_min', 'Deep work', kind: FieldKind.number, suffix: 'min', min: 0, max: 960, decimals: false),
      FormFieldSpec('calorie_goal', 'Calories', kind: FieldKind.number, suffix: 'kcal', min: 500, max: 10000, decimals: false),
      FormFieldSpec('protein_goal_g', 'Protein', kind: FieldKind.number, suffix: 'g', min: 10, max: 500, decimals: false),
      FormFieldSpec('caffeine_limit_mg', 'Caffeine limit', kind: FieldKind.number, suffix: 'mg', min: 0, max: 2000, decimals: false),
      FormFieldSpec('weight_goal_kg', 'Goal weight', kind: FieldKind.number, suffix: 'kg', min: 20, max: 400),
    ], initial: {
      for (final k in ['water_goal_ml', 'steps_goal', 'deep_work_goal_min', 'calorie_goal', 'protein_goal_g', 'caffeine_limit_mg', 'weight_goal_kg']) k: s[k],
      'sleep_h': s['sleep_goal_min'] == null ? null : asNum(s['sleep_goal_min']) / 60,
    });
    if (v == null || !mounted) return;
    final h = v.remove('sleep_h') as num?;
    v['sleep_goal_min'] = h == null ? null : (h * 60).round();
    // Columns with a default can't be emptied; leave them as they were.
    v.removeWhere((k, val) => val == null && k != 'weight_goal_kg' && k != 'calorie_goal' && k != 'protein_goal_g');
    if (await attempt(context, () => Rows.instance.update('user_settings', {}, v), done: 'Goals saved')) reload();
  }

  Future<void> _toggle(String id, bool on) async {
    final h = {...Prefs.hidden.value};
    on ? h.remove(id) : h.add(id);
    await attempt(context, () => Prefs.setHidden(h));
  }

  Future<void> _password() async {
    final v = await showFormSheet(context, title: 'Change password', saveLabel: 'Change password', fields: const [
      FormFieldSpec('password', 'New password', kind: FieldKind.secret, required: true, hint: 'At least 8 characters'),
      FormFieldSpec('again', 'Type it again', kind: FieldKind.secret, required: true),
    ]);
    if (v == null || !mounted) return;
    final pw = '${v['password']}';
    if (pw.length < 8) return toast(context, 'Use at least 8 characters.');
    if (pw != v['again']) return toast(context, "Those passwords didn't match.");
    try {
      await Supabase.instance.client.auth.updateUser(UserAttributes(password: pw));
      if (mounted) toast(context, 'Password changed');
    } on AuthException catch (e) {
      if (!mounted) return;
      toast(context, RegExp('reauthenticat|recent', caseSensitive: false).hasMatch(e.message) ? 'For safety, sign out and back in, then try again.' : e.message);
    } catch (_) {
      if (mounted) toast(context, "Couldn't change it. Please try again.");
    }
  }

  void _web(String path) => launchUrl(Uri.parse('https://selfstacker.com$path'), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final email = Config.demo ? 'demo@selfstacker.com' : Supabase.instance.client.auth.currentUser?.email ?? '';
    final name = (_profile['display_name'] as String?)?.trim();
    final s = _settings;
    String g(String k, String unit) => s[k] == null ? '–' : '${formatCount(asNum(s[k]))}$unit';

    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Expanded(child: Text(label, style: TextStyle(color: p.muted))),
            Text(value, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
          ]),
        );

    return AreaPage(
      title: 'Settings',
      body: loading
          ? waiting
          : RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 48), children: [
                GlassCard(
                  onTap: _editProfile,
                  child: Row(children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: p.accentSoft,
                      child: Text((name?.isNotEmpty ?? false) ? name!.characters.first.toUpperCase() : '🙂', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: p.accent)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text((name?.isNotEmpty ?? false) ? name! : 'Add your name', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.text)),
                        Text(email, style: TextStyle(color: p.muted, fontSize: 12)),
                        const SizedBox(height: 6),
                        Wrap(spacing: 6, children: [
                          Pill((_profile['currency'] as String?)?.trim() ?? 'INR'),
                          Pill(_zones[_profile['timezone']] ?? '${_profile['timezone'] ?? 'Asia/Kolkata'}', color: p.accent2),
                        ]),
                      ]),
                    ),
                    Icon(Icons.edit_outlined, color: p.muted, size: 20),
                  ]),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProScreen())),
                  child: Row(children: [
                    const GradientIcon('✦', colors: [Color(0xFF7048E8), Color(0xFFAE3EC9)], size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('SelfStacker Pro', style: TextStyle(fontWeight: FontWeight.w700, color: p.text)),
                        Text('Coach, AI, streak protection and more. No ads, ever.', style: TextStyle(color: p.muted, fontSize: 12)),
                      ]),
                    ),
                    Icon(Icons.chevron_right, color: p.muted),
                  ]),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const CardTitle('Appearance'),
                    ValueListenableBuilder(
                      valueListenable: Prefs.themeMode ?? ValueNotifier(ThemeMode.system),
                      builder: (context, mode, _) => SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<ThemeMode>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_outlined, size: 18), label: Text('Auto')),
                            ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_outlined, size: 18), label: Text('Light')),
                            ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_outlined, size: 18), label: Text('Dark')),
                          ],
                          selected: {mode},
                          onSelectionChanged: (sel) => attempt(context, () => Prefs.setTheme(sel.first)),
                        ),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  onTap: _editGoals,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Expanded(child: CardTitle('Daily goals')),
                      Text('Edit', style: TextStyle(color: p.accent, fontWeight: FontWeight.w600)),
                    ]),
                    row('💧 Water', g('water_goal_ml', ' ml')),
                    row('👟 Steps', g('steps_goal', '')),
                    row('😴 Sleep', s['sleep_goal_min'] == null ? '–' : '${(asNum(s['sleep_goal_min']) / 60).toStringAsFixed(1).replaceAll('.0', '')} h'),
                    row('🧠 Deep work', g('deep_work_goal_min', ' min')),
                    row('🔥 Calories', g('calorie_goal', ' kcal')),
                    row('🍗 Protein', g('protein_goal_g', ' g')),
                    row('☕ Caffeine limit', g('caffeine_limit_mg', ' mg')),
                    row('⚖️ Goal weight', g('weight_goal_kg', ' kg')),
                  ]),
                ),
                const SizedBox(height: 12),
                _remindersCard(context),
                const SizedBox(height: 12),
                const PinSettingsCard(),
                const SizedBox(height: 12),
                const StreakSettingsCard(),
                const SizedBox(height: 12),
                const VoiceAssistantCard(),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const CardTitle('Areas'),
                    Text('Switch off what you don\'t use. Your data stays and comes back when you switch it on.', style: TextStyle(color: p.muted, fontSize: 12)),
                    const SizedBox(height: 6),
                    ValueListenableBuilder(
                      valueListenable: Prefs.hidden,
                      builder: (context, hidden, _) => Column(children: [
                        for (final (id, emoji, label, blurb) in modules)
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            secondary: Text(emoji, style: const TextStyle(fontSize: 20)),
                            title: Text(label, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                            subtitle: Text(blurb, style: TextStyle(color: p.muted, fontSize: 12)),
                            value: !hidden.contains(id),
                            onChanged: (on) => _toggle(id, on),
                          ),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const CardTitle('Account'),
                    _Link(icon: Icons.badge_outlined, label: 'Change username', external: false, onTap: _editUsername),
                    _Link(icon: Icons.download_outlined, label: 'Your data: export, backup and restore', external: false, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DataScreen(email: email)))),
                    if (!Config.demo) _Link(icon: Icons.password_outlined, label: 'Change password', external: false, onTap: _password),
                    _Link(icon: Icons.language, label: 'Open SelfStacker on the web', onTap: () => _web('')),
                    _Link(icon: Icons.privacy_tip_outlined, label: 'Privacy policy', onTap: () => _web('/privacy')),
                    _Link(icon: Icons.delete_outline, label: 'Delete account', color: p.bad, onTap: () => _web('/delete-account')),
                  ]),
                ),
                const SizedBox(height: 16),
                FilledButton.tonalIcon(
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onSignOut?.call();
                  },
                  icon: const Icon(Icons.logout),
                  label: const Text('Sign out'),
                ),
                const SizedBox(height: 16),
                Center(child: Text('SelfStacker 2.0 · made with care', style: TextStyle(color: p.muted, fontSize: 12))),
              ]),
            ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link({required this.icon, required this.label, required this.onTap, this.color, this.external = true});
  final bool external;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(icon, color: color ?? p.muted),
      title: Text(label, style: TextStyle(color: color ?? p.text, fontWeight: FontWeight.w500)),
      trailing: Icon(external ? Icons.open_in_new : Icons.chevron_right, size: external ? 16 : 20, color: p.muted),
      onTap: onTap,
    );
  }
}
