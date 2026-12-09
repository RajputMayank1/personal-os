import 'package:flutter/material.dart';

import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';

const noteColors = ['default', 'red', 'orange', 'yellow', 'green', 'teal', 'blue', 'purple', 'pink', 'gray'];

Color noteTint(String? c, Palette p) => switch (c) {
      'red' => const Color(0xFFF87171),
      'orange' => const Color(0xFFFB923C),
      'yellow' => const Color(0xFFFACC15),
      'green' => const Color(0xFF4ADE80),
      'teal' => const Color(0xFF2DD4BF),
      'blue' => const Color(0xFF60A5FA),
      'purple' => const Color(0xFFA78BFA),
      'pink' => const Color(0xFFF472B6),
      'gray' => const Color(0xFF9CA3AF),
      _ => p.surface,
    };

/// Notes and checklists, pinned first, searchable.
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});
  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> with Loader {
  List<Map<String, dynamic>> _notes = [];
  String _q = '';

  @override
  Future<void> fetch() async => _notes = await Rows.instance.list('notes', eq: {'archived': false}, order: 'updated_at', ascending: false);

  Future<void> _open([Map<String, dynamic>? n]) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => NoteEditor(note: n)));
    reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final q = _q.toLowerCase();
    final shown = _notes.where((n) => q.isEmpty || '${n['title'] ?? ''} ${n['body'] ?? ''} ${(n['items'] as List?)?.map((i) => i['text']).join(' ') ?? ''}'.toLowerCase().contains(q)).toList()
      ..sort((a, b) => (b['pinned'] == true ? 1 : 0) - (a['pinned'] == true ? 1 : 0));
    final cols = [<Map<String, dynamic>>[], <Map<String, dynamic>>[]];
    for (var i = 0; i < shown.length; i++) {
      cols[i % 2].add(shown[i]);
    }
    return AreaPage(
      title: 'Notes',
      fab: AddFab(onPressed: _open),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
                TextField(onChanged: (v) => setState(() => _q = v.trim()), decoration: const InputDecoration(hintText: 'Search notes', prefixIcon: Icon(Icons.search))),
                const SizedBox(height: 12),
                if (_notes.isEmpty) const EmptyState(emoji: '🗒️', title: 'Jot something down', hint: 'Ideas, lists, quotes. Make it a checklist, give it a colour, pin what matters.'),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final c in cols) ...[
                    Expanded(child: Column(children: [for (final n in c) _card(p, n)])),
                    if (c == cols.first) const SizedBox(width: 10),
                  ],
                ]),
              ]),
            ),
    );
  }

  Widget _card(Palette p, Map<String, dynamic> n) {
    final tint = noteTint(n['color'], p);
    final items = (n['items'] as List?)?.cast<Map>() ?? const [];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: n['color'] == 'default' || n['color'] == null ? p.glass : tint.withValues(alpha: 0.18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: n['color'] == 'default' || n['color'] == null ? p.glassBorder : tint.withValues(alpha: 0.45))),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _open(n),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(n['title'] ?? '', style: TextStyle(color: p.text, fontWeight: FontWeight.w700))),
                if (n['pinned'] == true) Icon(Icons.push_pin, size: 14, color: p.muted),
              ]),
              if ((n['body'] ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(n['body'], maxLines: 8, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.text, fontSize: 13, height: 1.35))),
              for (final i in items.take(6))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(children: [
                    Icon(i['done'] == true ? Icons.check_box : Icons.check_box_outline_blank, size: 15, color: p.muted),
                    const SizedBox(width: 6),
                    Expanded(child: Text('${i['text']}', style: TextStyle(color: i['done'] == true ? p.muted : p.text, fontSize: 13, decoration: i['done'] == true ? TextDecoration.lineThrough : null))),
                  ]),
                ),
              if (items.length > 6) Text('+${items.length - 6} more', style: TextStyle(color: p.muted, fontSize: 12)),
              if ((n['labels'] as List?)?.isNotEmpty ?? false)
                Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 4, children: [for (final l in n['labels'] as List) Pill('#$l', color: p.muted)])),
            ]),
          ),
        ),
      ),
    );
  }
}

class NoteEditor extends StatefulWidget {
  const NoteEditor({super.key, this.note});
  final Map<String, dynamic>? note;
  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  late final _title = TextEditingController(text: widget.note?['title'] ?? '');
  late final _body = TextEditingController(text: widget.note?['body'] ?? '');
  late String _color = widget.note?['color'] ?? 'default';
  late bool _pinned = widget.note?['pinned'] == true;
  late List<Map<String, dynamic>>? _items = (widget.note?['items'] as List?)?.map((i) => <String, dynamic>{'text': i['text'], 'done': i['done'] == true}).toList();
  final _newItem = TextEditingController();
  bool _saved = false;

  Future<void> _save() async {
    if (_saved) return;
    _saved = true;
    final title = _title.text.trim(), body = _body.text.trim();
    final items = _items?.where((i) => (i['text'] as String).trim().isNotEmpty).toList();
    final empty = title.isEmpty && body.isEmpty && (items == null || items.isEmpty);
    final row = {
      'title': title.isEmpty ? null : (title.length > 120 ? title.substring(0, 120) : title),
      'body': body.isEmpty ? null : body,
      'items': items == null || items.isEmpty ? null : items,
      'color': _color,
      'pinned': _pinned,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    try {
      if (widget.note == null) {
        if (!empty) await Rows.instance.insert('notes', row);
      } else if (empty) {
        await Rows.instance.delete('notes', {'id': widget.note!['id']});
      } else {
        await Rows.instance.update('notes', {'id': widget.note!['id']}, row);
      }
    } catch (_) {
      if (mounted) toast(context, "Couldn't save the note");
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return PopScope(
      onPopInvokedWithResult: (_, _) => _save(),
      child: Scaffold(
        backgroundColor: _color == 'default' ? p.bg : Color.alphaBlend(noteTint(_color, p).withValues(alpha: 0.12), p.bg),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          actions: [
            IconButton(onPressed: () => setState(() => _pinned = !_pinned), icon: Icon(_pinned ? Icons.push_pin : Icons.push_pin_outlined)),
            IconButton(
              tooltip: _items == null ? 'Make it a checklist' : 'Back to text',
              onPressed: () => setState(() => _items = _items == null ? [for (final l in _body.text.split('\n')) if (l.trim().isNotEmpty) {'text': l.trim(), 'done': false}] : null),
              icon: Icon(_items == null ? Icons.checklist : Icons.notes),
            ),
            if (widget.note != null)
              IconButton(
                onPressed: () async {
                  _saved = true;
                  await Rows.instance.update('notes', {'id': widget.note!['id']}, {'archived': true});
                  if (context.mounted) Navigator.pop(context);
                },
                icon: const Icon(Icons.archive_outlined),
              ),
          ],
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 40), children: [
          TextField(controller: _title, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: p.text), decoration: const InputDecoration(hintText: 'Title', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false)),
          if (_items == null)
            TextField(controller: _body, autofocus: widget.note == null, maxLines: null, minLines: 12, style: TextStyle(color: p.text, height: 1.5), decoration: const InputDecoration(hintText: 'Write…', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false))
          else ...[
            for (final i in _items!)
              Row(children: [
                Checkbox(value: i['done'] == true, onChanged: (v) => setState(() => i['done'] = v)),
                Expanded(child: Text(i['text'], style: TextStyle(color: i['done'] == true ? p.muted : p.text, decoration: i['done'] == true ? TextDecoration.lineThrough : null))),
                IconButton(onPressed: () => setState(() => _items!.remove(i)), icon: Icon(Icons.close, size: 16, color: p.muted)),
              ]),
            TextField(
              controller: _newItem,
              autofocus: true,
              onSubmitted: (v) {
                if (v.trim().isEmpty) return;
                setState(() => _items!.add({'text': v.trim(), 'done': false}));
                _newItem.clear();
              },
              decoration: const InputDecoration(hintText: 'Add an item', prefixIcon: Icon(Icons.add), border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false),
            ),
          ],
          const SizedBox(height: 20),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in noteColors)
              GestureDetector(
                onTap: () => setState(() => _color = c),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: c == 'default' ? p.surface : noteTint(c, p), border: Border.all(color: c == _color ? p.text : p.border, width: c == _color ? 2.5 : 1)),
                ),
              ),
          ]),
        ]),
      ),
    );
  }
}
