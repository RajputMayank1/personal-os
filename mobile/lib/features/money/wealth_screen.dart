import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';

const _accountTypes = {'bank': 'Bank', 'cash': 'Cash', 'card': 'Card', 'wallet': 'Wallet', 'investment': 'Investment', 'loan': 'Loan', 'other': 'Other'};
const _assetKinds = {'investment': 'Investments', 'retirement': 'PF / retirement', 'gold': 'Gold', 'property': 'Property', 'vehicle': 'Vehicle', 'other': 'Other'};
const _debtKinds = {'home_loan': 'Home loan', 'car_loan': 'Car loan', 'personal_loan': 'Personal loan', 'education_loan': 'Education loan', 'credit_card': 'Credit card', 'loan': 'Loan', 'other': 'Other'};
const _assetEmoji = {'investment': '📈', 'retirement': '🏦', 'gold': '🪙', 'property': '🏠', 'vehicle': '🚗', 'other': '📦'};

/// Accounts and balances, savings goals, debts and other assets, and the one
/// number they add up to.
class WealthScreen extends StatefulWidget {
  const WealthScreen({super.key, required this.currency});
  final String currency;
  @override
  State<WealthScreen> createState() => _WealthScreenState();
}

class _WealthScreenState extends State<WealthScreen> with Loader {
  List<Map<String, dynamic>> _accounts = [], _goals = [], _debts = [], _assets = [];
  Map<String, num> _balance = {};

  @override
  Future<void> fetch() async {
    final r = await Future.wait([
      Rows.instance.list('accounts', eq: {'archived': false}, order: 'created_at'),
      Rows.instance.list('savings_goals', order: 'created_at'),
      Rows.instance.list('debts', order: 'balance', ascending: false),
      Rows.instance.list('assets', order: 'value', ascending: false),
      Api.instance.transactions('1900-01-01', '2999-12-31'),
    ]);
    _accounts = r[0] as List<Map<String, dynamic>>;
    _goals = r[1] as List<Map<String, dynamic>>;
    _debts = r[2] as List<Map<String, dynamic>>;
    _assets = r[3] as List<Map<String, dynamic>>;
    final bal = {for (final a in _accounts) a['id'] as String: asNum(a['opening_balance'])};
    for (final t in r[4] as List<Txn>) {
      final sign = t.type == 'income' ? 1 : -1;
      if (bal.containsKey(t.accountId)) bal[t.accountId] = bal[t.accountId]! + sign * t.amount;
      if (t.type == 'transfer' && t.toAccountId != null && bal.containsKey(t.toAccountId)) bal[t.toAccountId!] = bal[t.toAccountId]! + t.amount;
    }
    _balance = bal;
  }

  String _m(num v) => formatMoney(v, widget.currency);

  Future<void> _save(String table, Map<String, dynamic>? row, Map<String, dynamic>? v) async {
    if (v == null || !mounted) return reload();
    if (await attempt(context, () => row == null ? Rows.instance.insert(table, v) : Rows.instance.update(table, {'id': row['id']}, v))) reload();
  }

  Future<void> _editAccount([Map<String, dynamic>? a]) async {
    final v = await showFormSheet(context, title: a == null ? 'New account' : a['name'], initial: a ?? {'type': 'bank'}, fields: [
      const FormFieldSpec('name', 'Name', required: true, hint: 'HDFC Savings'),
      const FormFieldSpec('type', 'Type', kind: FieldKind.choice, options: _accountTypes, required: true),
      FormFieldSpec('opening_balance', 'Balance when you started tracking', kind: FieldKind.number, suffix: widget.currency, min: -1e11, max: 1e11),
    ], onDelete: a == null ? null : () => Rows.instance.update('accounts', {'id': a['id']}, {'archived': true}));
    if (v != null) v['opening_balance'] ??= 0;
    await _save('accounts', a, v);
  }

  Future<void> _editGoal([Map<String, dynamic>? g]) async {
    final v = await showFormSheet(context, title: g == null ? 'New savings goal' : g['name'], initial: g ?? {'emoji': '🎯'}, fields: [
      const FormFieldSpec('emoji', 'Emoji'),
      const FormFieldSpec('name', 'Saving for', required: true, hint: 'Emergency fund'),
      FormFieldSpec('target_amount', 'Target', kind: FieldKind.number, required: true, min: 1, max: 1e11, suffix: widget.currency),
      FormFieldSpec('saved_amount', 'Saved so far', kind: FieldKind.number, min: 0, max: 1e11, suffix: widget.currency),
      const FormFieldSpec('target_date', 'By', kind: FieldKind.date),
    ], onDelete: g == null ? null : () => Rows.instance.delete('savings_goals', {'id': g['id']}));
    if (v != null) v['saved_amount'] ??= 0;
    await _save('savings_goals', g, v);
  }

  Future<void> _moveMoney(Map<String, dynamic> g) async {
    final v = await showFormSheet(context, title: g['name'], saveLabel: 'Update', initial: {'dir': 'add'}, fields: [
      const FormFieldSpec('dir', 'This is', kind: FieldKind.choice, options: {'add': 'Put aside', 'take': 'Taken out'}, required: true),
      FormFieldSpec('amount', 'Amount', kind: FieldKind.number, required: true, min: 0.01, max: 1e11, suffix: widget.currency),
    ]);
    if (v == null || !mounted) return;
    final next = (asNum(g['saved_amount']) + (v['dir'] == 'take' ? -1 : 1) * (v['amount'] as num)).clamp(0, 1e12);
    final done = next >= asNum(g['target_amount']);
    if (await attempt(context, () => Rows.instance.update('savings_goals', {'id': g['id']}, {'saved_amount': next, 'done_at': done ? (g['done_at'] ?? DateTime.now().toUtc().toIso8601String()) : null}), done: done ? '🎉 Goal reached!' : 'Updated')) reload();
  }

  Future<void> _editDebt([Map<String, dynamic>? d]) async {
    final v = await showFormSheet(context, title: d == null ? 'New debt or EMI' : d['name'], initial: d ?? {'kind': 'loan'}, fields: [
      const FormFieldSpec('name', 'Name', required: true, hint: 'Car loan'),
      const FormFieldSpec('kind', 'Kind', kind: FieldKind.choice, options: _debtKinds, required: true),
      FormFieldSpec('balance', 'Still owed', kind: FieldKind.number, required: true, min: 0, max: 1e11, suffix: widget.currency),
      const FormFieldSpec('interest_rate', 'Interest a year', kind: FieldKind.number, min: 0, max: 100, suffix: '%'),
      FormFieldSpec('min_payment', 'Monthly payment', kind: FieldKind.number, min: 0, max: 1e11, suffix: widget.currency),
    ], onDelete: d == null ? null : () => Rows.instance.delete('debts', {'id': d['id']}));
    if (v != null) {
      v['interest_rate'] ??= 0;
      v['min_payment'] ??= 0;
    }
    await _save('debts', d, v);
  }

  Future<void> _payDebt(Map<String, dynamic> d) async {
    final v = await showFormSheet(context, title: 'Payment on ${d['name']}', saveLabel: 'Record payment', initial: {'amount': d['min_payment']}, fields: [
      FormFieldSpec('amount', 'Paid', kind: FieldKind.number, required: true, min: 0.01, max: 1e11, suffix: widget.currency),
    ]);
    if (v == null || !mounted) return;
    final left = (asNum(d['balance']) - (v['amount'] as num)).clamp(0, 1e12);
    if (await attempt(context, () => Rows.instance.update('debts', {'id': d['id']}, {'balance': left}), done: left == 0 ? '🎉 Paid off!' : 'Payment recorded')) reload();
  }

  Future<void> _editAsset([Map<String, dynamic>? a]) async {
    final v = await showFormSheet(context, title: a == null ? 'Something you own' : a['name'], initial: a ?? {'kind': 'investment'}, fields: [
      const FormFieldSpec('name', 'Name', required: true, hint: 'Mutual funds'),
      const FormFieldSpec('kind', 'Kind', kind: FieldKind.choice, options: _assetKinds, required: true),
      FormFieldSpec('value', 'Worth now', kind: FieldKind.number, required: true, min: 0, max: 1e11, suffix: widget.currency),
    ], onDelete: a == null ? null : () => Rows.instance.delete('assets', {'id': a['id']}));
    if (v != null) v['updated_on'] = todayIso();
    await _save('assets', a, v);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final cash = _accounts.where((a) => a['type'] != 'loan').fold<num>(0, (s, a) => s + (_balance[a['id']] ?? 0));
    final loanAccounts = _accounts.where((a) => a['type'] == 'loan').fold<num>(0, (s, a) => s + (_balance[a['id']] ?? 0).abs());
    final assets = _assets.fold<num>(0, (s, a) => s + asNum(a['value']));
    final debts = _debts.fold<num>(0, (s, d) => s + asNum(d['balance'])) + loanAccounts;
    final net = cash + assets - debts;
    final monthlyInterest = _debts.fold<num>(0, (s, d) => s + asNum(d['balance']) * asNum(d['interest_rate']) / 1200);
    Widget header(String t, VoidCallback onAdd) => CardTitle(t, trailing: IconButton(visualDensity: VisualDensity.compact, onPressed: onAdd, icon: Icon(Icons.add_circle_outline, color: p.accent)));

    return AreaPage(
      title: 'Savings & net worth',
      body: loading
          ? waiting
          : RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    // The one card that stands out: ink in daylight, pearl at night.
                    gradient: LinearGradient(colors: inkGradient(context), begin: Alignment.topLeft, end: Alignment.bottomRight),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 18, spreadRadius: -8, offset: const Offset(0, 10))],
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Net worth', style: TextStyle(color: p.onAccent.withValues(alpha: 0.7))),
                    const SizedBox(height: 4),
                    FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(_m(net), style: AppType.metric(size: 34, color: p.onAccent))),
                    const SizedBox(height: 12),
                    Row(children: [
                      _heroStat('Accounts', _m(cash)),
                      _heroStat('Own', _m(assets)),
                      _heroStat('Owe', _m(debts)),
                    ]),
                  ]),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    header('Accounts', _editAccount),
                    if (_accounts.isEmpty) Text('Add your bank, cash and cards to see balances.', style: TextStyle(color: p.muted)),
                    for (final a in _accounts)
                      InkWell(
                        onTap: () => _editAccount(a),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(children: [
                            Text(switch (a['type']) { 'bank' => '🏦', 'cash' => '💵', 'card' => '💳', 'wallet' => '👛', 'investment' => '📈', 'loan' => '🧾', _ => '💼' }, style: const TextStyle(fontSize: 20)),
                            const SizedBox(width: 12),
                            Expanded(child: Text(a['name'], style: TextStyle(color: p.text))),
                            Text(_m(_balance[a['id']] ?? 0), style: TextStyle(color: (_balance[a['id']] ?? 0) < 0 ? p.bad : p.text, fontWeight: FontWeight.w600)),
                          ]),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    header('Savings goals', _editGoal),
                    if (_goals.isEmpty) Text('Saving for something? Add it and track each amount you put aside.', style: TextStyle(color: p.muted)),
                    for (final g in _goals) _goalRow(p, g),
                  ]),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    header('Debts & EMIs', _editDebt),
                    if (_debts.isEmpty) Text('No debts. Lovely.', style: TextStyle(color: p.muted)),
                    if (_debts.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('About ${_m(monthlyInterest.round())} a month goes to interest. Paying the highest rate first saves the most.', style: TextStyle(color: p.muted, fontSize: 12)),
                      ),
                    for (final d in [..._debts]..sort((a, b) => asNum(b['interest_rate']).compareTo(asNum(a['interest_rate']))))
                      InkWell(
                        onTap: () => _editDebt(d),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(d['name'], style: TextStyle(color: p.text, fontWeight: FontWeight.w500)),
                                Text('${_debtKinds[d['kind']]} · ${asNum(d['interest_rate'])}% · ${_m(asNum(d['min_payment']))}/mo', style: TextStyle(color: p.muted, fontSize: 12)),
                              ]),
                            ),
                            Text(_m(asNum(d['balance'])), style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                            IconButton(tooltip: 'Record a payment', onPressed: () => _payDebt(d), icon: Icon(Icons.payments_outlined, color: p.accent, size: 20)),
                          ]),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    header('Other things you own', _editAsset),
                    if (_assets.isEmpty) Text('Investments, PF, gold, property or a vehicle.', style: TextStyle(color: p.muted)),
                    for (final a in _assets)
                      InkWell(
                        onTap: () => _editAsset(a),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(children: [
                            Text(_assetEmoji[a['kind']] ?? '📦', style: const TextStyle(fontSize: 20)),
                            const SizedBox(width: 12),
                            Expanded(child: Text(a['name'], style: TextStyle(color: p.text))),
                            Text(_m(asNum(a['value'])), style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                          ]),
                        ),
                      ),
                  ]),
                ),
              ]),
            ),
    );
  }

  Widget _heroStat(String label, String value) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: context.pal.onAccent.withValues(alpha: 0.7), fontSize: 12)),
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: TextStyle(color: context.pal.onAccent, fontWeight: FontWeight.w700, fontFeatures: AppType.tabular))),
        ]),
      );

  Widget _goalRow(Palette p, Map<String, dynamic> g) {
    final saved = asNum(g['saved_amount']), target = asNum(g['target_amount']);
    final date = g['target_date'] as String?;
    String? perMonth;
    if (date != null && saved < target) {
      final months = (parseIso(date).difference(parseIso(todayIso())).inDays / 30.4).ceil();
      if (months > 0) perMonth = '${_m(((target - saved) / months).round())}/month to make it';
    }
    return InkWell(
      onTap: () => _moveMoney(g),
      onLongPress: () => _editGoal(g),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(g['emoji'] ?? '🎯', style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 8),
            Expanded(child: Text(g['name'], style: TextStyle(color: p.text, fontWeight: FontWeight.w500))),
            Text('${_m(saved)} / ${_m(target)}', style: TextStyle(color: p.muted, fontSize: 12)),
          ]),
          const SizedBox(height: 6),
          Bar(saved / target),
          if (perMonth != null || saved >= target)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text(saved >= target ? '🎉 Reached' : perMonth!, style: TextStyle(color: saved >= target ? p.good : p.muted, fontSize: 11))),
        ]),
      ),
    );
  }
}
