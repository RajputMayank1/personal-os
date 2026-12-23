import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart';

/// Add money in or out. Returns true when something was saved.
Future<bool?> showTransactionSheet(BuildContext context, {String type = 'expense'}) =>
    showModalBottomSheet<bool>(context: context, isScrollControlled: true, builder: (_) => _TxnSheet(type: type));

class _TxnSheet extends StatefulWidget {
  const _TxnSheet({required this.type});
  final String type;
  @override
  State<_TxnSheet> createState() => _TxnSheetState();
}

class _TxnSheetState extends State<_TxnSheet> {
  late String _type = widget.type;
  final _amount = TextEditingController();
  final _desc = TextEditingController();
  String? _category;
  String? _account;
  List<Account>? _accounts;
  String _date = todayIso();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Api.instance.accounts().then((a) => setState(() {
          _accounts = a;
          _account = a.isEmpty ? null : a.first.id;
        }));
  }

  Future<void> _save() async {
    final amount = num.tryParse(_amount.text.trim().replaceAll(',', ''));
    if (amount == null || amount <= 0) return toast(context, 'Enter an amount like 250 or 99.50');
    if (_category == null) return toast(context, 'Choose a category');
    setState(() => _busy = true);
    try {
      var account = _account;
      // First time: make a Cash account so the money has somewhere to go, as the web app asks you to.
      account ??= (await Api.instance.addAccount('Cash', 'cash')).id;
      await Api.instance.addTransaction(type: _type, amount: amount, date: _date, accountId: account, category: _category, description: _desc.text);
      if (mounted) {
        Navigator.pop(context, true);
        toast(context, _type == 'expense' ? 'Expense added' : 'Income added');
      }
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final cats = _type == 'expense' ? expenseCategories : incomeCategories;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [ButtonSegment(value: 'expense', label: Text('Money out')), ButtonSegment(value: 'income', label: Text('Money in'))],
            selected: {_type},
            onSelectionChanged: (s) => setState(() {
              _type = s.first;
              _category = null;
            }),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: p.text),
            decoration: const InputDecoration(labelText: 'Amount'),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final c in cats) ChoiceChip(label: Text(c), selected: _category == c, onSelected: (_) => setState(() => _category = c)),
          ]),
          const SizedBox(height: 12),
          TextField(controller: _desc, maxLength: 200, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'What for? (optional)', counterText: '')),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: _accounts == null
                  ? const LinearProgressIndicator()
                  : _accounts!.isEmpty
                      ? Text('Saved to a new Cash account', style: TextStyle(color: p.muted, fontSize: 13))
                      : DropdownButtonFormField<String>(
                          initialValue: _account,
                          decoration: const InputDecoration(labelText: 'Account'),
                          items: [for (final a in _accounts!) DropdownMenuItem(value: a.id, child: Text(a.name))],
                          onChanged: (v) => setState(() => _account = v),
                        ),
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.event, size: 18),
              label: Text(_date == todayIso() ? 'Today' : _date.substring(5)),
              onPressed: () async {
                final d = await showDatePicker(context: context, initialDate: parseIso(_date).toLocal(), firstDate: DateTime(2000), lastDate: DateTime.now().add(const Duration(days: 366)));
                if (d != null) setState(() => _date = isoDate(d));
              },
            ),
          ]),
          const SizedBox(height: 18),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save')),
        ]),
      ),
    );
  }
}
