import 'package:flutter/material.dart';

import '../../core/glass.dart';
import '../../core/theme.dart';
import 'cairn_calc.dart';
import 'cairn_stack.dart';

/// A one-second "stone drop" after the check-in: today's cairn as it was,
/// then the habits you just ticked land on top. Closes by itself.
Future<void> showCairnDrop(BuildContext context, {required CairnDay before, required CairnDay after}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withValues(alpha: 0.12),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, _, _) => _CairnDrop(before: before, after: after),
    transitionBuilder: (_, a, _, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
  );
}

class _CairnDrop extends StatefulWidget {
  const _CairnDrop({required this.before, required this.after});
  final CairnDay before;
  final CairnDay after;

  @override
  State<_CairnDrop> createState() => _CairnDropState();
}

class _CairnDropState extends State<_CairnDrop> {
  late CairnDay _day = widget.before;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 220), () {
      if (mounted) setState(() => _day = widget.after);
    });
    Future.delayed(const Duration(milliseconds: 1300), () {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final added = widget.after.stones.length - widget.before.stones.length;
    return Center(
      child: SizedBox(
        width: 220,
        child: GlassCard(
          radius: 24,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          onTap: () => Navigator.of(context).maybePop(),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            CairnStack(stones: _day.stones, complete: _day == widget.after && widget.after.complete, height: 150, scale: 1.5),
            Container(height: 1, margin: const EdgeInsets.only(bottom: 12), color: p.text.withValues(alpha: 0.10)),
            Text(
              widget.after.complete ? 'Cairn complete' : added == 1 ? 'One stone added' : '$added stones added',
              style: TextStyle(fontWeight: FontWeight.w600, color: p.text, fontSize: 15),
            ),
            const SizedBox(height: 2),
            Text("Today's cairn: ${widget.after.stones.length}", style: TextStyle(color: p.muted, fontSize: 12, fontFeatures: AppType.tabular)),
          ]),
        ),
      ),
    );
  }
}
