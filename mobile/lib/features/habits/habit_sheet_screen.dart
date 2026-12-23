import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/config.dart';
import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart';
import 'habit_colors.dart';
import 'habits_store.dart';
import 'sheet_calc.dart';

const _optionTones = [
  Color(0xFF0EA5E9), Color(0xFF10B981), Color(0xFFF59E0B), Color(0xFFF43F5E), Color(0xFF8B5CF6), Color(0xFF14B8A6), //
  Color(0xFFF97316), Color(0xFFEC4899), Color(0xFF84CC16), Color(0xFF3B82F6), Color(0xFFD946EF), Color(0xFF78716C),
];
Color optionTone(HabitProperty p, String v) => _optionTones[(p.options.indexOf(v).clamp(0, 99)) % _optionTones.length];

Future<List<HabitProperty>> loadProperties() async => [for (final r in await Rows.instance.list('habit_properties', order: 'sort_order')) HabitProperty.fromRow(r)];

/// Sets one habit's value for one column; null clears it.
Future<void> setHabitProp(Habit h, HabitProperty p, Object? raw) async {
  final parsed = parsePropValue(p, raw);
  if (parsed.error != null) throw ApiError(parsed.error!);
  final props = {...h.props};
  if (parsed.value == null) {
    props.remove(p.id);
  } else {
    props[p.id] = parsed.value;
  }
  await Rows.instance.update('habits', {'id': h.id}, {'props': props});
  h.props
    ..clear()
    ..addAll(props);
}

/// The habit sheet: your habits as a table, a board or a calendar, with your own columns.
class HabitSheetScreen extends StatefulWidget {
  const HabitSheetScreen({super.key, required this.store});
  final HabitsStore store;
  @override
  State<HabitSheetScreen> createState() => _HabitSheetScreenState();
}

class _HabitSheetScreenState extends State<HabitSheetScreen> with Loader {
  List<HabitProperty> _props = [];
  String _view = 'table', _range = 'week', _sort = 'order', _by = 'today';
  late String _anchor = todayIso(), _month = todayIso().substring(0, 7);

  @override
  Future<void> fetch() async => _props = await loadProperties();

  Future<void> _tick(Habit h, String date, String? status) async {
    if (status == 'done') HapticFeedback.lightImpact();
    try {
      await widget.store.setStatus(h, date, status);
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
  }

  Future<void> _editProp(Habit h, HabitProperty p) async {
    final v = await showModalBottomSheet<(bool, Object?)>(context: context, isScrollControlled: true, builder: (_) => _PropValueSheet(habit: h, prop: p));
    if (v == null || !v.$1 || !mounted) return;
    if (await attempt(context, () => setHabitProp(h, p, v.$2))) setState(() {});
  }

  Future<void> _editColumn(HabitProperty? p) async {
    final changed = await showModalBottomSheet<bool>(context: context, isScrollControlled: true, builder: (_) => _ColumnEditor(prop: p, count: _props.length, all: _props));
    if (changed == true) {
      await widget.store.load();
      reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AreaPage(
      title: 'Habit sheet',
      actions: [
        IconButton(tooltip: 'Add a column', onPressed: () => _editColumn(null), icon: const Icon(Icons.view_column_outlined)),
        PopupMenuButton<String>(
          onSelected: (v) => Navigator.push(context, MaterialPageRoute(builder: (_) => v == 'share' ? ShareSetupScreen(store: widget.store, props: _props) : ImportSetupScreen(store: widget.store))),
          itemBuilder: (_) => const [PopupMenuItem(value: 'share', child: Text('Share your setup')), PopupMenuItem(value: 'import', child: Text('Add a shared template'))],
        ),
      ],
      body: loading
          ? waiting
          : ListenableBuilder(
              listenable: widget.store,
              builder: (context, _) {
                final today = todayIso();
                final habits = widget.store.habits;
                return RefreshIndicator(
                  onRefresh: () async {
                    await widget.store.load();
                    await reload();
                  },
                  child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 'table', icon: Icon(Icons.table_chart_outlined, size: 18), label: Text('Table')),
                        ButtonSegment(value: 'board', icon: Icon(Icons.view_week_outlined, size: 18), label: Text('Board')),
                        ButtonSegment(value: 'calendar', icon: Icon(Icons.calendar_month_outlined, size: 18), label: Text('Calendar')),
                      ],
                      selected: {_view},
                      onSelectionChanged: (s) => setState(() => _view = s.first),
                    ),
                    const SizedBox(height: 12),
                    if (habits.isEmpty)
                      const EmptyState(emoji: '🗂️', title: 'No habits yet', hint: 'Add a habit first, then see them all here as a sheet.')
                    else if (_view == 'table')
                      ..._table(context, habits, today)
                    else if (_view == 'board')
                      ..._board(context, habits, today)
                    else
                      ..._calendar(context, habits, today),
                    if (_props.isEmpty && habits.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('Tip: add your own columns, like Area or Priority, with the column button at the top.', style: TextStyle(color: p.muted, fontSize: 12)),
                    ],
                  ]),
                );
              },
            ),
    );
  }

  String _rangeLabel(String today) {
    if (_range == 'month') return monthLabel(_anchor);
    final days = sheetDays('week', _anchor);
    if (days.first.compareTo(today) <= 0 && today.compareTo(days.last) <= 0) return 'This week';
    return '${shortDate(days.first).split(', ').last} – ${shortDate(days.last).split(', ').last}';
  }

  List<Widget> _table(BuildContext context, List<Habit> habits, String today) {
    final p = context.pal;
    final days = sheetDays(_range, _anchor);
    final rows = sortRows(sheetRows(habits, widget.store.logs, days, today), _sort, _props);
    final totals = dayTotals(rows, today);
    final canNext = sheetDays(_range, shiftAnchor(_range, _anchor, 1)).first.compareTo(today) <= 0;
    const rowH = 46.0, nameW = 150.0, cellW = 40.0, propW = 96.0;
    Widget headerCell(String t, double w, {bool strong = false}) => SizedBox(
          width: w,
          height: 38,
          child: Center(child: Text(t, textAlign: TextAlign.center, style: TextStyle(color: strong ? p.accent : p.muted, fontSize: 11, fontWeight: FontWeight.w700))),
        );
    return [
      Row(children: [
        SegmentedButton<String>(
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: const [ButtonSegment(value: 'week', label: Text('Week')), ButtonSegment(value: 'month', label: Text('Month'))],
          selected: {_range},
          onSelectionChanged: (s) => setState(() {
            _range = s.first;
            _anchor = today;
          }),
        ),
        const Spacer(),
        PopupMenuButton<String>(
          tooltip: 'Sort',
          initialValue: _sort,
          onSelected: (v) => setState(() => _sort = v),
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'order', child: Text('Your order')),
            const PopupMenuItem(value: 'name', child: Text('Name')),
            const PopupMenuItem(value: 'rate', child: Text('Best rate')),
            const PopupMenuItem(value: 'streak', child: Text('Longest streak')),
            for (final x in _props) PopupMenuItem(value: 'prop:${x.id}', child: Text(x.name)),
          ],
          child: Padding(padding: const EdgeInsets.all(8), child: Row(children: [Icon(Icons.sort, size: 18, color: p.muted), const SizedBox(width: 4), Text('Sort', style: TextStyle(color: p.muted))])),
        ),
      ]),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(onPressed: () => setState(() => _anchor = shiftAnchor(_range, _anchor, -1)), icon: const Icon(Icons.chevron_left)),
        SizedBox(width: 150, child: Text(_rangeLabel(today), textAlign: TextAlign.center, style: TextStyle(color: p.text, fontWeight: FontWeight.w600))),
        IconButton(
          onPressed: canNext
              ? () => setState(() {
                    final n = shiftAnchor(_range, _anchor, 1);
                    _anchor = n.compareTo(today) > 0 ? today : n;
                  })
              : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ]),
      GlassCard(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Habit names stay put while the days scroll.
          SizedBox(
            width: nameW,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 38),
              for (final r in rows)
                SizedBox(
                  height: rowH,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12, right: 6),
                    child: Row(children: [
                      Container(width: 4, height: 22, decoration: BoxDecoration(color: habitColor(r.habit.color, p.accent), borderRadius: BorderRadius.circular(2))),
                      const SizedBox(width: 8),
                      Text(r.habit.emoji ?? '✨', style: const TextStyle(fontSize: 16)),
                      const SizedBox(width: 6),
                      Expanded(child: Text(r.habit.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.text, fontSize: 13, fontWeight: FontWeight.w500))),
                    ]),
                  ),
                ),
              SizedBox(height: rowH, child: Padding(padding: const EdgeInsets.only(left: 12), child: Align(alignment: Alignment.centerLeft, child: Text('All habits', style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600))))),
            ]),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: _range == 'month' && days.contains(today),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  for (final x in _props)
                    GestureDetector(onTap: () => _editColumn(x), child: headerCell(x.name, propW)),
                  for (final d in days) headerCell('${weekdayShort[weekdayBit(d)].substring(0, 1)}\n${parseIso(d).day}', cellW, strong: d == today),
                  headerCell('Done', 52),
                  headerCell('Rate', 52),
                  headerCell('🔥', 44),
                ]),
                for (final r in rows)
                  SizedBox(
                    height: rowH,
                    child: Row(children: [
                      for (final x in _props) SizedBox(width: propW, child: _PropCell(habit: r.habit, prop: x, onTap: () => _editProp(r.habit, x))),
                      for (final c in r.cells) SizedBox(width: cellW, child: _Cell(cell: c, color: habitColor(r.habit.color, p.accent), today: today, onTap: () => _tick(r.habit, c.date, nextCellStatus(c.status)))),
                      SizedBox(width: 52, child: Center(child: Text('${r.done}/${r.due}', style: TextStyle(color: p.text, fontSize: 12)))),
                      SizedBox(width: 52, child: Center(child: Text(r.rate == null ? '–' : '${r.rate}%', style: TextStyle(color: (r.rate ?? 0) >= 80 ? p.good : p.text, fontSize: 12, fontWeight: FontWeight.w600)))),
                      SizedBox(width: 44, child: Center(child: Text('${r.streak}', style: TextStyle(color: p.text, fontSize: 12)))),
                    ]),
                  ),
                SizedBox(
                  height: rowH,
                  child: Row(children: [
                    SizedBox(width: propW * _props.length),
                    for (final t in totals)
                      SizedBox(
                        width: cellW,
                        child: Center(
                          child: Text(t.rate == null ? '' : '${t.rate}%', style: TextStyle(color: (t.rate ?? 0) >= 80 ? p.good : p.muted, fontSize: 10, fontWeight: FontWeight.w600)),
                        ),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 8),
      Text('Tap a day: done, then skipped, then clear.', style: TextStyle(color: p.muted, fontSize: 12)),
    ];
  }

  List<Widget> _board(BuildContext context, List<Habit> habits, String today) {
    final p = context.pal;
    final choice = _props.where((x) => x.type == 'select' || x.type == 'checkbox').toList();
    final groups = boardGroups(habits, widget.store.logs, _by, _props, today);
    return [
      Row(children: [
        Text('Group by', style: TextStyle(color: p.muted, fontSize: 12)),
        const SizedBox(width: 8),
        DropdownButton<String>(
          value: _by,
          underline: const SizedBox.shrink(),
          items: [
            const DropdownMenuItem(value: 'today', child: Text("Today's status")),
            const DropdownMenuItem(value: 'time', child: Text('Time of day')),
            const DropdownMenuItem(value: 'kind', child: Text('Build or quit')),
            for (final x in choice) DropdownMenuItem(value: 'prop:${x.id}', child: Text(x.name)),
          ],
          onChanged: (v) => setState(() => _by = v ?? 'today'),
        ),
        if (choice.isEmpty) TextButton(onPressed: () => _editColumn(null), child: const Text('Add a choice column')),
      ]),
      const SizedBox(height: 8),
      SizedBox(
        height: 420,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: groups.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            final g = groups[i];
            return SizedBox(
              width: 230,
              child: GlassCard(
                padding: const EdgeInsets.all(10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    if (g.emoji != null) Text('${g.emoji} '),
                    Expanded(child: Text(g.label, style: TextStyle(color: p.text, fontWeight: FontWeight.w700))),
                    Pill('${g.habits.length}', color: p.muted),
                  ]),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView(children: [
                      for (final h in g.habits) _BoardCard(habit: h, status: widget.store.logs[h.id]?[today]?.status, props: _props, onTick: (s) => _tick(h, today, s)),
                      if (g.habits.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text('Nothing here', style: TextStyle(color: p.muted, fontSize: 12))),
                    ]),
                  ),
                ]),
              ),
            );
          },
        ),
      ),
    ];
  }

  List<Widget> _calendar(BuildContext context, List<Habit> habits, String today) {
    final p = context.pal;
    final first = '$_month-01';
    final days = sheetDays('month', first);
    final rows = sheetRows(habits, widget.store.logs, days, today);
    final totals = dayTotals(rows, today);
    final lead = (weekdayBit(first) + 6) % 7;
    final prev = isoDate(DateTime.utc(parseIso(first).year, parseIso(first).month - 1, 1)).substring(0, 7);
    final next = nextMonthStart(first).substring(0, 7);
    return [
      Row(children: [
        IconButton(onPressed: () => setState(() => _month = prev), icon: const Icon(Icons.chevron_left)),
        Expanded(child: Text(monthLabel(first), textAlign: TextAlign.center, style: TextStyle(color: p.text, fontWeight: FontWeight.w700))),
        IconButton(onPressed: next.compareTo(today.substring(0, 7)) <= 0 ? () => setState(() => _month = next) : null, icon: const Icon(Icons.chevron_right)),
      ]),
      GlassCard(
        padding: const EdgeInsets.all(10),
        child: Column(children: [
          Row(children: [for (final w in const ['M', 'T', 'W', 'T', 'F', 'S', 'S']) Expanded(child: Center(child: Text(w, style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w700))))]),
          const SizedBox(height: 6),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 5,
            crossAxisSpacing: 5,
            childAspectRatio: 0.78,
            children: [
              for (var i = 0; i < lead; i++) const SizedBox.shrink(),
              for (final (i, d) in days.indexed)
                () {
                  final t = totals[i];
                  final done = [for (final r in rows) if (r.cells[i].status == 'done') r.habit];
                  final rate = t.rate;
                  final future = d.compareTo(today) > 0;
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: future ? null : () => _dayPicker(d),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: rate == null ? p.surface2.withValues(alpha: future ? 0.2 : 0.5) : Color.lerp(p.surface2, p.good, rate / 100)!.withValues(alpha: 0.35 + 0.5 * rate / 100),
                        border: d == today ? Border.all(color: p.accent, width: 2) : null,
                      ),
                      child: Column(children: [
                        Text('${parseIso(d).day}', style: TextStyle(color: future ? p.muted : p.text, fontSize: 11, fontWeight: FontWeight.w700)),
                        Expanded(
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            children: [for (final h in done.take(4)) Text(h.emoji ?? '•', style: const TextStyle(fontSize: 9))],
                          ),
                        ),
                      ]),
                    ),
                  );
                }(),
            ],
          ),
        ]),
      ),
      const SizedBox(height: 8),
      Text('Greener days are the ones you did more of what was due. Tap a day to tick habits.', style: TextStyle(color: p.muted, fontSize: 12)),
    ];
  }

  Future<void> _dayPicker(String date) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => ListenableBuilder(
          listenable: widget.store,
          builder: (context, _) {
            final p = context.pal;
            final due = widget.store.habits.where((h) => h.startDate.compareTo(date) <= 0).toList();
            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
                child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
                  Text(longDate(date), style: TextStyle(color: p.text, fontSize: 17, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  for (final h in due)
                    () {
                      final s = widget.store.logs[h.id]?[date]?.status;
                      return CheckboxListTile(
                        value: s == 'done',
                        tristate: false,
                        secondary: Text(h.emoji ?? '✨', style: const TextStyle(fontSize: 20)),
                        title: Text(h.name),
                        subtitle: s != null && s != 'done' ? Text(s == 'skip' ? 'Skipped' : s == 'freeze' ? 'Frozen' : s == 'pause' ? 'Paused' : s) : null,
                        onChanged: s == 'pause' ? null : (v) => _tick(h, date, v == true ? 'done' : null),
                      );
                    }(),
                ]),
              ),
            );
          },
        ),
      );
}

class _Cell extends StatelessWidget {
  const _Cell({required this.cell, required this.color, required this.today, required this.onTap});
  final SheetCell cell;
  final Color color;
  final String today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = cell.status;
    final (bg, child) = switch (s) {
      'done' => (color, const Icon(Icons.check, size: 16, color: Colors.white)),
      'skip' => (p.surface2, Icon(Icons.remove, size: 14, color: p.muted)),
      'freeze' => (const Color(0x330EA5E9), const Text('❄️', style: TextStyle(fontSize: 11))),
      'pause' => (p.surface2, Icon(Icons.pause, size: 12, color: p.muted)),
      'partial' => (color.withValues(alpha: 0.35), Icon(Icons.timelapse, size: 13, color: color)),
      _ => (Colors.transparent, cell.due && !cell.locked ? Icon(Icons.circle_outlined, size: 6, color: p.border) : const SizedBox.shrink()),
    };
    return Center(
      child: GestureDetector(
        onTap: cell.locked ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(9),
            border: cell.date == today ? Border.all(color: p.accent, width: 1.5) : s == null && cell.due && !cell.locked ? Border.all(color: p.border) : null,
          ),
          child: Opacity(opacity: cell.locked && s == null ? 0.3 : 1, child: Center(child: child)),
        ),
      ),
    );
  }
}

class _PropCell extends StatelessWidget {
  const _PropCell({required this.habit, required this.prop, required this.onTap});
  final Habit habit;
  final HabitProperty prop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final v = propValue(habit, prop);
    Widget inner;
    if (v == null) {
      inner = Text(prop.type == 'checkbox' ? '☐' : '–', style: TextStyle(color: p.border));
    } else if (prop.type == 'select') {
      final c = optionTone(prop, v as String);
      inner = Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
        child: Text(v, overflow: TextOverflow.ellipsis, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w600)),
      );
    } else if (prop.type == 'checkbox') {
      inner = Icon(Icons.check_box, size: 18, color: p.accent);
    } else {
      inner = Text('$v', overflow: TextOverflow.ellipsis, style: TextStyle(color: p.text, fontSize: 12));
    }
    return InkWell(onTap: onTap, child: Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: inner)));
  }
}

class _BoardCard extends StatelessWidget {
  const _BoardCard({required this.habit, required this.status, required this.props, required this.onTick});
  final Habit habit;
  final String? status;
  final List<HabitProperty> props;
  final ValueChanged<String?> onTick;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = habitColor(habit.color, p.accent);
    final done = status == 'done';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: p.surface.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(14), border: Border.all(color: c.withValues(alpha: 0.35))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(habit.emoji ?? '✨', style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 8),
          Expanded(child: Text(habit.name, style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 13))),
          GestureDetector(
            onTap: () => onTick(done ? null : 'done'),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 26,
              height: 26,
              decoration: BoxDecoration(shape: BoxShape.circle, color: done ? c : Colors.transparent, border: Border.all(color: c, width: 2)),
              child: done ? const Icon(Icons.check, size: 15, color: Colors.white) : null,
            ),
          ),
        ]),
        if (props.any((x) => propValue(habit, x) != null)) ...[
          const SizedBox(height: 6),
          Wrap(spacing: 4, runSpacing: 4, children: [
            for (final x in props)
              if (propValue(habit, x) case final v?)
                Pill(x.type == 'checkbox' ? x.name : '$v', color: x.type == 'select' ? optionTone(x, v as String) : p.muted),
          ]),
        ],
      ]),
    );
  }
}

class _PropValueSheet extends StatefulWidget {
  const _PropValueSheet({required this.habit, required this.prop});
  final Habit habit;
  final HabitProperty prop;
  @override
  State<_PropValueSheet> createState() => _PropValueSheetState();
}

class _PropValueSheetState extends State<_PropValueSheet> {
  late final _text = TextEditingController(text: propValue(widget.habit, widget.prop)?.toString() ?? '');

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final x = widget.prop;
    final v = propValue(widget.habit, x);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${widget.habit.emoji ?? ''} ${widget.habit.name}', style: TextStyle(color: p.muted, fontSize: 13)),
            Text(x.name, style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            if (x.type == 'select')
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final o in x.options)
                  ChoiceChip(
                    label: Text(o),
                    selected: v == o,
                    selectedColor: optionTone(x, o).withValues(alpha: 0.25),
                    showCheckmark: false,
                    labelStyle: TextStyle(color: p.text, fontSize: 13, fontWeight: FontWeight.w500),
                    onSelected: (_) => Navigator.pop(context, (true, v == o ? null : o)),
                  ),
                if (v != null) ActionChip(label: const Text('Clear'), onPressed: () => Navigator.pop(context, (true, null))),
              ])
            else if (x.type == 'checkbox')
              SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(x.name), value: v == true, onChanged: (on) => Navigator.pop(context, (true, on)))
            else ...[
              TextField(
                controller: _text,
                autofocus: true,
                maxLength: x.type == 'text' ? maxPropText : null,
                keyboardType: x.type == 'number' ? const TextInputType.numberWithOptions(decimal: true, signed: true) : TextInputType.text,
                onSubmitted: (_) => Navigator.pop(context, (true, _text.text)),
              ),
              Align(alignment: Alignment.centerRight, child: FilledButton(onPressed: () => Navigator.pop(context, (true, _text.text)), child: const Text('Save'))),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Add, rename or delete a column. Choice columns keep a list of options.
class _ColumnEditor extends StatefulWidget {
  const _ColumnEditor({required this.prop, required this.count, required this.all});
  final HabitProperty? prop;
  final int count;
  final List<HabitProperty> all;
  @override
  State<_ColumnEditor> createState() => _ColumnEditorState();
}

class _ColumnEditorState extends State<_ColumnEditor> {
  late final _name = TextEditingController(text: widget.prop?.name ?? '');
  late final _options = TextEditingController(text: widget.prop?.options.join(', ') ?? '');
  late String _type = widget.prop?.type ?? 'select';
  bool _busy = false;

  Future<void> _save() async {
    final n = _name.text.trim();
    if (n.isEmpty || n.length > 30) return toast(context, 'Give the column a name under 30 characters');
    final opts = _type == 'select' ? splitOptions(_options.text) : <String>[];
    if (_type == 'select' && opts.length < 2) return toast(context, 'Add at least two choices, separated by commas');
    final edit = widget.prop;
    if (edit == null) {
      if (widget.count >= maxProperties) return toast(context, 'You can have up to $maxProperties columns');
      if (widget.all.any((x) => x.name.toLowerCase() == n.toLowerCase())) return toast(context, 'You already have a “$n” column');
    }
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      if (edit == null) {
        await Rows.instance.insert('habit_properties', {'name': n, 'type': _type, 'options': opts, 'sort_order': widget.count});
      } else {
        await Rows.instance.update('habit_properties', {'id': edit.id}, {'name': n, if (edit.type == 'select') 'options': opts});
        if (edit.type == 'select') await _clearValues(edit.id, (v) => !opts.contains('$v'));
      }
    }, done: edit == null ? 'Added “$n”' : 'Saved');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _clearValues(String propId, bool Function(Object?) drop) async {
    final habits = await Rows.instance.list('habits');
    for (final h in habits) {
      final props = h['props'] is Map ? Map<String, dynamic>.from(h['props'] as Map) : <String, dynamic>{};
      if (!props.containsKey(propId) || !drop(props[propId])) continue;
      props.remove(propId);
      await Rows.instance.update('habits', {'id': h['id']}, {'props': props});
    }
  }

  Future<void> _delete() async {
    final edit = widget.prop!;
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      await Rows.instance.delete('habit_properties', {'id': edit.id});
      await _clearValues(edit.id, (_) => true);
    }, done: 'Column deleted');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final edit = widget.prop;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(edit == null ? 'New column' : 'Edit column', style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            TextField(controller: _name, maxLength: 30, decoration: const InputDecoration(labelText: 'Name', hintText: 'e.g. Area, Priority, Cue')),
            if (edit == null) ...[
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final t in propTypes) ChoiceChip(label: Text(t.label), selected: _type == t.id, showCheckmark: false, onSelected: (_) => setState(() => _type = t.id)),
              ]),
              Padding(padding: const EdgeInsets.only(top: 6, bottom: 8), child: Text(propTypes.firstWhere((t) => t.id == _type).hint, style: TextStyle(color: p.muted, fontSize: 12))),
            ],
            if (_type == 'select')
              TextField(controller: _options, maxLines: 2, decoration: const InputDecoration(labelText: 'Choices, separated by commas', hintText: 'Health, Work, Mind')),
            const SizedBox(height: 16),
            Row(children: [
              FilledButton(onPressed: _busy ? null : _save, child: Text(edit == null ? 'Add column' : 'Save')),
              const Spacer(),
              if (edit != null) TextButton(onPressed: _busy ? null : _delete, child: Text('Delete column', style: TextStyle(color: p.bad))),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Turn your habits into a template a friend can add in one tap.
class ShareSetupScreen extends StatefulWidget {
  const ShareSetupScreen({super.key, required this.store, required this.props});
  final HabitsStore store;
  final List<HabitProperty> props;
  @override
  State<ShareSetupScreen> createState() => _ShareSetupScreenState();
}

class _ShareSetupScreenState extends State<ShareSetupScreen> {
  final _title = TextEditingController(text: 'My habits');
  final _by = TextEditingController();
  late final Set<String> _picked = {for (final h in widget.store.habits.take(30)) h.id};

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final habits = widget.store.habits;
    final chosen = habits.where((h) => _picked.contains(h.id)).toList();
    return AreaPage(
      title: 'Share your setup',
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
        Text('Turn your habits into a template a friend can add in one tap. Only the setup is shared, never your ticks, streaks or notes.', style: TextStyle(color: p.muted, fontSize: 13)),
        const SizedBox(height: 12),
        GlassCard(
          child: Column(children: [
            TextField(controller: _title, maxLength: 60, decoration: const InputDecoration(labelText: 'Template name')),
            TextField(controller: _by, maxLength: 40, decoration: const InputDecoration(labelText: 'From (optional)', hintText: 'Your first name')),
          ]),
        ),
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            for (final h in habits)
              CheckboxListTile(
                value: _picked.contains(h.id),
                onChanged: (v) => setState(() => v == true ? _picked.add(h.id) : _picked.remove(h.id)),
                secondary: Text(h.emoji ?? '✨', style: const TextStyle(fontSize: 20)),
                title: Text(h.name),
                subtitle: Text(h.goalValue != null && h.goalUnit != null ? '${h.goalValue} ${h.goalUnit}' : h.kind == 'quit' ? 'Quit' : 'Build'),
              ),
          ]),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: chosen.isEmpty
              ? null
              : () {
                  final link = setupLink(Config.siteUrl, buildSetup(_title.text, _by.text, chosen, widget.props));
                  SharePlus.instance.share(ShareParams(text: 'Try my habit setup on SelfStacker: $link', subject: _title.text));
                },
          icon: const Icon(Icons.ios_share),
          label: Text('Share ${chosen.length} ${chosen.length == 1 ? 'habit' : 'habits'}'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: chosen.isEmpty
              ? null
              : () {
                  Clipboard.setData(ClipboardData(text: setupLink(Config.siteUrl, buildSetup(_title.text, _by.text, chosen, widget.props))));
                  toast(context, 'Link copied');
                },
          icon: const Icon(Icons.link),
          label: const Text('Copy link'),
        ),
      ]),
    );
  }
}

/// Someone shared their habit setup: check it over and add what you want.
class ImportSetupScreen extends StatefulWidget {
  const ImportSetupScreen({super.key, required this.store, this.initialCode = ''});
  final HabitsStore store;
  final String initialCode;
  @override
  State<ImportSetupScreen> createState() => _ImportSetupScreenState();
}

class _ImportSetupScreenState extends State<ImportSetupScreen> {
  late final _code = TextEditingController(text: widget.initialCode);
  Map<String, dynamic>? _setup;
  final Set<int> _skip = {};
  bool _busy = false, _tried = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialCode.isNotEmpty) _read();
  }

  void _read() => setState(() {
        _tried = true;
        _setup = decodeSetup(_code.text);
        _skip.clear();
      });

  Future<void> _import() async {
    final s = _setup!;
    final today = todayIso();
    final shared = [for (final h in s['h'] as List) h as Map<String, dynamic>];
    setState(() => _busy = true);
    String? msg;
    final ok = await attempt(context, () async {
      final active = await Rows.instance.list('habits', eq: {'archived': false});
      final have = {for (final h in active) '${h['name']}'.toLowerCase()};
      final toAdd = [for (final (i, h) in shared.indexed) if (!_skip.contains(i) && !have.contains('${h['n']}'.toLowerCase())) h];
      if (toAdd.isEmpty) throw const ApiError('You already track all of these habits');
      if (active.length + toAdd.length > 30) throw ApiError('This adds ${toAdd.length} habits and you can have up to 30. Archive a few first.');
      // Match each shared column to one of yours, or make it.
      final props = await loadProperties();
      final colIds = <String?>[];
      for (final (i, c) in (s['cols'] as List).indexed) {
        final used = toAdd.any((h) => (h['p'] as Map?)?.containsKey('$i') ?? false);
        final match = props.where((x) => x.name.toLowerCase() == '${c['n']}'.toLowerCase()).firstOrNull;
        if (match != null) {
          if (match.type != c['t']) {
            colIds.add(null);
            continue;
          }
          if (c['t'] == 'select') {
            final merged = cleanOptions([...match.options, ...((c['o'] as List?) ?? const []).map((o) => '$o')]);
            if (merged.length != match.options.length) {
              await Rows.instance.update('habit_properties', {'id': match.id}, {'options': merged});
              match.options = merged;
            }
          }
          colIds.add(match.id);
        } else if (used && props.length < maxProperties) {
          final made = await Rows.instance.insert('habit_properties', {'name': c['n'], 'type': c['t'], 'options': c['t'] == 'select' ? (c['o'] ?? []) : [], 'sort_order': props.length});
          final mp = HabitProperty.fromRow(made);
          props.add(mp);
          colIds.add(mp.id);
        } else {
          colIds.add(null);
        }
      }
      for (final (i, h) in toAdd.indexed) {
        final values = <String, dynamic>{};
        for (final e in ((h['p'] as Map?) ?? const {}).entries) {
          final id = colIds.elementAtOrNull(int.tryParse('${e.key}') ?? -1);
          final pr = id == null ? null : props.where((x) => x.id == id).firstOrNull;
          if (pr == null) continue;
          final parsed = parsePropValue(pr, e.value);
          if (parsed.error == null && parsed.value != null) values[pr.id] = parsed.value;
        }
        final g = h['g'] as List?;
        await Rows.instance.insert('habits', {
          'name': h['n'],
          'emoji': h['e'],
          'kind': h['k'],
          'days': h['d'],
          'color': h['c'],
          'time_of_day': h['t'] ?? 'any',
          'goal_value': g?[0],
          'goal_unit': g?[1],
          'start_date': today,
          'sort_order': active.length + i,
          'props': values,
        });
      }
      final skipped = shared.length - _skip.length - toAdd.length;
      msg = 'Added ${toAdd.length} ${toAdd.length == 1 ? 'habit' : 'habits'}${skipped > 0 ? ' ($skipped you already had)' : ''}';
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      HapticFeedback.mediumImpact();
      await widget.store.load();
      if (!mounted) return;
      toast(context, msg!);
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = _setup;
    final have = {for (final h in widget.store.habits) h.name.toLowerCase()};
    return AreaPage(
      title: 'Add a habit template',
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
        if (s == null) ...[
          Text("Someone shared their habit setup with you. Paste the link or code, check it over, untick anything you don't want, and add the rest.", style: TextStyle(color: p.muted, fontSize: 13)),
          const SizedBox(height: 12),
          if (_tried) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text("That link or code doesn't look right. It may have been cut short when it was copied.", style: TextStyle(color: p.bad, fontSize: 13))),
          TextField(controller: _code, maxLines: 4, style: const TextStyle(fontFamily: 'monospace', fontSize: 12), decoration: const InputDecoration(labelText: 'Template link or code', hintText: 'https://…/habits/import#… or the code')),
          const SizedBox(height: 8),
          Row(children: [
            FilledButton(onPressed: _read, child: const Text('Read it')),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: () async {
                final d = await Clipboard.getData('text/plain');
                if (d?.text != null) {
                  _code.text = d!.text!;
                  _read();
                }
              },
              icon: const Icon(Icons.content_paste, size: 18),
              label: const Text('Paste'),
            ),
          ]),
        ] else ...[
          Text('${s['title']}', style: TextStyle(color: p.text, fontSize: 20, fontWeight: FontWeight.w700)),
          Text('${(s['h'] as List).length} habits${s['by'] != null ? ' · from ${s['by']}' : ''}', style: TextStyle(color: p.muted, fontSize: 13)),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              for (final (i, h) in (s['h'] as List).indexed)
                () {
                  final mine = have.contains('${h['n']}'.toLowerCase());
                  final g = h['g'] as List?;
                  return CheckboxListTile(
                    value: !mine && !_skip.contains(i),
                    onChanged: mine ? null : (v) => setState(() => v == true ? _skip.remove(i) : _skip.add(i)),
                    secondary: Text('${h['e'] ?? '✨'}', style: const TextStyle(fontSize: 20)),
                    title: Text('${h['n']}'),
                    subtitle: Text(mine ? 'You have it' : '${h['k'] == 'quit' ? 'Quit' : 'Build'}${g != null ? ' · ${g[0]} ${g[1]}' : ''}'),
                  );
                }(),
            ]),
          ),
          const SizedBox(height: 12),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)), onPressed: _busy ? null : _import, child: Text(_busy ? 'Adding…' : 'Add these habits')),
          const SizedBox(height: 6),
          Text('They start today. You can change days, goals and colours after adding.', style: TextStyle(color: p.muted, fontSize: 12)),
          TextButton(onPressed: () => setState(() => _setup = null), child: const Text('Use a different code')),
        ],
      ]),
    );
  }
}
