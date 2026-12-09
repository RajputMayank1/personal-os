import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import 'life_calc.dart';

const _interactionKinds = {'call': '📞 Call', 'meet': '☕ Met', 'message': '💬 Message', 'talk': '🗣️ Talked'};

/// Adds or edits a person. Returns true when saved.
Future<bool> editPerson(BuildContext context, [Map<String, dynamic>? x]) async {
  final v = await showFormSheet(context, title: x == null ? 'Add someone' : x['name'], initial: x ?? {}, fields: const [
    FormFieldSpec('name', 'Name', required: true),
    FormFieldSpec('relation', 'Who they are', hint: 'Family, friend, colleague'),
    FormFieldSpec('birthday_day', 'Birthday: day', kind: FieldKind.number, min: 1, max: 31, decimals: false),
    FormFieldSpec('birthday_month', 'Birthday: month (1–12)', kind: FieldKind.number, min: 1, max: 12, decimals: false),
    FormFieldSpec('birth_year', 'Birth year (optional)', kind: FieldKind.number, min: 1900, max: 2100, decimals: false),
    FormFieldSpec('contact_every_days', 'Catch up every', kind: FieldKind.number, suffix: 'days', min: 1, max: 365, decimals: false),
    FormFieldSpec('gift_ideas', 'Gift ideas', kind: FieldKind.longText),
    FormFieldSpec('note', 'Note', kind: FieldKind.longText),
  ], onDelete: x == null ? null : () => Rows.instance.update('people', {'id': x['id']}, {'archived': true}));
  if (v == null || !context.mounted) return false;
  if ((v['birthday_day'] == null) != (v['birthday_month'] == null)) {
    toast(context, 'Add both the day and the month of the birthday');
    return false;
  }
  return attempt(context, () => x == null ? Rows.instance.insert('people', v) : Rows.instance.update('people', {'id': x['id']}, v));
}

/// One person: birthday, catch-ups, gift ideas and favors either way.
class PersonScreen extends StatefulWidget {
  const PersonScreen({super.key, required this.person});
  final Map<String, dynamic> person;
  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> with Loader {
  late Map<String, dynamic> _p = widget.person;
  List<Map<String, dynamic>> _log = [], _favors = [];

  @override
  Future<void> fetch() async {
    final r = await Future.wait([
      Rows.instance.list('people', eq: {'id': widget.person['id']}),
      Rows.instance.list('interactions', eq: {'person_id': widget.person['id']}, order: 'happened_on', ascending: false, limit: 50),
      Rows.instance.list('favors', eq: {'person_id': widget.person['id']}, order: 'happened_on', ascending: false),
    ]);
    if (r[0].isNotEmpty) _p = r[0].first;
    _log = r[1];
    _favors = r[2];
  }

  Future<void> _addInteraction() async {
    final v = await showFormSheet(context, title: 'Time with ${_p['name']}', initial: {'kind': 'call', 'happened_on': todayIso()}, fields: const [
      FormFieldSpec('kind', 'How', kind: FieldKind.choice, options: _interactionKinds, required: true),
      FormFieldSpec('happened_on', 'When', kind: FieldKind.date, required: true),
      FormFieldSpec('note', 'What you talked about', kind: FieldKind.longText),
    ]);
    if (v == null || !mounted) return;
    final ok = await attempt(context, () async {
      await Rows.instance.insert('interactions', {...v, 'person_id': _p['id']});
      final last = _p['last_contacted'] as String?;
      if (last == null || (v['happened_on'] as String).compareTo(last) > 0) await Rows.instance.update('people', {'id': _p['id']}, {'last_contacted': v['happened_on']});
    });
    if (ok) reload();
  }

  Future<void> _addFavor() async {
    final v = await showFormSheet(context, title: 'A favor', initial: {'direction': 'they_owe', 'happened_on': todayIso()}, fields: const [
      FormFieldSpec('direction', 'Who owes', kind: FieldKind.choice, options: {'they_owe': 'They owe me', 'i_owe': 'I owe them'}, required: true),
      FormFieldSpec('what', 'What', required: true, hint: 'Lent ₹2,000 for the trip'),
      FormFieldSpec('amount', 'Amount (optional)', kind: FieldKind.number, min: 0.01, max: 1e11),
      FormFieldSpec('happened_on', 'When', kind: FieldKind.date, required: true),
    ]);
    if (v == null || !mounted) return;
    if (await attempt(context, () => Rows.instance.insert('favors', {...v, 'person_id': _p['id']}))) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final today = todayIso();
    final b = nextBirthday(_p, today);
    final due = contactDueIn(_p, today);
    return AreaPage(
      title: _p['name'],
      actions: [IconButton(onPressed: () async {
        if (await editPerson(context, _p)) reload();
      }, icon: const Icon(Icons.edit_outlined))],
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
              GlassCard(
                child: Row(children: [
                  CircleAvatar(radius: 28, backgroundColor: p.accentSoft, child: Text((_p['name'] as String).characters.first.toUpperCase(), style: TextStyle(color: p.accent, fontSize: 24, fontWeight: FontWeight.w800))),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (_p['relation'] != null) Text(_p['relation'], style: TextStyle(color: p.muted)),
                      if (b != null) Text(b.$1 == 0 ? '🎉 Birthday today!' : '🎂 Birthday in ${b.$1} days${b.$2 != null ? ', turning ${b.$2}' : ''}', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                      if (due != null) Text(due <= 0 ? '👋 Time to catch up' : 'Next catch-up in $due days', style: TextStyle(color: due <= 0 ? p.warn : p.muted, fontSize: 13)),
                    ]),
                  ),
                ]),
              ),
              if (_p['gift_ideas'] != null) ...[
                const SizedBox(height: 12),
                GlassCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const CardTitle('🎁 Gift ideas'), Text(_p['gift_ideas'], style: TextStyle(color: p.text))])),
              ],
              const SizedBox(height: 12),
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CardTitle('Time together', trailing: IconButton(onPressed: _addInteraction, icon: Icon(Icons.add_circle_outline, color: p.accent))),
                  if (_log.isEmpty) Text('Log calls, meet-ups and messages.', style: TextStyle(color: p.muted)),
                  for (final l in _log)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(width: 96, child: Text(_interactionKinds[l['kind']] ?? '', style: TextStyle(color: p.text, fontSize: 13))),
                        Expanded(child: Text(l['note'] ?? '', style: TextStyle(color: p.muted, fontSize: 13))),
                        Text(longDate(l['happened_on']).split(', ').last, style: TextStyle(color: p.muted, fontSize: 12)),
                      ]),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CardTitle('Favors', trailing: IconButton(onPressed: _addFavor, icon: Icon(Icons.add_circle_outline, color: p.accent))),
                  if (_favors.isEmpty) Text('Lent money, a favor owed? Keep track here.', style: TextStyle(color: p.muted)),
                  for (final f in _favors)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: f['settled_on'] != null,
                      onChanged: (v) async {
                        if (await attempt(context, () => Rows.instance.update('favors', {'id': f['id']}, {'settled_on': v == true ? todayIso() : null}))) reload();
                      },
                      title: Text(f['what'], style: TextStyle(color: p.text, decoration: f['settled_on'] != null ? TextDecoration.lineThrough : null)),
                      subtitle: Text('${f['direction'] == 'i_owe' ? 'I owe them' : 'They owe me'}${f['amount'] != null ? ' · ${asNum(f['amount'])}' : ''}', style: TextStyle(color: f['direction'] == 'i_owe' ? p.warn : p.good, fontSize: 12)),
                    ),
                ]),
              ),
            ]),
    );
  }
}
