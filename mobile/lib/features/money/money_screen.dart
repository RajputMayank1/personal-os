import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart';
import 'money_store.dart';
import 'plan_screen.dart';
import 'wealth_screen.dart';
import 'transaction_sheet.dart';

class MoneyScreen extends StatelessWidget {
  const MoneyScreen({super.key, required this.store});
  final MoneyStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final p = context.pal;
          String m(num v) => formatMoney(v, store.currency);
          return RefreshIndicator(
            onRefresh: store.load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
              PageHeader(
                title: 'Money',
                subtitle: monthLabel(store.month),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(onPressed: () => store.shiftMonth(-1), icon: const Icon(Icons.chevron_left)),
                  IconButton(onPressed: store.month == monthStart(todayIso()) ? null : () => store.shiftMonth(1), icon: const Icon(Icons.chevron_right)),
                ]),
              ),
              if (store.failed) ...[LoadError(error: store.error, onRetry: store.load), const SizedBox(height: 12)],
              GlassCard(
                child: Column(children: [
                  Row(children: [
                    Expanded(child: Stat(label: 'Income', value: m(store.income), color: p.good)),
                    Expanded(child: Stat(label: 'Spent', value: m(store.spent))),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: Stat(label: 'Net', value: m(store.net), color: store.net < 0 ? p.bad : null)),
                    Expanded(child: Stat(label: 'Savings rate', value: store.savingsRate == null ? '—' : '${(store.savingsRate! * 100).round()}%')),
                  ]),
                ]),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: FilledButton.icon(onPressed: () => _add(context, 'expense'), icon: const Icon(Icons.remove), label: const Text('Money out'))),
                const SizedBox(width: 10),
                Expanded(child: OutlinedButton.icon(onPressed: () => _add(context, 'income'), icon: const Icon(Icons.add), label: const Text('Money in'))),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _Jump(emoji: '🔁', label: 'Bills & subscriptions', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlanScreen(currency: store.currency))).then((_) => store.load()))),
                const SizedBox(width: 10),
                Expanded(child: _Jump(emoji: '🏦', label: 'Savings & net worth', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WealthScreen(currency: store.currency))))),
              ]),
              const SizedBox(height: 12),
              _Budgets(store: store),
              if (store.byCategory.isNotEmpty) ...[
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const CardTitle('Spending by category'),
                    for (final e in store.byCategory.entries)
                      _Bar(label: e.key, value: e.value, max: store.spent, text: m(e.value), color: p.accent),
                  ]),
                ),
              ],
              const SizedBox(height: 12),
              GlassCard(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const CardTitle('Transactions'),
                  if (store.loading) const LinearProgressIndicator(),
                  if (!store.loading && !store.failed && store.txns.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('Nothing this month yet.', style: TextStyle(color: p.muted))),
                  for (final t in store.txns) _TxnRow(t: t, store: store),
                ]),
              ),
            ]),
          );
        },
      );

  Future<void> _add(BuildContext context, String type) async {
    if (await showTransactionSheet(context, type: type) == true) store.load();
  }
}

class _TxnRow extends StatelessWidget {
  const _TxnRow({required this.t, required this.store});
  final Txn t;
  final MoneyStore store;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final sign = t.type == 'income' ? '+' : t.type == 'expense' ? '−' : '';
    return Dismissible(
      key: ValueKey(t.id),
      direction: DismissDirection.endToStart,
      background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 16), color: p.bad.withValues(alpha: 0.15), child: Icon(Icons.delete_outline, color: p.bad)),
      onDismissed: (_) async {
        final messenger = ScaffoldMessenger.of(context);
        store.txns.remove(t);
        try {
          await Api.instance.deleteTransaction(t.id);
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: const Text('Deleted'), persist: false, action: SnackBarAction(label: 'Undo', onPressed: () => _putBack(messenger))));
        } catch (e) {
          if (context.mounted) toast(context, friendlyError(e));
        }
        store.load();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(10)),
            child: Text(_icon(t), style: const TextStyle(fontSize: 18)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.description ?? t.category ?? 'Transfer', style: TextStyle(fontWeight: FontWeight.w500, color: p.text)),
              Text('${t.category ?? 'Transfer'} · ${parseIso(t.date).day} ${monthNames[parseIso(t.date).month - 1].substring(0, 3)}', style: TextStyle(fontSize: 12, color: p.muted)),
            ]),
          ),
          Text('$sign${formatMoney(t.amount, store.currency)}', style: TextStyle(fontWeight: FontWeight.w600, color: t.type == 'income' ? p.good : p.text)),
        ]),
      ),
    );
  }

  /// Undo for a swipe: the same transaction, added again.
  Future<void> _putBack(ScaffoldMessengerState messenger) async {
    try {
      await Api.instance.addTransaction(type: t.type, amount: t.amount, date: t.date, accountId: t.accountId, category: t.category, description: t.description);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
    store.load();
  }

  static String _icon(Txn t) => switch (t.category) {
        'Food' => '🍽️',
        'Shopping' => '🛍️',
        'Travel' => '🚕',
        'Fuel' => '⛽',
        'Bills' => '🧾',
        'Rent' => '🏠',
        'Education' => '🎓',
        'Health' => '💊',
        'Entertainment' => '🎬',
        'Family' => '👨‍👩‍👧',
        'Personal' => '💇',
        'Salary' || 'Professional' || 'Business' || 'Other income' => '💰',
        null => '🔁',
        _ => '💸',
      };
}

class _Bar extends StatelessWidget {
  const _Bar({required this.label, required this.value, required this.max, required this.text, required this.color, this.marker});
  final String label;
  final num value;
  final num max;
  final String text;
  final Color color;
  final double? marker;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final f = max <= 0 ? 0.0 : (value / max).clamp(0, 1).toDouble();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: p.text, fontSize: 13))),
          Text(text, style: TextStyle(color: p.muted, fontSize: 13)),
        ]),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (context, c) => Stack(children: [
            Container(height: 8, decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(4))),
            AnimatedContainer(duration: const Duration(milliseconds: 300), height: 8, width: c.maxWidth * f, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4))),
            if (marker != null) Positioned(left: (c.maxWidth * marker!).clamp(0, c.maxWidth - 2), child: Container(width: 2, height: 8, color: p.text.withValues(alpha: 0.5))),
          ]),
        ),
      ]),
    );
  }
}

class _Budgets extends StatelessWidget {
  const _Budgets({required this.store});
  final MoneyStore store;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final sorted = [...store.budgets]..sort((a, b) => a.category == null ? -1 : b.category == null ? 1 : a.category!.compareTo(b.category!));
    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle('Budgets', trailing: TextButton(onPressed: () => _edit(context), child: const Text('Set'))),
        if (sorted.isEmpty) Text('Set a monthly limit for all spending or one category.', style: TextStyle(color: p.muted)),
        for (final b in sorted)
          GestureDetector(
            onLongPress: () => _remove(context, b),
            child: () {
              final used = store.spentFor(b);
              final ratio = used / b.limit;
              final color = ratio >= 1 ? p.bad : ratio >= store.monthPace + 0.1 ? p.warn : p.good;
              return _Bar(
                label: b.category ?? 'All spending',
                value: used,
                max: b.limit,
                marker: store.monthPace,
                color: color,
                text: '${formatMoney(used, store.currency)} of ${formatMoney(b.limit, store.currency)}',
              );
            }(),
          ),
      ]),
    );
  }

  Future<void> _remove(BuildContext context, Budget b) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove the ${b.category ?? 'overall'} budget?'),
        content: const Text('Your transactions stay as they are.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    if (await attempt(context, () => Api.instance.deleteBudget(b.id))) store.load();
  }

  Future<void> _edit(BuildContext context) async {
    String? category;
    final limit = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Monthly budget'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String?>(
              initialValue: category,
              decoration: const InputDecoration(labelText: 'For'),
              items: [const DropdownMenuItem<String?>(value: null, child: Text('All spending')), for (final c in expenseCategories) DropdownMenuItem<String?>(value: c, child: Text(c))],
              onChanged: (v) => set(() => category = v),
            ),
            const SizedBox(height: 12),
            TextField(controller: limit, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Limit a month')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    final v = num.tryParse(limit.text.trim());
    if (saved != true || v == null || v <= 0) return;
    try {
      await Api.instance.setBudget(category, v);
      store.load();
    } catch (e) {
      if (context.mounted) toast(context, friendlyError(e));
    }
  }
}

class _Jump extends StatelessWidget {
  const _Jump({required this.emoji, required this.label, required this.onTap});
  final String emoji;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GlassCard(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Text(emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: TextStyle(color: context.pal.text, fontWeight: FontWeight.w600, fontSize: 13))),
        ]),
      );
}
