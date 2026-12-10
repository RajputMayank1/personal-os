import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../pro/pro_gate.dart';

const _avatarColors = [Color(0xFF4C6EF5), Color(0xFFE64980), Color(0xFF2F9E44), Color(0xFFF08C00), Color(0xFF7048E8), Color(0xFF1098AD)];

/// Shared lists with your household: groceries and to-dos everyone can tick.
class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key});

  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> with Loader {
  Map<String, dynamic>? _home;
  List<Map<String, dynamic>> _members = [];
  List<Map<String, dynamic>> _items = [];
  String _kind = 'grocery';
  final _add = TextEditingController();

  String get _me => Rows.instance.uid;

  @override
  Future<void> fetch() async {
    final mine = await Rows.instance.list('household_members', eq: {'user_id': _me});
    if (mine.isEmpty) {
      _home = null;
      return;
    }
    final hid = mine.first['household_id'];
    final r = await Future.wait([
      Rows.instance.list('households', eq: {'id': hid}),
      Rows.instance.list('household_members', eq: {'household_id': hid}, order: 'joined_at'),
      Rows.instance.list('household_items', eq: {'household_id': hid}, order: 'created_at'),
    ]);
    _home = r[0].isEmpty ? null : r[0].first;
    _members = r[1];
    _items = r[2];
  }

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  String _name(String? uid) => uid == null ? '' : uid == _me ? 'You' : '${_members.where((m) => m['user_id'] == uid).firstOrNull?['display_name'] ?? 'Someone'}';
  Color _color(String? uid) => _avatarColors[(_members.indexWhere((m) => m['user_id'] == uid)).clamp(0, 99) % _avatarColors.length];

  Future<void> _start(bool join) async {
    if (!join && !requirePro(context, 'family')) return;
    final v = await showFormSheet(context, title: join ? 'Join a household' : 'Start a household', saveLabel: join ? 'Join' : 'Create', fields: [
      join ? const FormFieldSpec('code', 'Invite code', required: true, hint: 'From someone in the household') : const FormFieldSpec('name', 'Household name', required: true, hint: 'Sharma home'),
      const FormFieldSpec('me', 'Your name there', required: true, hint: 'How others see you'),
    ]);
    if (v == null || !mounted) return;
    final ok = await attempt(
      context,
      () => join ? Rows.instance.rpc('join_household', {'p_code': v['code'], 'p_display_name': v['me']}) : Rows.instance.rpc('create_household', {'p_name': v['name'], 'p_display_name': v['me']}),
    );
    if (ok) reload();
  }

  Future<void> _addItem() async {
    final text = _add.text.trim();
    if (text.isEmpty || _home == null) return;
    _add.clear();
    // "Milk 2 L" keeps the quantity apart, like the web app.
    final m = RegExp(r'^(.*?)\s+(\d+(?:\.\d+)?\s*(?:kg|g|l|ml|L|pcs|dozen|packs?)?)$').firstMatch(text);
    final ok = await attempt(context, () => Rows.instance.insert('household_items', {
          'household_id': _home!['id'],
          'kind': _kind,
          'title': m != null && _kind == 'grocery' ? m.group(1) : text,
          if (m != null && _kind == 'grocery') 'quantity': m.group(2),
          'created_by': _me,
        }));
    if (ok) reload();
  }

  Future<void> _toggle(Map<String, dynamic> i) async {
    final done = i['done_at'] == null;
    final values = {'done_at': done ? DateTime.now().toUtc().toIso8601String() : null, 'done_by': done ? _me : null};
    setState(() => i.addAll(values));
    await attempt(context, () => Rows.instance.update('household_items', {'id': i['id']}, values));
  }

  Future<void> _edit(Map<String, dynamic> i) async {
    final v = await showFormSheet(context, title: i['kind'] == 'grocery' ? 'Grocery' : 'To-do', fields: [
      const FormFieldSpec('title', 'What', required: true),
      if (i['kind'] == 'grocery') const FormFieldSpec('quantity', 'How much'),
      if (i['kind'] == 'todo') const FormFieldSpec('due_on', 'By', kind: FieldKind.date),
      if (i['kind'] == 'todo') FormFieldSpec('assigned_to', 'Who', kind: FieldKind.choice, options: {for (final m in _members) '${m['user_id']}': _name(m['user_id'] as String)}),
    ], initial: i, onDelete: () => Rows.instance.delete('household_items', {'id': i['id']}));
    if (!mounted) return;
    if (v != null) await attempt(context, () => Rows.instance.update('household_items', {'id': i['id']}, v));
    reload();
  }

  Future<void> _leave() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Leave the household?'),
        content: const Text('You stop seeing its lists. Someone can invite you back with the code.'),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Stay')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Leave'))],
      ),
    );
    if (yes != true || !mounted) return;
    if (await attempt(context, () => Rows.instance.rpc('leave_household'))) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AreaPage(
      title: 'Family',
      actions: [if (_home != null) PopupMenuButton<String>(onSelected: (_) => _leave(), itemBuilder: (_) => const [PopupMenuItem(value: 'leave', child: Text('Leave household'))])],
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: reload, child: _home == null ? _setup(p) : _lists(p)),
    );
  }

  Widget _setup(Palette p) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 60), children: [
        const EmptyState(emoji: '🏡', title: 'One list for the whole house', hint: 'Share groceries and chores with the people you live with. Everyone sees ticks as they happen.'),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: () => _start(false), icon: const Icon(Icons.add_home_outlined), label: const Text('Start a household')),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: () => _start(true), icon: const Icon(Icons.key_outlined), label: const Text('Join with a code')),
      ]);

  Widget _lists(Palette p) {
    final list = _items.where((i) => i['kind'] == _kind).toList();
    final open = list.where((i) => i['done_at'] == null).toList();
    final done = list.where((i) => i['done_at'] != null).toList()..sort((a, b) => '${b['done_at']}'.compareTo('${a['done_at']}'));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 60), children: [
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${_home!['name']}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.text, letterSpacing: -0.3)),
          const SizedBox(height: 10),
          Row(children: [
            SizedBox(
              height: 34,
              width: 26.0 * _members.length + 10,
              child: Stack(children: [
                for (var i = 0; i < _members.length; i++)
                  Positioned(
                    left: i * 26.0,
                    child: CircleAvatar(
                      radius: 17,
                      backgroundColor: p.surface,
                      child: CircleAvatar(radius: 15, backgroundColor: _color(_members[i]['user_id'] as String), child: Text('${_members[i]['display_name']}'.characters.first.toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13))),
                    ),
                  ),
              ]),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(_members.map((m) => _name(m['user_id'] as String)).join(', '), style: TextStyle(color: p.muted, fontSize: 12), overflow: TextOverflow.ellipsis)),
          ]),
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              Clipboard.setData(ClipboardData(text: '${_home!['invite_code']}'));
              toast(context, 'Invite code copied');
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(10)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('Invite code  ', style: TextStyle(color: p.muted, fontSize: 12)),
                Text('${_home!['invite_code']}', style: TextStyle(color: p.text, fontWeight: FontWeight.w700, letterSpacing: 1.5, fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(width: 6),
                Icon(Icons.copy, size: 14, color: p.muted),
              ]),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      SegmentedButton<String>(
        segments: [
          ButtonSegment(value: 'grocery', icon: const Icon(Icons.shopping_basket_outlined, size: 18), label: Text('Groceries ${_items.where((i) => i['kind'] == 'grocery' && i['done_at'] == null).length}')),
          ButtonSegment(value: 'todo', icon: const Icon(Icons.checklist, size: 18), label: Text('To-dos ${_items.where((i) => i['kind'] == 'todo' && i['done_at'] == null).length}')),
        ],
        selected: {_kind},
        onSelectionChanged: (s) => setState(() => _kind = s.first),
      ),
      const SizedBox(height: 12),
      GlassCard(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _add,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(hintText: _kind == 'grocery' ? 'Add to the list… (Milk 2 L)' : 'Add a to-do…', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false),
                  onSubmitted: (_) => _addItem(),
                ),
              ),
              IconButton(onPressed: _addItem, icon: Icon(Icons.add_circle, color: p.accent)),
            ]),
          ),
          if (open.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(_kind == 'grocery' ? 'Nothing to buy. 🎉' : 'All done. 🎉', style: TextStyle(color: p.muted))),
          for (final i in open) _row(p, i),
        ]),
      ),
      if (done.isNotEmpty) ...[
        Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 6), child: Text('DONE RECENTLY', style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2))),
        GlassCard(padding: const EdgeInsets.all(8), child: Column(children: [for (final i in done.take(10)) _row(p, i)])),
      ],
    ]);
  }

  Widget _row(Palette p, Map<String, dynamic> i) {
    final done = i['done_at'] != null;
    final due = i['due_on'] as String?;
    final late = due != null && !done && due.compareTo(todayIso()) < 0;
    final sub = [
      if (i['quantity'] != null) '${i['quantity']}',
      if (due != null) due == todayIso() ? 'Today' : longDate(due),
      if (done) 'by ${_name(i['done_by'] as String?)}' else if (i['created_by'] != null && i['created_by'] != _me) 'added by ${_name(i['created_by'] as String?)}',
    ].join(' · ');
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Checkbox(value: done, onChanged: (_) => _toggle(i)),
      title: Text('${i['title']}', style: TextStyle(color: done ? p.muted : p.text, decoration: done ? TextDecoration.lineThrough : null, fontWeight: FontWeight.w500)),
      subtitle: sub.isEmpty ? null : Text(sub, style: TextStyle(color: late ? p.bad : p.muted, fontSize: 12)),
      trailing: i['assigned_to'] == null
          ? null
          : CircleAvatar(radius: 12, backgroundColor: _color(i['assigned_to'] as String), child: Text(_name(i['assigned_to'] as String).characters.first, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700))),
      onTap: () => _edit(i),
    );
  }
}
