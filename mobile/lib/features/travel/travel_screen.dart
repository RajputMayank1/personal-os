import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';

const _essentials = ['Phone charger', 'ID / passport', 'Wallet & cards', 'Toothbrush', 'Medicines', 'Clothes', 'Power bank', 'Sunglasses'];

/// Trips with countdowns, budgets, packing and places, plus a bucket list.
class TravelScreen extends StatelessWidget {
  const TravelScreen({super.key});
  @override
  Widget build(BuildContext context) => const DefaultTabController(
        length: 2,
        child: AreaPage(title: 'Travel', bottom: TabBar(tabs: [Tab(text: 'Trips'), Tab(text: 'Bucket list')]), body: TabBarView(children: [_Trips(), _Bucket()])),
      );
}

Future<bool> _editTrip(BuildContext context, [Map<String, dynamic>? t]) async {
  final today = todayIso();
  final v = await showFormSheet(context, title: t == null ? 'Plan a trip' : t['name'], initial: t ?? {'start_date': addDays(today, 14), 'end_date': addDays(today, 17)}, fields: const [
    FormFieldSpec('name', 'Trip', required: true, hint: 'Goa with friends'),
    FormFieldSpec('destination', 'Where'),
    FormFieldSpec('start_date', 'From', kind: FieldKind.date, required: true),
    FormFieldSpec('end_date', 'To', kind: FieldKind.date, required: true),
    FormFieldSpec('budget', 'Budget', kind: FieldKind.number, min: 1, max: 1e11),
    FormFieldSpec('notes', 'Notes', kind: FieldKind.longText),
  ], onDelete: t == null ? null : () => Rows.instance.delete('trips', {'id': t['id']}));
  if (v == null || !context.mounted) return t != null;
  if ((v['end_date'] as String).compareTo(v['start_date']) < 0) {
    toast(context, 'The trip ends before it starts');
    return false;
  }
  return attempt(context, () => t == null ? Rows.instance.insert('trips', v) : Rows.instance.update('trips', {'id': t['id']}, v));
}

class _Trips extends StatefulWidget {
  const _Trips();
  @override
  State<_Trips> createState() => _TripsState();
}

class _TripsState extends State<_Trips> with Loader {
  List<Map<String, dynamic>> _trips = [];
  @override
  Future<void> fetch() async => _trips = await Rows.instance.list('trips', order: 'start_date');

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final today = todayIso();
    final upcoming = _trips.where((t) => (t['end_date'] as String).compareTo(today) >= 0).toList();
    final past = _trips.where((t) => (t['end_date'] as String).compareTo(today) < 0).toList().reversed.toList();
    Widget card(Map<String, dynamic> t) {
      final start = parseIso(t['start_date']), end = parseIso(t['end_date']);
      final days = start.difference(parseIso(today)).inDays;
      final now = days <= 0 && end.difference(parseIso(today)).inDays >= 0;
      final nights = end.difference(start).inDays;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GlassCard(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TripScreen(trip: t))).then((_) => reload()),
          child: Row(children: [
            Container(
              width: 58,
              height: 58,
              alignment: Alignment.center,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), gradient: const LinearGradient(colors: [Color(0xFF0EA5E9), Color(0xFF14B8A6)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(now ? '✈️' : days < 0 ? '📸' : '$days', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                if (!now && days >= 0) const Text('days', style: TextStyle(color: Colors.white70, fontSize: 10)),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t['name'], style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 16)),
                Text([if (t['destination'] != null) t['destination'], '${start.day} ${monthNames[start.month - 1].substring(0, 3)} → ${end.day} ${monthNames[end.month - 1].substring(0, 3)}', '$nights nights'].join(' · '), style: TextStyle(color: p.muted, fontSize: 12)),
                if (now) Padding(padding: const EdgeInsets.only(top: 4), child: Pill('Happening now', color: p.good)),
              ]),
            ),
            Icon(Icons.chevron_right, color: p.muted),
          ]),
        ),
      );
    }

    return Stack(children: [
      RefreshIndicator(
        onRefresh: reload,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
          if (loading) Padding(padding: const EdgeInsets.only(top: 48), child: waiting),
          if (!loading && _trips.isEmpty) const EmptyState(emoji: '🧳', title: 'Where to next?', hint: 'Plan a trip: a countdown, a budget, a packing list and places to see.'),
          for (final t in upcoming) card(t),
          if (past.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 8), child: Text('Past trips', style: TextStyle(color: p.muted, fontWeight: FontWeight.w600))),
          for (final t in past) card(t),
        ]),
      ),
      Positioned(right: 16, bottom: 16, child: AddFab(onPressed: () async {
        if (await _editTrip(context)) reload();
      })),
    ]);
  }
}

class TripScreen extends StatefulWidget {
  const TripScreen({super.key, required this.trip});
  final Map<String, dynamic> trip;
  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> with Loader {
  late Map<String, dynamic> _t = widget.trip;
  List<Map<String, dynamic>> _packing = [], _places = [], _spend = [];
  String _currency = 'INR';
  final _item = TextEditingController();

  @override
  Future<void> fetch() async {
    final id = widget.trip['id'];
    final r = await Future.wait([
      Rows.instance.list('trips', eq: {'id': id}),
      Rows.instance.list('packing_items', eq: {'trip_id': id}, order: 'created_at'),
      Rows.instance.list('places', eq: {'trip_id': id}, order: 'created_at'),
      Rows.instance.list('transactions', eq: {'trip_id': id, 'deleted_at': null}, order: 'occurred_on', ascending: false),
      Rows.instance.list('profiles'),
    ]);
    if (r[0].isNotEmpty) _t = r[0].first;
    _packing = r[1];
    _places = r[2];
    _spend = r[3];
    if (r[4].isNotEmpty) _currency = (r[4].first['currency'] as String?)?.trim() ?? 'INR';
  }

  Future<void> _addExpense() async {
    final accounts = await Api.instance.accounts();
    if (!mounted) return;
    final v = await showFormSheet(context, title: 'Trip expense', initial: {'occurred_on': todayIso(), 'category': 'Travel', if (accounts.isNotEmpty) 'account_id': accounts.first.id}, fields: [
      FormFieldSpec('amount', 'Amount', kind: FieldKind.number, required: true, min: 0.01, max: 1e11, suffix: _currency),
      const FormFieldSpec('description', 'What for', hint: 'Hotel, scooter rent'),
      const FormFieldSpec('category', 'Category', kind: FieldKind.choice, options: {'Travel': 'Travel', 'Food': 'Food', 'Shopping': 'Shopping', 'Entertainment': 'Fun', 'Other': 'Other'}, required: true),
      if (accounts.isNotEmpty) FormFieldSpec('account_id', 'Paid from', kind: FieldKind.choice, options: {for (final a in accounts) a.id: a.name}, required: true),
      const FormFieldSpec('occurred_on', 'Date', kind: FieldKind.date, required: true),
    ]);
    if (v == null || !mounted) return;
    final ok = await attempt(context, () async {
      final account = v['account_id'] ?? (await Api.instance.addAccount('Cash', 'cash')).id;
      // Recorded in Money too, linked to the trip.
      await Rows.instance.insert('transactions', {...v, 'account_id': account, 'type': 'expense', 'trip_id': _t['id']});
    }, done: 'Added. It’s in Money too.');
    if (ok) reload();
  }

  Future<void> _addPacking(String name) async {
    if (name.trim().isEmpty) return;
    if (await attempt(context, () => Rows.instance.insert('packing_items', {'trip_id': _t['id'], 'name': name.trim(), 'packed': false}))) reload();
  }

  Future<void> _addPlace() async {
    final v = await showFormSheet(context, title: 'A place to see', fields: const [FormFieldSpec('name', 'Place', required: true), FormFieldSpec('location', 'Where'), FormFieldSpec('note', 'Note')]);
    if (v == null || !mounted) return;
    if (await attempt(context, () => Rows.instance.insert('places', {...v, 'trip_id': _t['id'], 'visited': false}))) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final spent = _spend.fold<num>(0, (s, x) => s + asNum(x['amount']));
    final budget = asNumOrNull(_t['budget']);
    final days = parseIso(_t['end_date']).difference(parseIso(_t['start_date'])).inDays + 1;
    final packed = _packing.where((i) => i['packed'] == true).length;
    String m(num v) => formatMoney(v, _currency);
    return AreaPage(
      title: _t['name'],
      actions: [IconButton(onPressed: () async {
        if (await _editTrip(context, _t)) {
          if (!context.mounted) return;
          final still = await Rows.instance.list('trips', eq: {'id': _t['id']});
          if (still.isEmpty && context.mounted) return Navigator.pop(context);
          reload();
        }
      }, icon: const Icon(Icons.edit_outlined))],
      body: loading
          ? waiting
          : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CardTitle('Budget', trailing: TextButton.icon(onPressed: _addExpense, icon: const Icon(Icons.add, size: 16), label: const Text('Expense'))),
                  Row(children: [
                    Expanded(child: Stat(label: 'Spent', value: m(spent))),
                    Expanded(child: Stat(label: 'Left', value: budget == null ? '—' : m(budget - spent), color: budget != null && spent > budget ? p.bad : null)),
                    Expanded(child: Stat(label: 'Per day', value: m((spent / days).round()))),
                  ]),
                  if (budget != null) ...[const SizedBox(height: 10), Bar(spent / budget, color: spent > budget ? p.bad : p.accent)],
                  for (final x in _spend.take(6))
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [Expanded(child: Text(x['description'] ?? x['category'] ?? '', style: TextStyle(color: p.text, fontSize: 13))), Text(m(asNum(x['amount'])), style: TextStyle(color: p.muted, fontSize: 13))]),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CardTitle('Packing', trailing: Text('$packed/${_packing.length}', style: TextStyle(color: p.muted))),
                  if (_packing.isEmpty)
                    OutlinedButton(onPressed: () async {
                      for (final e in _essentials) {
                        await Rows.instance.insert('packing_items', {'trip_id': _t['id'], 'name': e, 'packed': false});
                      }
                      reload();
                    }, child: const Text('Start with the essentials')),
                  for (final i in _packing)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: i['packed'] == true,
                      onChanged: (v) async {
                        setState(() => i['packed'] = v);
                        await attempt(context, () => Rows.instance.update('packing_items', {'id': i['id']}, {'packed': v}));
                      },
                      title: Text(i['name'], style: TextStyle(color: i['packed'] == true ? p.muted : p.text, decoration: i['packed'] == true ? TextDecoration.lineThrough : null)),
                      secondary: IconButton(icon: Icon(Icons.close, size: 16, color: p.muted), onPressed: () async {
                        if (await attempt(context, () => Rows.instance.delete('packing_items', {'id': i['id']}))) reload();
                      }),
                    ),
                  TextField(controller: _item, onSubmitted: (v) {
                    _addPacking(v);
                    _item.clear();
                  }, decoration: const InputDecoration(hintText: 'Add something to pack', prefixIcon: Icon(Icons.add))),
                ]),
              ),
              const SizedBox(height: 12),
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CardTitle('Places to see', trailing: IconButton(onPressed: _addPlace, icon: Icon(Icons.add_circle_outline, color: p.accent))),
                  if (_places.isEmpty) Text('Add the spots you don’t want to miss.', style: TextStyle(color: p.muted)),
                  for (final x in _places) _PlaceRow(place: x, onChanged: reload),
                ]),
              ),
              if (_t['notes'] != null) ...[const SizedBox(height: 12), GlassCard(child: Text(_t['notes'], style: TextStyle(color: p.text)))],
            ]),
    );
  }
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({required this.place, required this.onChanged});
  final Map<String, dynamic> place;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final visited = place['visited'] == true;
    return CheckboxListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: visited,
      onChanged: (v) async {
        if (await attempt(context, () => Rows.instance.update('places', {'id': place['id']}, {'visited': v, 'visited_on': v == true ? todayIso() : null}), done: v == true ? '📍 Been there!' : null)) onChanged();
      },
      title: Text(place['name'], style: TextStyle(color: p.text, decoration: visited ? TextDecoration.lineThrough : null)),
      subtitle: place['location'] == null ? null : Text(place['location'], style: TextStyle(color: p.muted, fontSize: 12)),
      secondary: IconButton(icon: Icon(Icons.close, size: 16, color: p.muted), onPressed: () async {
        if (await attempt(context, () => Rows.instance.delete('places', {'id': place['id']}))) onChanged();
      }),
    );
  }
}

class _Bucket extends StatefulWidget {
  const _Bucket();
  @override
  State<_Bucket> createState() => _BucketState();
}

class _BucketState extends State<_Bucket> with Loader {
  List<Map<String, dynamic>> _places = [];
  @override
  Future<void> fetch() async => _places = await Rows.instance.list('places', eq: {'trip_id': null}, order: 'created_at');

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final been = _places.where((x) => x['visited'] == true).length;
    return Stack(children: [
      ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
        if (loading) Padding(padding: const EdgeInsets.only(top: 48), child: waiting),
        if (!loading && _places.isEmpty) const EmptyState(emoji: '🌍', title: 'Your bucket list', hint: 'Places you want to go someday.'),
        if (_places.isNotEmpty)
          GlassCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CardTitle('Someday', trailing: Text('$been of ${_places.length} visited', style: TextStyle(color: p.muted, fontSize: 12))),
              for (final x in _places) _PlaceRow(place: x, onChanged: reload),
            ]),
          ),
      ]),
      Positioned(right: 16, bottom: 16, child: AddFab(onPressed: () async {
        final v = await showFormSheet(context, title: 'Add to bucket list', fields: const [FormFieldSpec('name', 'Place', required: true, hint: 'Kyoto'), FormFieldSpec('location', 'Country or region'), FormFieldSpec('note', 'Why')]);
        if (v == null || !context.mounted) return;
        if (await attempt(context, () => Rows.instance.insert('places', {...v, 'visited': false}))) reload();
      })),
    ]);
  }
}
