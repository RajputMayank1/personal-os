import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../pro/pro_gate.dart';
import '../weight/weight_goal_card.dart';
import 'common_foods.dart';
import 'food_ai.dart';

const _meals = {'breakfast': 'Breakfast', 'lunch': 'Lunch', 'dinner': 'Dinner', 'snack': 'Snack'};
const _mealEmoji = {'breakfast': '🍳', 'lunch': '🍛', 'dinner': '🍽️', 'snack': '🍎'};
const _quickDrinks = [('☕', 'Coffee', 'caffeine', 95), ('🍵', 'Chai', 'caffeine', 40), ('🥤', 'Energy drink', 'caffeine', 80), ('🍺', 'Beer', 'alcohol', 1.5), ('🍷', 'Wine', 'alcohol', 1.5), ('🥃', 'Spirit', 'alcohol', 1)];

/// Meals with calories and macros, caffeine and alcohol, fasting, groceries and pantry.
class FoodScreen extends StatefulWidget {
  const FoodScreen({super.key});
  @override
  State<FoodScreen> createState() => _FoodScreenState();
}

class _FoodScreenState extends State<FoodScreen> {
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: AreaPage(
          title: 'Food',
          bottom: const TabBar(tabs: [Tab(text: 'Today'), Tab(text: 'Groceries'), Tab(text: 'Pantry')]),
          body: const TabBarView(children: [_FoodDay(), _Groceries(), _Pantry()]),
        ),
      );
}

class _FoodDay extends StatefulWidget {
  const _FoodDay();
  @override
  State<_FoodDay> createState() => _FoodDayState();
}

class _FoodDayState extends State<_FoodDay> with Loader {
  String _date = todayIso();
  List<Map<String, dynamic>> _mealsRows = [], _drinks = [];
  Map<String, dynamic> _settings = {};
  Map<String, dynamic>? _fast;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => _fast != null && mounted ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Future<void> fetch() async {
    final r = await Future.wait([
      Rows.instance.list('meals', eq: {'eaten_on': _date}, order: 'created_at'),
      Rows.instance.list('drinks', eq: {'drunk_on': _date}, order: 'created_at'),
      Rows.instance.list('user_settings'),
      Rows.instance.list('fasts', eq: {'ended_at': null}),
    ]);
    _mealsRows = r[0];
    _drinks = r[1];
    _settings = r[2].isEmpty ? {} : r[2].first;
    _fast = r[3].isEmpty ? null : r[3].first;
  }

  void _shift(int d) {
    final next = addDays(_date, d);
    if (next.compareTo(todayIso()) > 0) return;
    setState(() {
      _date = next;
      loading = true;
    });
    reload();
  }

  Future<void> _addMeal([Map<String, dynamic>? m]) async {
    final h = AppClock.now().hour;
    final guess = h < 11 ? 'breakfast' : h < 16 ? 'lunch' : h < 19 ? 'snack' : 'dinner';
    Map<String, dynamic> initial = m ?? {'meal': guess};
    MealDraft? draft;
    if (m == null) {
      final picked = await showModalBottomSheet<Object?>(context: context, isScrollControlled: true, builder: (_) => const _FoodPicker());
      if (!mounted) return;
      if (picked is (String, num, num, num, num)) initial = {'meal': guess, 'description': picked.$1, 'calories': picked.$2, 'protein_g': picked.$3, 'carbs_g': picked.$4, 'fat_g': picked.$5};
      if (picked is String && picked != 'barcode' && !requirePro(context, 'ai')) return;
      if (picked is String) {
        final ask = switch (picked) {
          'camera' => estimateFromPhoto(context, ImageSource.camera),
          'gallery' => estimateFromPhoto(context, ImageSource.gallery),
          'text' => estimateFromText(context),
          _ => scanBarcode(context),
        };
        draft = await ask;
        if (!mounted) return;
        if (draft == null) return;
        initial = {'meal': guess, ...draft.initial};
        if (draft.note != null) toast(context, draft.note!);
      }
    }
    if (!mounted) return;
    final v = await showFormSheet(context, title: m == null ? 'Log a meal' : 'Edit meal', initial: initial, fields: const [
      FormFieldSpec('meal', 'Meal', kind: FieldKind.choice, options: _meals, required: true),
      FormFieldSpec('description', 'What you ate', required: true, hint: '2 rotis, dal, sabzi'),
      FormFieldSpec('calories', 'Calories', kind: FieldKind.number, suffix: 'kcal', min: 0, max: 10000, decimals: false),
      FormFieldSpec('protein_g', 'Protein', kind: FieldKind.number, suffix: 'g', min: 0, max: 1000),
      FormFieldSpec('carbs_g', 'Carbs', kind: FieldKind.number, suffix: 'g', min: 0, max: 1000),
      FormFieldSpec('fat_g', 'Fat', kind: FieldKind.number, suffix: 'g', min: 0, max: 1000),
    ], onDelete: m == null ? null : () => Rows.instance.delete('meals', {'id': m['id']}));
    if (v == null || !mounted) return reload();
    if (await attempt(context, () => m == null ? Rows.instance.insert('meals', {...v, 'eaten_on': _date, 'source': draft?.source ?? 'manual', 'items': ?draft?.items}) : Rows.instance.update('meals', {'id': m['id']}, v))) reload();
  }

  Future<void> _drink((String, String, String, num) d) async {
    final now = TimeOfDay.now();
    final row = {
      'drunk_on': _date,
      'drunk_at': _date == todayIso() ? '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}' : null,
      'kind': d.$3,
      'label': d.$2,
      'caffeine_mg': d.$3 == 'caffeine' ? d.$4 : null,
      'alcohol_units': d.$3 == 'alcohol' ? d.$4 : null,
    };
    if (await attempt(context, () => Rows.instance.insert('drinks', row), done: '${d.$1} ${d.$2} logged')) reload();
  }

  /// A drink that isn't on the quick list: cold coffee, a cocktail…
  Future<void> _otherDrink() async {
    final v = await showFormSheet(context, title: 'Log a drink', initial: {'kind': 'caffeine'}, fields: const [
      FormFieldSpec('kind', 'Kind', kind: FieldKind.choice, options: {'caffeine': '☕ Caffeine', 'alcohol': '🍷 Alcohol'}, required: true),
      FormFieldSpec('label', 'Drink', required: true, hint: 'Cold coffee'),
      FormFieldSpec('amount', 'Caffeine (mg) or standard drinks', kind: FieldKind.number, required: true, min: 0, max: 2000),
      FormFieldSpec('drunk_at', 'Time (optional)', kind: FieldKind.time),
    ]);
    if (v == null || !mounted) return;
    final alcohol = v['kind'] == 'alcohol';
    final row = {
      'drunk_on': _date,
      'drunk_at': v['drunk_at'],
      'kind': v['kind'],
      'label': '${v['label']}'.trim(),
      'caffeine_mg': alcohol ? null : v['amount'],
      'alcohol_units': alcohol ? v['amount'] : null,
    };
    if (await attempt(context, () => Rows.instance.insert('drinks', row), done: '${row['label']} logged')) reload();
  }

  Future<void> _toggleFast() async {
    if (_fast == null) {
      final hours = await showModalBottomSheet<int>(
        context: context,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Start a fast', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final h in [12, 14, 16, 18, 20, 24]) ActionChip(label: Text('$h:${24 - h > 0 ? 24 - h : 0}'), onPressed: () => Navigator.pop(ctx, h))]),
          ]),
        ),
      );
      if (hours == null || !mounted) return;
      if (await attempt(context, () => Rows.instance.insert('fasts', {'started_at': DateTime.now().toUtc().toIso8601String(), 'target_hours': hours}), done: 'Fast started. You’ve got this.')) reload();
    } else {
      final f = _fast!;
      final started = DateTime.parse(f['started_at']);
      var end = DateTime.now().toUtc();
      if (!end.isAfter(started)) end = started.add(const Duration(minutes: 1));
      final hrs = end.difference(started).inMinutes / 60;
      if (await attempt(context, () => Rows.instance.update('fasts', {'id': f['id']}, {'ended_at': end.toIso8601String()}), done: hrs >= asNum(f['target_hours']) ? '🎉 Fast complete: ${hrs.toStringAsFixed(1)} h' : 'Fast ended at ${hrs.toStringAsFixed(1)} h')) reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (loading) return waiting;
    num sum(String k) => _mealsRows.fold<num>(0, (s, m) => s + asNum(m[k]));
    final cal = sum('calories'), protein = sum('protein_g'), carbs = sum('carbs_g'), fat = sum('fat_g');
    final calGoal = asNumOrNull(_settings['calorie_goal']);
    final proteinGoal = asNumOrNull(_settings['protein_goal_g']);
    final caffeine = _drinks.where((d) => d['kind'] == 'caffeine').fold<num>(0, (s, d) => s + asNum(d['caffeine_mg']));
    final alcohol = _drinks.where((d) => d['kind'] == 'alcohol').fold<num>(0, (s, d) => s + asNum(d['alcohol_units']));
    final limit = asNum(_settings['caffeine_limit_mg'] ?? 400);
    final isToday = _date == todayIso();
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
        Row(children: [
          IconButton(onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left)),
          Expanded(child: Text(isToday ? 'Today' : longDate(_date), textAlign: TextAlign.center, style: TextStyle(color: p.text, fontWeight: FontWeight.w600))),
          IconButton(onPressed: isToday ? null : () => _shift(1), icon: const Icon(Icons.chevron_right)),
        ]),
        GlassCard(
          child: Row(children: [
            SizedBox(
              width: 96,
              height: 96,
              child: Stack(alignment: Alignment.center, children: [
                SizedBox.expand(child: CircularProgressIndicator(value: calGoal == null ? 0 : (cal / calGoal).clamp(0, 1).toDouble(), strokeWidth: 9, strokeCap: StrokeCap.round, backgroundColor: p.surface2, color: calGoal != null && cal > calGoal ? p.warn : p.good)),
                Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('${cal.round()}', style: TextStyle(color: p.text, fontSize: 22, fontWeight: FontWeight.w800)),
                  Text(calGoal == null ? 'kcal' : 'of ${calGoal.round()}', style: TextStyle(color: p.muted, fontSize: 11)),
                ]),
              ]),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(children: [
                _macro(p, 'Protein', protein, proteinGoal, const Color(0xFF8B5CF6)),
                _macro(p, 'Carbs', carbs, null, const Color(0xFFF59E0B)),
                _macro(p, 'Fat', fat, null, const Color(0xFF0EA5E9)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        for (final meal in _meals.keys)
          if (_mealsRows.any((m) => m['meal'] == meal))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GlassCard(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CardTitle('${_mealEmoji[meal]} ${_meals[meal]}', trailing: Text('${_mealsRows.where((m) => m['meal'] == meal).fold<num>(0, (s, m) => s + asNum(m['calories'])).round()} kcal', style: TextStyle(color: p.muted, fontSize: 12))),
                  for (final m in _mealsRows.where((m) => m['meal'] == meal))
                    InkWell(
                      onTap: () => _addMeal(m),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(children: [
                          Expanded(child: Text(m['description'], style: TextStyle(color: p.text))),
                          Text([if (m['calories'] != null) '${asNum(m['calories']).round()} kcal', if (m['protein_g'] != null) '${asNum(m['protein_g']).round()}g P'].join(' · '), style: TextStyle(color: p.muted, fontSize: 12)),
                        ]),
                      ),
                    ),
                ]),
              ),
            ),
        OutlinedButton.icon(onPressed: _addMeal, icon: const Icon(Icons.add), label: const Text('Log a meal')),
        const SizedBox(height: 12),
        GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CardTitle('Caffeine & alcohol', trailing: Text('${caffeine.round()} / ${limit.round()} mg${alcohol > 0 ? ' · ${alcohol.toStringAsFixed(1)} units' : ''}', style: TextStyle(color: caffeine > limit ? p.bad : p.muted, fontSize: 12))),
            Bar(limit == 0 ? 0 : caffeine / limit, color: caffeine > limit ? p.bad : const Color(0xFF92400E)),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final d in _quickDrinks) ActionChip(avatar: Text(d.$1), label: Text(d.$2), onPressed: () => _drink(d)),
              ActionChip(avatar: const Icon(Icons.add, size: 16), label: const Text('Other'), onPressed: _otherDrink),
            ]),
            if (_drinks.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final d in _drinks)
                  InputChip(
                    label: Text('${d['label']}${d['drunk_at'] != null ? ' ${(d['drunk_at'] as String).substring(0, 5)}' : ''}', style: const TextStyle(fontSize: 12)),
                    onDeleted: () async {
                      if (await attempt(context, () => Rows.instance.delete('drinks', {'id': d['id']}))) reload();
                    },
                  ),
              ]),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        _fastCard(p),
        const SizedBox(height: 12),
        WeightGoalCard(onChanged: reload),
      ]),
    );
  }

  Widget _macro(Palette p, String label, num v, num? goal, Color c) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: Text(label, style: TextStyle(color: p.muted, fontSize: 12))), Text('${v.round()}${goal == null ? '' : ' / ${goal.round()}'} g', style: TextStyle(color: p.text, fontSize: 12, fontWeight: FontWeight.w600))]),
          const SizedBox(height: 3),
          Bar(goal == null ? (v / 150).toDouble() : (v / goal).toDouble(), color: c, height: 5),
        ]),
      );

  Widget _fastCard(Palette p) {
    final f = _fast;
    if (f == null) {
      return GlassCard(
        onTap: _toggleFast,
        child: Row(children: [
          const GradientIcon('⏳'),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Fasting', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
            Text('Start a 12 to 24-hour fast', style: TextStyle(color: p.muted, fontSize: 12)),
          ])),
          Icon(Icons.play_circle_outline, color: p.accent),
        ]),
      );
    }
    final started = DateTime.parse(f['started_at']).toLocal();
    final target = asNum(f['target_hours']);
    final mins = DateTime.now().difference(started).inMinutes;
    final pct = mins / (target * 60);
    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle('⏳ Fasting · ${target.round()}h goal', trailing: TextButton(onPressed: _toggleFast, child: const Text('End fast'))),
        Text('${mins ~/ 60}h ${mins % 60}m', style: TextStyle(color: p.text, fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Bar(pct.toDouble(), height: 10),
        const SizedBox(height: 4),
        Text(pct >= 1 ? 'Goal reached. Break it gently.' : 'Ends around ${TimeOfDay.fromDateTime(started.add(Duration(minutes: (target * 60).round()))).format(context)}', style: TextStyle(color: p.muted, fontSize: 12)),
      ]),
    );
  }
}

class _FoodPicker extends StatefulWidget {
  const _FoodPicker();
  @override
  State<_FoodPicker> createState() => _FoodPickerState();
}

class _FoodPickerState extends State<_FoodPicker> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final list = commonFoods.where((f) => f.$1.toLowerCase().contains(_q.toLowerCase())).toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(children: [
          TextField(autofocus: true, onChanged: (v) => setState(() => _q = v), decoration: const InputDecoration(hintText: 'Search 40+ common foods', prefixIcon: Icon(Icons.search))),
          const SizedBox(height: 6),
          if (Pro.ai) ...[
            Row(children: [
              Expanded(child: _Quick(icon: Icons.photo_camera_outlined, label: 'Snap it', onTap: () => Navigator.pop(context, 'camera'))),
              const SizedBox(width: 8),
              Expanded(child: _Quick(icon: Icons.photo_library_outlined, label: 'From photos', onTap: () => Navigator.pop(context, 'gallery'))),
              const SizedBox(width: 8),
              Expanded(child: _Quick(icon: Icons.auto_awesome_outlined, label: 'Describe it', onTap: () => Navigator.pop(context, 'text'))),
            ]),
            const SizedBox(height: 6),
          ],
          ListTile(
            leading: const Icon(Icons.qr_code_scanner),
            title: const Text('Scan a barcode'),
            subtitle: Pro.pro ? null : const Text('Part of Pro'),
            onTap: () => Pro.pro ? Navigator.pop(context, 'barcode') : openPro(context),
          ),
          ListTile(leading: const Icon(Icons.edit_note), title: const Text('Type it in yourself'), onTap: () => Navigator.pop(context)),
          Expanded(
            child: ListView(children: [
              for (final f in list)
                ListTile(
                  dense: true,
                  title: Text(f.$1, style: TextStyle(color: p.text)),
                  subtitle: Text('${f.$3}g protein · ${f.$4}g carbs · ${f.$5}g fat', style: TextStyle(color: p.muted, fontSize: 12)),
                  trailing: Text('${f.$2} kcal', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                  onTap: () => Navigator.pop(context, f),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Quick extends StatelessWidget {
  const _Quick({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(children: [
        Icon(icon, color: p.accent),
        const SizedBox(height: 6),
        Text(label, style: TextStyle(color: p.text, fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class _Groceries extends StatefulWidget {
  const _Groceries();
  @override
  State<_Groceries> createState() => _GroceriesState();
}

class _GroceriesState extends State<_Groceries> with Loader {
  List<Map<String, dynamic>> _items = [];
  final _c = TextEditingController();

  @override
  Future<void> fetch() async => _items = await Rows.instance.list('grocery_items', order: 'created_at');

  Future<void> _add() async {
    final name = _c.text.trim();
    if (name.isEmpty) return;
    _c.clear();
    // "Milk 2 L" → name + quantity
    final m = RegExp(r'^(.*?)\s+(\d[\w .]*)$').firstMatch(name);
    if (await attempt(context, () => Rows.instance.insert('grocery_items', {'name': m?.group(1) ?? name, 'quantity': m?.group(2), 'done': false}))) reload();
  }

  Future<void> _toggle(Map<String, dynamic> i) async {
    final done = i['done'] != true;
    setState(() => i['done'] = done);
    await attempt(context, () async {
      await Rows.instance.update('grocery_items', {'id': i['id']}, {'done': done, 'done_at': done ? DateTime.now().toUtc().toIso8601String() : null});
      // Bought things move into the pantry, as on the web.
      if (done) {
        final pantry = await Rows.instance.list('pantry_items');
        final existing = pantry.where((x) => (x['name'] as String).toLowerCase() == (i['name'] as String).toLowerCase()).firstOrNull;
        if (existing == null) {
          await Rows.instance.insert('pantry_items', {'name': i['name'], 'quantity': 1});
        } else {
          await Rows.instance.update('pantry_items', {'id': existing['id']}, {'quantity': asNum(existing['quantity']) + 1});
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final open = _items.where((i) => i['done'] != true).toList(), done = _items.where((i) => i['done'] == true).toList();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
      TextField(controller: _c, onSubmitted: (_) => _add(), textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: 'Add to the list, e.g. Milk 2 L', suffixIcon: IconButton(onPressed: _add, icon: const Icon(Icons.add)))),
      const SizedBox(height: 12),
      if (loading) Padding(padding: const EdgeInsets.only(top: 48), child: waiting),
      if (!loading && _items.isEmpty) const EmptyState(emoji: '🛒', title: 'Your grocery list is empty'),
      if (open.isNotEmpty) GlassCard(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(children: [for (final i in open) _row(p, i)])),
      if (done.isNotEmpty) ...[
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Text('Bought (moved to the pantry)', style: TextStyle(color: p.muted, fontSize: 12))),
          TextButton(onPressed: () async {
            for (final i in done) {
              await Rows.instance.delete('grocery_items', {'id': i['id']});
            }
            reload();
          }, child: const Text('Clear')),
        ]),
        GlassCard(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(children: [for (final i in done) _row(p, i)])),
      ],
    ]);
  }

  Widget _row(Palette p, Map<String, dynamic> i) => CheckboxListTile(
        dense: true,
        controlAffinity: ListTileControlAffinity.leading,
        value: i['done'] == true,
        onChanged: (_) => _toggle(i),
        title: Text(i['name'], style: TextStyle(color: i['done'] == true ? p.muted : p.text, decoration: i['done'] == true ? TextDecoration.lineThrough : null)),
        secondary: i['quantity'] == null ? null : Text(i['quantity'], style: TextStyle(color: p.muted, fontSize: 12)),
      );
}

class _Pantry extends StatefulWidget {
  const _Pantry();
  @override
  State<_Pantry> createState() => _PantryState();
}

class _PantryState extends State<_Pantry> with Loader {
  List<Map<String, dynamic>> _items = [];

  @override
  Future<void> fetch() async => _items = await Rows.instance.list('pantry_items', order: 'name');

  Future<void> _edit([Map<String, dynamic>? i]) async {
    final v = await showFormSheet(context, title: i == null ? 'Add to pantry' : i['name'], initial: i ?? {'quantity': 1}, fields: const [
      FormFieldSpec('name', 'Item', required: true),
      FormFieldSpec('quantity', 'How much', kind: FieldKind.number, required: true, min: 0, max: 100000),
      FormFieldSpec('unit', 'Unit', hint: 'kg, pack'),
      FormFieldSpec('low_at', 'Warn when at or below', kind: FieldKind.number, min: 0, max: 100000),
      FormFieldSpec('expires_on', 'Expires', kind: FieldKind.date),
    ], onDelete: i == null ? null : () => Rows.instance.delete('pantry_items', {'id': i['id']}));
    if (v == null || !mounted) return reload();
    if (await attempt(context, () => i == null ? Rows.instance.insert('pantry_items', v) : Rows.instance.update('pantry_items', {'id': i['id']}, v))) reload();
  }

  Future<void> _toList(Map<String, dynamic> i) async {
    if (await attempt(context, () => Rows.instance.insert('grocery_items', {'name': i['name'], 'done': false}), done: 'Added ${i['name']} to groceries')) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final today = todayIso();
    bool low(Map<String, dynamic> i) => i['low_at'] != null && asNum(i['quantity']) <= asNum(i['low_at']);
    int? daysLeft(Map<String, dynamic> i) => i['expires_on'] == null ? null : parseIso(i['expires_on']).difference(parseIso(today)).inDays;
    return Stack(children: [
      ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
        if (loading) Padding(padding: const EdgeInsets.only(top: 48), child: waiting),
        if (!loading && _items.isEmpty) const EmptyState(emoji: '🫙', title: 'Nothing in the pantry yet', hint: 'Things you tick off on the grocery list land here.'),
        for (final i in _items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GlassCard(
              onTap: () => _edit(i),
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(i['name'], style: TextStyle(color: p.text, fontWeight: FontWeight.w500)),
                    Wrap(spacing: 6, children: [
                      Text('${_n(i['quantity'])} ${i['unit'] ?? ''}'.trim(), style: TextStyle(color: p.muted, fontSize: 12)),
                      if (low(i)) Pill('Running low', color: p.warn),
                      if (daysLeft(i) != null && daysLeft(i)! <= 3) Pill(daysLeft(i)! < 0 ? 'Expired' : daysLeft(i) == 0 ? 'Expires today' : 'Expires in ${daysLeft(i)}d', color: p.bad),
                    ]),
                  ]),
                ),
                IconButton(onPressed: () async {
                  final q = (asNum(i['quantity']) - 1).clamp(0, 100000);
                  if (await attempt(context, () => Rows.instance.update('pantry_items', {'id': i['id']}, {'quantity': q}))) reload();
                }, icon: const Icon(Icons.remove_circle_outline)),
                IconButton(onPressed: () => _toList(i), tooltip: 'Add to groceries', icon: Icon(Icons.add_shopping_cart, color: p.accent)),
              ]),
            ),
          ),
      ]),
      Positioned(right: 16, bottom: 16, child: AddFab(onPressed: _edit)),
    ]);
  }
}

String _n(dynamic v) {
  final n = asNum(v);
  return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
}
