import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../pro/pro_gate.dart';

const _providers = [
  ('strava', 'Strava', 'Runs, rides, walks, swims and other workouts', Icons.directions_run),
  ('fitbit', 'Fitbit', 'Steps, sleep, weight, heart readings and workouts (through Google Health)', Icons.watch_outlined),
];

String _ago(String iso) {
  final t = DateTime.tryParse(iso);
  if (t == null) return '';
  final mins = DateTime.now().difference(t).inMinutes;
  if (mins < 1) return 'just now';
  if (mins < 60) return '$mins min ago';
  final h = (mins / 60).round();
  if (h < 24) return '$h hour${h == 1 ? '' : 's'} ago';
  final d = (h / 24).round();
  return '$d day${d == 1 ? '' : 's'} ago';
}

/// Connected apps: Strava and Fitbit bring in workouts, steps, sleep and
/// weight on their own. Signing in to them happens on the website (that's
/// where their sign-in sends you back to); syncing and disconnecting work here.
class ConnectionsScreen extends StatefulWidget {
  const ConnectionsScreen({super.key});

  @override
  State<ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends State<ConnectionsScreen> with Loader, WidgetsBindingObserver {
  Map<String, Map<String, dynamic>> _conns = {};
  List<Map<String, dynamic>> _workouts = [];
  String? _busy;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from connecting in the browser: show what came in.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) reload();
  }

  @override
  Future<void> fetch() async {
    final r = await Future.wait([
      Rows.instance.list('app_connections'),
      Rows.instance.list('synced_workouts', order: 'done_on', ascending: false, limit: 15),
    ]);
    _conns = {for (final c in r[0]) '${c['provider']}': c};
    _workouts = r[1];
  }

  Future<void> _connect() async {
    final ok = await launchUrl(Uri.parse('${Config.siteUrl}/connections'), mode: LaunchMode.externalApplication);
    if (!ok && mounted) toast(context, "Couldn't open the browser.");
  }

  Future<void> _sync(String provider) async {
    setState(() => _busy = provider);
    final r = await Server.call('sync-app', {'provider': provider});
    if (!mounted) return;
    setState(() => _busy = null);
    toast(context, '${r['ok'] == true ? r['message'] ?? 'Synced' : r['error'] ?? "Couldn't sync. Please try again."}');
    if (r['ok'] == true) reload();
  }

  Future<void> _disconnect(String provider, String name) async {
    var remove = false;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('Disconnect $name?'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Nothing new will come in. Steps, sleep, weight and heart readings already brought in stay.'),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: remove,
              onChanged: (v) => set(() => remove = v == true),
              title: Text('Also remove workouts from $name'),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Disconnect')),
          ],
        ),
      ),
    );
    if (go != true || !mounted) return;
    setState(() => _busy = provider);
    final r = await Server.call('disconnect-app', {'provider': provider, 'removeWorkouts': remove});
    if (!mounted) return;
    setState(() => _busy = null);
    toast(context, '${r['ok'] == true ? 'Disconnected' : r['error'] ?? "Couldn't disconnect. Please try again."}');
    reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AreaPage(
      title: 'Connected apps',
      body: ProGate(
        feature: 'connections',
        detail: 'Bring in workouts from Strava, and steps, sleep, weight, heart readings and workouts from Fitbit, automatically.',
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: reload,
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 60), children: [
                  Text('Your workouts, steps, sleep and weight, brought in automatically.', style: TextStyle(color: p.muted, fontSize: 13)),
                  const SizedBox(height: 12),
                  for (final (id, name, brings, icon) in _providers) ...[
                    _card(p, id, name, brings, icon),
                    const SizedBox(height: 12),
                  ],
                  GlassCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const CardTitle('How synced data is used'),
                      for (final t in [
                        'Steps, sleep and weight go into each day on Health, Today and History. They fill gaps and never overwrite what you typed (steps take the higher number).',
                        'Heart rate variability and resting heart rate from Fitbit feed your readiness on the Dashboard.',
                        'Workouts are listed below. If you have a fitness goal, a synced workout ticks that day off, and it counts in Patterns and your monthly report.',
                        "Only what's listed is read. Nothing is ever posted to your Strava or Fitbit.",
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('•  ', style: TextStyle(color: p.muted)),
                            Expanded(child: Text(t, style: TextStyle(color: p.muted, fontSize: 13))),
                          ]),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  GlassCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const CardTitle('Synced workouts'),
                      if (_workouts.isEmpty)
                        Text('No synced workouts yet. Connect an app above. Workouts from the last 30 days come in straight away, new ones within the hour.', style: TextStyle(color: p.muted, fontSize: 13)),
                      for (final w in _workouts)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${w['name'] ?? w['kind']}', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            [
                              '${w['kind']}',
                              if (w['duration_min'] != null) '${w['duration_min']} min',
                              if (w['distance_m'] != null && (w['distance_m'] as num) > 0) '${((w['distance_m'] as num) / 1000).toStringAsFixed(1)} km',
                              if (w['calories'] != null) '${w['calories']} kcal',
                            ].join(' · '),
                            style: TextStyle(color: p.muted, fontSize: 12),
                          ),
                          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text(shortDate('${w['done_on']}'), style: TextStyle(color: p.text, fontSize: 12)),
                            Text(w['provider'] == 'strava' ? 'Strava' : 'Fitbit', style: TextStyle(color: p.muted, fontSize: 11)),
                          ]),
                        ),
                    ]),
                  ),
                ]),
              ),
      ),
    );
  }

  Widget _card(Palette p, String id, String name, String brings, IconData icon) {
    final c = _conns[id];
    final busy = _busy == id;
    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: p.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(name, style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 16)),
                if (c != null) ...[const SizedBox(width: 8), Pill(c['last_error'] != null ? 'Needs attention' : 'Connected', color: c['last_error'] != null ? p.bad : p.good)],
              ]),
              Text(brings, style: TextStyle(color: p.muted, fontSize: 12)),
            ]),
          ),
        ]),
        if (c != null) ...[
          const SizedBox(height: 8),
          if (c['last_error'] != null) Text('${c['last_error']}', style: TextStyle(color: p.bad, fontSize: 12)),
          Text(c['last_sync_at'] != null ? 'Last synced ${_ago('${c['last_sync_at']}')} · syncs about once an hour' : 'First sync in progress', style: TextStyle(color: p.muted, fontSize: 12)),
        ],
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, children: [
          if (c == null)
            FilledButton.icon(onPressed: _connect, icon: const Icon(Icons.open_in_new, size: 16), label: Text('Connect $name'))
          else ...[
            FilledButton.tonal(onPressed: busy ? null : () => _sync(id), child: Text(busy ? 'Working…' : 'Sync now')),
            if (c['last_error'] != null) OutlinedButton(onPressed: _connect, child: const Text('Connect again')),
            TextButton(onPressed: busy ? null : () => _disconnect(id, name), child: const Text('Disconnect')),
          ],
        ]),
        if (c == null) ...[
          const SizedBox(height: 6),
          Text('Opens SelfStacker in your browser to sign in to $name. Come back here when it says connected.', style: TextStyle(color: p.muted, fontSize: 11)),
        ],
      ]),
    );
  }
}
