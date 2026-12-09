import 'package:flutter/material.dart';

import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';

const _conditions = {'new': 'New', 'like_new': 'Like new', 'good': 'Good', 'fair': 'Fair', 'poor': 'Poor'};

/// What you own, grouped into collections, with cost per use.
class StuffScreen extends StatefulWidget {
  const StuffScreen({super.key});
  @override
  State<StuffScreen> createState() => _StuffScreenState();
}

class _StuffScreenState extends State<StuffScreen> with Loader {
  List<Map<String, dynamic>> _items = [];
  String _currency = 'INR';
  bool _showGone = false;

  @override
  Future<void> fetch() async {
    final r = await Future.wait([Rows.instance.list('possessions', order: 'name'), Rows.instance.list('profiles')]);
    _items = r[0];
    if (r[1].isNotEmpty) _currency = (r[1].first['currency'] as String?)?.trim() ?? 'INR';
  }

  Future<void> _edit([Map<String, dynamic>? i]) async {
    final v = await showFormSheet(context, title: i == null ? 'Add something you own' : i['name'], initial: i ?? {'condition': 'new'}, fields: [
      const FormFieldSpec('name', 'Thing', required: true),
      const FormFieldSpec('collection', 'Collection', hint: 'Tech, Kitchen, Sport'),
      FormFieldSpec('purchase_price', 'Paid', kind: FieldKind.number, min: 0, max: 1e11, suffix: _currency),
      FormFieldSpec('current_value', 'Worth now', kind: FieldKind.number, min: 0, max: 1e11, suffix: _currency),
      const FormFieldSpec('purchased_on', 'Bought on', kind: FieldKind.date),
      const FormFieldSpec('condition', 'Condition', kind: FieldKind.choice, options: _conditions),
      const FormFieldSpec('notes', 'Notes', kind: FieldKind.longText),
    ], onDelete: i == null ? null : () => Rows.instance.delete('possessions', {'id': i['id']}));
    if (v == null || !mounted) return reload();
    if (await attempt(context, () => i == null ? Rows.instance.insert('possessions', {...v, 'uses': 0, 'gone': false}) : Rows.instance.update('possessions', {'id': i['id']}, v))) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    String m(num v) => formatMoney(v, _currency);
    final have = _items.where((i) => i['gone'] != true).toList();
    final gone = _items.where((i) => i['gone'] == true).toList();
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final i in have) {
      (groups[(i['collection'] as String?) ?? 'Other'] ??= []).add(i);
    }
    final paid = have.fold<num>(0, (s, i) => s + asNum(i['purchase_price'])), worth = have.fold<num>(0, (s, i) => s + asNum(i['current_value'] ?? i['purchase_price']));
    return AreaPage(
      title: 'Things',
      fab: AddFab(onPressed: _edit),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
                if (have.isNotEmpty)
                  GlassCard(child: Row(children: [Expanded(child: Stat(label: '${have.length} things · paid', value: m(paid))), Expanded(child: Stat(label: 'Worth now', value: m(worth)))])),
                if (_items.isEmpty) const EmptyState(emoji: '📦', title: 'What do you own?', hint: 'Tap +1 use each time you use something and watch its cost per use fall.'),
                for (final g in groups.entries) ...[
                  Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 8), child: Text(g.key, style: TextStyle(color: p.muted, fontWeight: FontWeight.w600))),
                  for (final i in g.value) _row(p, i, m),
                ],
                if (gone.isNotEmpty) TextButton(onPressed: () => setState(() => _showGone = !_showGone), child: Text(_showGone ? 'Hide sold and gone' : 'Sold or gone (${gone.length})')),
                if (_showGone) for (final i in gone) _row(p, i, m),
              ]),
            ),
    );
  }

  Widget _row(Palette p, Map<String, dynamic> i, String Function(num) m) {
    final uses = asNum(i['uses']).toInt();
    final price = asNumOrNull(i['purchase_price']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        onTap: () => _edit(i),
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(i['name'], style: TextStyle(color: i['gone'] == true ? p.muted : p.text, fontWeight: FontWeight.w600)),
              Text([
                if (price != null) m(price),
                '$uses uses',
                if (price != null && uses > 0) '${m((price / uses).round())} per use',
                if (i['condition'] != null) _conditions[i['condition']],
              ].join(' · '), style: TextStyle(color: p.muted, fontSize: 12)),
            ]),
          ),
          if (i['gone'] != true) ...[
            FilledButton.tonal(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 12)),
              onPressed: () async {
                setState(() => i['uses'] = uses + 1);
                await attempt(context, () => Rows.instance.update('possessions', {'id': i['id']}, {'uses': uses + 1}));
              },
              child: const Text('+1 use'),
            ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert, color: p.muted),
              onSelected: (_) async {
                if (await attempt(context, () => Rows.instance.update('possessions', {'id': i['id']}, {'gone': true}), done: 'Marked as gone')) reload();
              },
              itemBuilder: (_) => const [PopupMenuItem(value: 'gone', child: Text('Sold or gone'))],
            ),
          ],
        ]),
      ),
    );
  }
}
