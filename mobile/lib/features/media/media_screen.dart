import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';

const _kinds = {'movie': 'Movie', 'show': 'Show', 'anime': 'Anime', 'game': 'Game', 'podcast': 'Podcast', 'other': 'Other'};
const _kindEmoji = {'movie': '🎬', 'show': '📺', 'anime': '🍥', 'game': '🎮', 'podcast': '🎧', 'other': '✨'};
const _status = {'want': 'Want to', 'in_progress': 'In progress', 'done': 'Done', 'dropped': 'Dropped'};

/// Movies, shows, anime, games and podcasts.
class MediaScreen extends StatefulWidget {
  const MediaScreen({super.key});
  @override
  State<MediaScreen> createState() => _MediaScreenState();
}

class _MediaScreenState extends State<MediaScreen> with Loader {
  List<Map<String, dynamic>> _items = [];
  String _status0 = 'in_progress';
  String? _kind;

  @override
  Future<void> fetch() async => _items = await Rows.instance.list('media_items', order: 'created_at', ascending: false);

  Future<void> _edit([Map<String, dynamic>? m]) async {
    final v = await showFormSheet(context, title: m == null ? 'Add to watchlist' : m['title'], initial: m ?? {'kind': 'show', 'status': 'want'}, fields: const [
      FormFieldSpec('title', 'Title', required: true),
      FormFieldSpec('kind', 'Type', kind: FieldKind.choice, options: _kinds, required: true),
      FormFieldSpec('status', 'Status', kind: FieldKind.choice, options: _status, required: true),
      FormFieldSpec('progress', 'Where you’re up to', hint: 'S2 E5'),
      FormFieldSpec('platform', 'Where', hint: 'Netflix'),
      FormFieldSpec('rating', 'Rating (1–5)', kind: FieldKind.number, min: 1, max: 5, decimals: false),
      FormFieldSpec('notes', 'Notes', kind: FieldKind.longText),
    ], onDelete: m == null ? null : () => Rows.instance.delete('media_items', {'id': m['id']}));
    if (v == null || !mounted) return reload();
    if (v['status'] == 'done') v['finished_on'] = m?['finished_on'] ?? todayIso();
    if (await attempt(context, () => m == null ? Rows.instance.insert('media_items', v) : Rows.instance.update('media_items', {'id': m['id']}, v))) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final shown = _items.where((m) => m['status'] == _status0 && (_kind == null || m['kind'] == _kind)).toList();
    return AreaPage(
      title: 'Watchlist',
      fab: AddFab(onPressed: _edit),
      body: loading
          ? waiting
          : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [for (final s in _status.entries) ButtonSegment(value: s.key, label: FittedBox(fit: BoxFit.scaleDown, child: Text('${s.value} ${_items.where((m) => m['status'] == s.key).length}', maxLines: 1, style: const TextStyle(fontSize: 12))))],
                selected: {_status0},
                onSelectionChanged: (s) => setState(() => _status0 = s.first),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  ChoiceChip(label: const Text('All'), selected: _kind == null, onSelected: (_) => setState(() => _kind = null)),
                  for (final k in _kinds.entries) ...[const SizedBox(width: 6), ChoiceChip(label: Text('${_kindEmoji[k.key]} ${k.value}'), selected: _kind == k.key, onSelected: (_) => setState(() => _kind = k.key))],
                ]),
              ),
              const SizedBox(height: 12),
              if (shown.isEmpty) EmptyState(emoji: '🍿', title: _items.isEmpty ? 'Movies, shows, games, podcasts' : 'Nothing here', hint: _items.isEmpty ? 'Keep track of what you want to watch and what you thought of it.' : null),
              for (final m in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GlassCard(
                    onTap: () => _edit(m),
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      GradientIcon(_kindEmoji[m['kind']] ?? '✨', size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(m['title'], style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                          Text([_kinds[m['kind']], if (m['progress'] != null) m['progress'], if (m['platform'] != null) m['platform']].join(' · '), style: TextStyle(color: p.muted, fontSize: 12)),
                        ]),
                      ),
                      if (m['rating'] != null) Text('★' * (m['rating'] as int), style: const TextStyle(color: Color(0xFFF59E0B))),
                      if (m['status'] == 'want')
                        IconButton(tooltip: 'Start', onPressed: () async {
                          if (await attempt(context, () => Rows.instance.update('media_items', {'id': m['id']}, {'status': 'in_progress'}))) reload();
                        }, icon: Icon(Icons.play_circle_outline, color: p.accent)),
                      if (m['status'] == 'in_progress')
                        IconButton(tooltip: 'Done', onPressed: () async {
                          if (await attempt(context, () => Rows.instance.update('media_items', {'id': m['id']}, {'status': 'done', 'finished_on': todayIso()}), done: 'Done. Tap it to rate.')) reload();
                        }, icon: Icon(Icons.check_circle_outline, color: p.good)),
                    ]),
                  ),
                ),
            ]),
    );
  }
}
