import 'package:flutter/material.dart';

import '../../core/glass.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../pro/pro_screen.dart';
import 'streaks.dart';

/// Settings > Streaks: the freeze allowance and streak protection (Pro).
class StreakSettingsCard extends StatefulWidget {
  const StreakSettingsCard({super.key});
  @override
  State<StreakSettingsCard> createState() => _StreakSettingsCardState();
}

class _StreakSettingsCardState extends State<StreakSettingsCard> {
  bool? _on;

  @override
  void initState() {
    super.initState();
    Rows.instance.list('user_settings').then((r) {
      if (mounted) setState(() => _on = r.isEmpty || r.first['auto_freeze'] != false);
    }).catchError((_) {});
  }

  Future<void> _set(bool v) async {
    setState(() => _on = v);
    final ok = await attempt(context, () => Rows.instance.update('user_settings', {}, {'auto_freeze': v}), done: v ? 'Streak protection is on' : 'Streak protection is off');
    if (!ok && mounted) setState(() => _on = !v);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return ValueListenableBuilder(
      valueListenable: Pro.state,
      builder: (context, pro, _) => GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const CardTitle('Streaks'),
          Text(
            'Missed a day? A freeze keeps the streak going. You get ${habitFreezes()} a month for each habit and ${checkinFreezes()} for your daily check-in${pro.pro ? '' : '; Pro has more'}.',
            style: TextStyle(color: p.muted, fontSize: 13),
          ),
          const SizedBox(height: 6),
          if (pro.pro)
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _on ?? true,
              onChanged: _on == null ? null : _set,
              title: Text('Streak protection', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
              subtitle: Text('When you miss a day, use a freeze for it automatically (only when it saves a streak, and never for a day you marked as skipped).', style: TextStyle(color: p.muted, fontSize: 12)),
            )
          else
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProScreen())),
              child: const Text('Streak protection saves missed days by itself. Part of Pro.'),
            ),
        ]),
      ),
    );
  }
}
