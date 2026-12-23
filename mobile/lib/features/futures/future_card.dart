import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import 'futures_calc.dart';
import 'futures_data.dart';
import 'futures_screen.dart';

/// On Today: which road you're on, once you've chosen a future. Before that,
/// an invitation you can put away.
class FutureCard extends StatefulWidget {
  const FutureCard({super.key});

  @override
  State<FutureCard> createState() => _FutureCardState();
}

class _FutureCardState extends State<FutureCard> {
  FutureProgress? _progress;
  bool _invite = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final c = await FutureStore.chosen();
      final hidden = c == null && await FutureStore.inviteHidden();
      final d = c == null ? null : await loadFutures(chosen: c);
      if (!mounted) return;
      setState(() {
        _progress = c == null ? null : progressOf(c, d!.since, d.today);
        _invite = c == null && !hidden;
      });
    } catch (_) {
      // A nicety on Today; the page itself says what went wrong.
    }
  }

  Future<void> _open() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const FuturesScreen()));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final g = _progress;
    if (g == null && !_invite) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GlassCard(
        radius: 24,
        onTap: _open,
        child: g != null
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(g.arrived ? 'THE DAY YOU CHOSE FOR IS HERE' : 'DAY ${g.day} ON THE ROAD YOU CHOSE', style: AppType.kicker(p.muted)),
                const SizedBox(height: 8),
                Text(g.says, style: AppType.serif(size: 19, color: p.text)),
                if (g.share != null) ...[const SizedBox(height: 14), RoadBar(share: g.share)],
              ])
            : Row(children: [
                const Text('🛤️', style: TextStyle(fontSize: 26)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Meet you in ${parseIso(horizons(todayIso())[2].$2).year}, twice', style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 2),
                    Text('Once if nothing changes, once if you change one thing.', style: TextStyle(color: p.muted, fontSize: 13)),
                  ]),
                ),
                IconButton(
                  tooltip: 'Hide this',
                  icon: Icon(Icons.close, size: 18, color: p.muted),
                  onPressed: () {
                    setState(() => _invite = false);
                    FutureStore.hideInvite();
                  },
                ),
              ]),
      ),
    );
  }
}
