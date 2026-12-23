import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import 'life_calc.dart';
import 'person_screen.dart';

const _kinds = {'document': 'Document', 'insurance': 'Insurance', 'warranty': 'Warranty', 'vehicle': 'Vehicle', 'home': 'Home', 'other': 'Other'};
const _kindEmoji = {'document': '🛂', 'insurance': '🛡️', 'warranty': '🧾', 'vehicle': '🚗', 'home': '🏠', 'other': '📌'};

/// Renewals and documents, and the people who matter.
class LifeScreen extends StatelessWidget {
  const LifeScreen({super.key});

  @override
  Widget build(BuildContext context) => const DefaultTabController(
        length: 2,
        child: AreaPage(
          title: 'Life',
          bottom: TabBar(tabs: [Tab(text: 'Renewals'), Tab(text: 'People')]),
          body: TabBarView(children: [_Renewals(), _People()]),
        ),
      );
}

class _Renewals extends StatefulWidget {
  const _Renewals();
  @override
  State<_Renewals> createState() => _RenewalsState();
}

class _RenewalsState extends State<_Renewals> with Loader {
  List<Map<String, dynamic>> _items = [];

  @override
  Future<void> fetch() async => _items = await Rows.instance.list('life_items', eq: {'archived': false}, order: 'due_date');

  Future<void> _edit([Map<String, dynamic>? i]) async {
    final v = await showFormSheet(context, title: i == null ? 'Add a renewal' : i['title'], initial: i ?? {'kind': 'insurance', 'remind_days': 30, 'due_date': todayIso()}, fields: const [
      FormFieldSpec('title', 'What', required: true, hint: 'Car insurance'),
      FormFieldSpec('kind', 'Kind', kind: FieldKind.choice, options: _kinds, required: true),
      FormFieldSpec('due_date', 'Due or expires', kind: FieldKind.date, required: true),
      FormFieldSpec('repeat_months', 'Renews every', kind: FieldKind.number, suffix: 'months', min: 1, max: 120, decimals: false),
      FormFieldSpec('remind_days', 'Remind me', kind: FieldKind.number, suffix: 'days before', min: 0, max: 365, decimals: false),
      FormFieldSpec('note', 'Note', kind: FieldKind.longText, hint: 'Policy number, where the papers are'),
    ], onDelete: i == null ? null : () => Rows.instance.delete('life_items', {'id': i['id']}));
    if (v == null || !mounted) return reload();
    v['remind_days'] ??= 30;
    if (await attempt(context, () => i == null ? Rows.instance.insert('life_items', v) : Rows.instance.update('life_items', {'id': i['id']}, v))) reload();
  }

  Future<void> _renewed(Map<String, dynamic> i) async {
    final months = i['repeat_months'] as int?;
    final ok = await attempt(
      context,
      () => months == null ? Rows.instance.update('life_items', {'id': i['id']}, {'archived': true}) : Rows.instance.update('life_items', {'id': i['id']}, {'due_date': rollForward(i['due_date'], months)}),
      done: months == null ? 'Done and archived' : 'Renewed. Next one ${longDate(rollForward(i['due_date'], months))}',
    );
    if (ok) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final today = todayIso();
    return Stack(children: [
      RefreshIndicator(
        onRefresh: reload,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
          if (loading) Padding(padding: const EdgeInsets.only(top: 48), child: waiting),
          if (!loading && _items.isEmpty) const EmptyState(emoji: '🗂️', title: 'Never miss a renewal', hint: 'Passport, insurance, warranties, car service: add the date and it shows up on Today when it’s close.'),
          for (final i in _items)
            () {
              final days = parseIso(i['due_date']).difference(parseIso(today)).inDays;
              final soon = days <= asNum(i['remind_days']);
              final color = days < 0 ? p.bad : soon ? p.warn : p.muted;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GlassCard(
                  onTap: () => _edit(i),
                  child: Row(children: [
                    GradientIcon(_kindEmoji[i['kind']] ?? '📌'),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(i['title'], style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                        Text(
                          '${dueIn(days)} · ${dueDate(i['due_date'], today)}${i['repeat_months'] != null ? ' · ${everyMonths(i['repeat_months'] as int)}' : ''}',
                          style: TextStyle(color: color, fontSize: 12),
                        ),
                      ]),
                    ),
                    if (soon) TextButton(onPressed: () => _renewed(i), child: Text(i['repeat_months'] == null ? 'Done' : 'Renewed')),
                  ]),
                ),
              );
            }(),
        ]),
      ),
      Positioned(right: 16, bottom: 16, child: AddFab(onPressed: _edit)),
    ]);
  }
}

class _People extends StatefulWidget {
  const _People();
  @override
  State<_People> createState() => _PeopleState();
}

class _PeopleState extends State<_People> with Loader {
  List<Map<String, dynamic>> _people = [];

  @override
  Future<void> fetch() async => _people = await Rows.instance.list('people', eq: {'archived': false}, order: 'name');

  Future<void> _talked(Map<String, dynamic> person) async {
    final t = todayIso();
    final ok = await attempt(context, () async {
      await Rows.instance.insert('interactions', {'person_id': person['id'], 'happened_on': t, 'kind': 'talk'});
      await Rows.instance.update('people', {'id': person['id']}, {'last_contacted': t});
    }, done: 'Noted. Nice one.');
    if (ok) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final today = todayIso();
    final birthdays = _people.map((x) => (x, nextBirthday(x, today))).where((e) => e.$2 != null && e.$2!.$1 <= 30).toList()..sort((a, b) => a.$2!.$1.compareTo(b.$2!.$1));
    final catchUp = _people.where((x) => (contactDueIn(x, today) ?? 1) <= 0).toList();
    return Stack(children: [
      RefreshIndicator(
        onRefresh: reload,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
          if (loading) Padding(padding: const EdgeInsets.only(top: 48), child: waiting),
          if (!loading && _people.isEmpty) const EmptyState(emoji: '🫶', title: 'Keep the people who matter close', hint: 'Add birthdays, how often you want to catch up, and gift ideas.'),
          if (birthdays.isNotEmpty)
            GlassCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CardTitle('🎂 Birthdays soon'),
                for (final (x, b) in birthdays)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      Expanded(child: Text(x['name'], style: TextStyle(color: p.text))),
                      Text(b!.$1 == 0 ? '🎉 Today${b.$2 != null ? ' · turns ${b.$2}' : ''}' : 'In ${b.$1} days${b.$2 != null ? ' · turns ${b.$2}' : ''}', style: TextStyle(color: b.$1 <= 7 ? p.accent : p.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                    ]),
                  ),
              ]),
            ),
          if (catchUp.isNotEmpty) ...[
            const SizedBox(height: 12),
            GlassCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CardTitle('👋 Time to catch up'),
                for (final x in catchUp)
                  Row(children: [
                    Expanded(child: Text(x['name'], style: TextStyle(color: p.text))),
                    Text(x['last_contacted'] == null ? 'not yet' : '${parseIso(today).difference(parseIso(x['last_contacted'])).inDays}d ago', style: TextStyle(color: p.muted, fontSize: 12)),
                    TextButton(onPressed: () => _talked(x), child: const Text('Talked today')),
                  ]),
              ]),
            ),
          ],
          const SizedBox(height: 12),
          for (final x in _people)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassCard(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PersonScreen(person: x))).then((_) => reload()),
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  CircleAvatar(backgroundColor: p.accentSoft, child: Text((x['name'] as String).characters.first.toUpperCase(), style: TextStyle(color: p.accent, fontWeight: FontWeight.w700))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(x['name'], style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                      Text([
                        if (x['relation'] != null) x['relation'],
                        if (x['birthday_month'] != null) '🎂 ${x['birthday_day']} ${monthNames[(x['birthday_month'] as int) - 1].substring(0, 3)}',
                        if (x['contact_every_days'] != null) 'every ${x['contact_every_days']}d',
                      ].join(' · '), style: TextStyle(color: p.muted, fontSize: 12)),
                    ]),
                  ),
                  Icon(Icons.chevron_right, color: p.muted),
                ]),
              ),
            ),
        ]),
      ),
      Positioned(right: 16, bottom: 16, child: AddFab(onPressed: () => editPerson(context).then((_) => reload()))),
    ]);
  }
}
