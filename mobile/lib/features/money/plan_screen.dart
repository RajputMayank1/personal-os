import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';

const _freq = {'weekly': 'Weekly', 'monthly': 'Monthly', 'yearly': 'Yearly'};

/// Rent, EMIs, subscriptions, salary: added on their date, or waiting for
/// Paid / Skip. Plus the monthly savings target.
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key, required this.currency});
  final String currency;
  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> with Loader {
  List<Map<String, dynamic>> _rules = [];
  List<Account> _accounts = [];
  num? _target;

  @override
  Future<void> fetch() async {
    final r = await Future.wait([
      Rows.instance.list('recurring_rules', order: 'next_due'),
      Api.instance.accounts(),
      Rows.instance.list('profiles'),
    ]);
    _rules = r[0] as List<Map<String, dynamic>>;
    _accounts = r[1] as List<Account>;
    final prof = r[2] as List<Map<String, dynamic>>;
    _target = prof.isEmpty ? null : asNumOrNull(prof.first['monthly_savings_target']);
  }

  String _m(num v) => formatMoney(v, widget.currency);

  num _monthly(Map<String, dynamic> r) => switch (r['frequency']) { 'weekly' => asNum(r['amount']) * 52 / 12, 'yearly' => asNum(r['amount']) / 12, _ => asNum(r['amount']) };

  Future<void> _edit([Map<String, dynamic>? rule]) async {
    if (_accounts.isEmpty) {
      await Api.instance.addAccount('Cash', 'cash');
      _accounts = await Api.instance.accounts();
    }
    if (!mounted) return;
    final v = await showFormSheet(
      context,
      title: rule == null ? 'New recurring payment' : 'Edit ${rule['name']}',
      initial: rule ?? {'type': 'expense', 'frequency': 'monthly', 'next_due': todayIso(), 'auto_add': true, 'account_id': _accounts.first.id, 'category': 'Bills'},
      fields: [
        const FormFieldSpec('name', 'Name', required: true, hint: 'Rent, Netflix, Salary'),
        const FormFieldSpec('type', 'Money', kind: FieldKind.choice, options: {'expense': 'Out', 'income': 'In'}, required: true),
        FormFieldSpec('amount', 'Amount', kind: FieldKind.number, required: true, min: 0.01, max: 1e11, suffix: widget.currency),
        FormFieldSpec('category', 'Category', kind: FieldKind.choice, required: true, options: {for (final c in [...expenseCategories, ...incomeCategories]) c: c}),
        FormFieldSpec('account_id', 'Account', kind: FieldKind.choice, required: true, options: {for (final a in _accounts) a.id: a.name}),
        const FormFieldSpec('frequency', 'Repeats', kind: FieldKind.choice, options: _freq, required: true),
        const FormFieldSpec('next_due', 'Next date', kind: FieldKind.date, required: true),
        const FormFieldSpec('auto_add', 'Add it automatically', kind: FieldKind.toggle, hint: 'Off: it waits for you to tap Paid or Skip'),
        const FormFieldSpec('is_subscription', 'Subscription', kind: FieldKind.toggle),
      ],
      onDelete: rule == null ? null : () => Rows.instance.delete('recurring_rules', {'id': rule['id']}),
    );
    if (v == null || !mounted) return reload();
    v['anchor_day'] = parseIso(v['next_due'] as String).day;
    v['name'] = (v['name'] as String).length > 60 ? (v['name'] as String).substring(0, 60) : v['name'];
    v['auto_add'] = v['auto_add'] == true;
    v['is_subscription'] = v['is_subscription'] == true;
    final ok = await attempt(context, () => rule == null ? Rows.instance.insert('recurring_rules', v) : Rows.instance.update('recurring_rules', {'id': rule['id']}, v));
    if (ok) {
      try {
        await Rows.instance.rpc('generate_due_recurring_now');
      } catch (_) {}
      reload();
    }
  }

  Future<void> _setTarget() async {
    final v = await showFormSheet(context, title: 'Monthly savings target', initial: {'t': _target}, fields: [FormFieldSpec('t', 'Save each month', kind: FieldKind.number, suffix: widget.currency, min: 0, max: 1e11)]);
    if (v == null || !mounted) return;
    if (await attempt(context, () => Rows.instance.update('profiles', {}, {'monthly_savings_target': v['t']}))) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final today = todayIso();
    final active = _rules.where((r) => r['paused'] != true).toList();
    final subs = active.where((r) => r['is_subscription'] == true && r['type'] == 'expense').toList();
    final subMonthly = subs.fold<num>(0, (s, r) => s + _monthly(r));
    final waiting = active.where((r) => r['auto_add'] != true && (r['next_due'] as String).compareTo(addDays(today, 7)) <= 0).toList();
    final out = active.where((r) => r['type'] == 'expense').fold<num>(0, (s, r) => s + _monthly(r));
    final inn = active.where((r) => r['type'] == 'income').fold<num>(0, (s, r) => s + _monthly(r));
    return AreaPage(
      title: 'Bills & subscriptions',
      fab: AddFab(onPressed: _edit),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
                GlassCard(
                  child: Row(children: [
                    Expanded(child: Stat(label: 'Fixed out / month', value: _m(out.round()))),
                    Expanded(child: Stat(label: 'Fixed in / month', value: _m(inn.round()), color: p.good)),
                  ]),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  onTap: _setTarget,
                  child: Row(children: [
                    const GradientIcon('🎯'),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Monthly savings target', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                        Text(_target == null || _target == 0 ? 'Tap to set one' : _m(_target!), style: TextStyle(color: p.muted, fontSize: 13)),
                      ]),
                    ),
                    Icon(Icons.edit_outlined, color: p.muted, size: 18),
                  ]),
                ),
                if (waiting.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  GlassCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const CardTitle('Due soon'),
                      for (final r in waiting)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(r['name'], style: TextStyle(color: p.text, fontWeight: FontWeight.w500)),
                                Text('${_m(asNum(r['amount']))} · ${_due(r['next_due'], today)}', style: TextStyle(color: (r['next_due'] as String).compareTo(today) < 0 ? p.bad : p.muted, fontSize: 12)),
                              ]),
                            ),
                            TextButton(onPressed: () async {
                              if (await attempt(context, () => Rows.instance.rpc('skip_recurring', {'p_rule': r['id']}), done: 'Skipped')) reload();
                            }, child: const Text('Skip')),
                            FilledButton(
                              style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                              onPressed: () async {
                                if (await attempt(context, () => Rows.instance.rpc('confirm_recurring', {'p_rule': r['id']}), done: r['type'] == 'income' ? 'Received' : 'Paid')) reload();
                              },
                              child: Text(r['type'] == 'income' ? 'Got it' : 'Paid'),
                            ),
                          ]),
                        ),
                    ]),
                  ),
                ],
                if (subs.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  GlassCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      CardTitle('Subscriptions', trailing: Text('${_m(subMonthly.round())}/mo · ${_m((subMonthly * 12).round())}/yr', style: TextStyle(color: p.muted, fontSize: 12))),
                      for (final r in subs)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(children: [
                            Expanded(child: Text('⭐ ${r['name']}', style: TextStyle(color: p.text))),
                            Text('${_m(asNum(r['amount']))} ${_freq[r['frequency']]!.toLowerCase()} · renews ${_due(r['next_due'], today)}', style: TextStyle(color: p.muted, fontSize: 12)),
                          ]),
                        ),
                    ]),
                  ),
                ],
                const SizedBox(height: 12),
                if (_rules.isEmpty)
                  const EmptyState(emoji: '🔁', title: 'No recurring payments yet', hint: 'Add rent, EMIs, subscriptions or your salary. They’re added on their date, or wait for you to tap Paid.')
                else
                  GlassCard(
                    padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: CardTitle('All recurring')),
                      for (final r in _rules)
                        ListTile(
                          dense: true,
                          onTap: () => _edit(r),
                          leading: Text(r['type'] == 'income' ? '💰' : r['is_subscription'] == true ? '⭐' : '🔁', style: const TextStyle(fontSize: 20)),
                          title: Text(r['name'], style: TextStyle(color: p.text, fontSize: 15)),
                          subtitle: Text('${_freq[r['frequency']]} · next ${_due(r['next_due'], today)}${r['auto_add'] == true ? ' · auto' : ''}${r['paused'] == true ? ' · paused' : ''}', style: TextStyle(color: p.muted, fontSize: 12)),
                          trailing: Text('${r['type'] == 'income' ? '+' : '−'}${_m(asNum(r['amount']))}', style: TextStyle(color: r['type'] == 'income' ? p.good : p.text, fontWeight: FontWeight.w600)),
                        ),
                    ]),
                  ),
              ]),
            ),
    );
  }
}

String _due(String d, String today) {
  final diff = parseIso(d).difference(parseIso(today)).inDays;
  if (diff == 0) return 'today';
  if (diff == 1) return 'tomorrow';
  if (diff < 0) return '${-diff}d overdue';
  if (diff < 7) return 'in $diff days';
  final x = parseIso(d);
  return '${x.day} ${monthNames[x.month - 1].substring(0, 3)}';
}
