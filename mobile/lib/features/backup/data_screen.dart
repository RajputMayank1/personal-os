import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/share_file.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import 'backup.dart';

/// Settings > Your data: downloads, backup and restore, and recently deleted.
class DataScreen extends StatefulWidget {
  const DataScreen({super.key, this.email});
  final String? email;
  @override
  State<DataScreen> createState() => _DataScreenState();
}

class _DataScreenState extends State<DataScreen> with Loader {
  String? _busy;
  List<(String, String, String, String)> _deleted = []; // table, id, label, at
  RestorePlan? _plan;
  String? _planFile;
  int? _done;
  ({int added, int skipped, int failed})? _result;

  @override
  Future<void> fetch() async {
    final cutoff = DateTime.now().toUtc().subtract(const Duration(days: 30)).toIso8601String();
    final r = await Future.wait([
      Rows.instance.list('tasks', gteColumn: 'deleted_at', gteValue: cutoff),
      Rows.instance.list('transactions', gteColumn: 'deleted_at', gteValue: cutoff),
      Rows.instance.list('profiles'),
    ]);
    final cur = r[2].isEmpty ? 'INR' : '${r[2].first['currency'] ?? 'INR'}'.trim();
    _deleted = [
      for (final t in r[0]) ('tasks', '${t['id']}', 'Task: ${t['title']}', '${t['deleted_at']}'),
      for (final t in r[1])
        (
          'transactions',
          '${t['id']}',
          '${t['type'] == 'transfer' ? 'Transfer' : t['category'] ?? 'Money'}: ${formatMoney(asNum(t['amount']), cur)}${t['description'] != null ? ' · ${t['description']}' : ''}',
          '${t['deleted_at']}',
        ),
    ]..sort((a, b) => b.$4.compareTo(a.$4));
  }

  Future<void> _export(String key, Future<String> Function() make, String name, String mime) async {
    setState(() => _busy = key);
    try {
      final text = await make();
      await shareFile(name, mime, text: text);
    } catch (_) {
      if (mounted) toast(context, "Couldn't make the file. Check your connection and try again.");
    }
    if (mounted) setState(() => _busy = null);
  }

  String get _stamp => todayIso();

  Future<void> _pick() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['json']);
    if (files.isEmpty || !mounted) return;
    final f = files.first;
    if ((await f.length() ?? 0) > 50000000) {
      if (mounted) toast(context, 'That file is too big to be a backup.');
      return;
    }
    final plan = readBackup(await f.xFile.readAsString());
    if (!mounted) return;
    if (plan == null) return toast(context, 'That isn’t a backup file. Use the file from “Everything (JSON)”.');
    setState(() {
      _plan = plan;
      _planFile = f.name;
      _result = null;
    });
  }

  Future<void> _restore() async {
    final plan = _plan;
    if (plan == null) return;
    setState(() => _done = 0);
    try {
      final r = await restore(plan, (n) => mounted ? setState(() => _done = n) : null);
      if (mounted) setState(() => _result = r);
    } catch (_) {
      if (mounted) toast(context, "The restore stopped part way. Run it again: what's already back is skipped.");
    }
    if (mounted) {
      setState(() {
        _done = null;
        _plan = null;
      });
    }
  }

  Future<void> _undelete(String table, String id) async {
    if (await attempt(context, () => Rows.instance.update(table, {'id': id}, {'deleted_at': null}), done: 'Restored')) reload();
  }

  Widget _chip(String key, String label, IconData icon, Future<String> Function() make, String name, String mime) {
    final p = context.pal;
    return ActionChip(
      avatar: _busy == key ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(icon, size: 18, color: p.accent),
      label: Text(label),
      onPressed: _busy != null ? null : () => _export(key, make, name, mime),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final plan = _plan;
    return AreaPage(
      title: 'Your data',
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 48), children: [
        GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardTitle('Download'),
            Text('Everything you’ve recorded is yours. Check-ins (CSV) includes your journal; the Markdown file opens in Obsidian, Notion or any text editor.', style: TextStyle(color: p.muted, fontSize: 13)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _chip('json', 'Everything (JSON)', Icons.data_object, () => exportJson(email: widget.email), 'selfstacker-export-$_stamp.json', 'application/json'),
              _chip('md', 'Journal, notes, tasks and goals (Markdown)', Icons.description_outlined, exportMarkdown, 'selfstacker-$_stamp.md', 'text/markdown'),
              for (final e in csvChoices.entries) _chip(e.key, '${e.value} (CSV)', Icons.table_chart_outlined, () => exportCsv(e.key), 'selfstacker-${e.key}-$_stamp.csv', 'text/csv'),
            ]),
          ]),
        ),
        const SizedBox(height: 12),
        GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardTitle('Backup and restore'),
            Text('The “Everything (JSON)” file is a full backup. Restoring it adds back anything missing from your account, without changing what’s already here.', style: TextStyle(color: p.muted, fontSize: 13)),
            const SizedBox(height: 12),
            if (_done != null && plan != null) ...[
              Text('Restoring… ${_done!} of ${plan.total}', style: TextStyle(color: p.text)),
              const SizedBox(height: 8),
              Bar(_done! / plan.total),
            ] else if (plan != null) ...[
              Text('$_planFile from ${plan.exportedAt.length >= 10 ? longDate(plan.exportedAt.substring(0, 10)) : plan.exportedAt}: ${plan.total} records in ${plan.tables.length} ${plan.tables.length == 1 ? 'section' : 'sections'}.', style: TextStyle(color: p.text)),
              const SizedBox(height: 4),
              Text('Your profile and settings aren’t changed.', style: TextStyle(color: p.muted, fontSize: 12)),
              const SizedBox(height: 10),
              Row(children: [
                FilledButton(onPressed: _restore, child: const Text('Restore')),
                const SizedBox(width: 8),
                TextButton(onPressed: () => setState(() => _plan = null), child: const Text('Cancel')),
              ]),
            ] else
              OutlinedButton.icon(onPressed: _pick, icon: const Icon(Icons.upload_file, size: 18), label: const Text('Restore from a backup')),
            if (_result != null) ...[
              const SizedBox(height: 10),
              Text(
                'Done. ${_result!.added} added, ${_result!.skipped} already here${_result!.failed > 0 ? ', ${_result!.failed} couldn’t be added' : ''}.',
                style: TextStyle(color: _result!.failed > 0 ? p.warn : p.good, fontWeight: FontWeight.w600),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardTitle('Recently deleted'),
            if (loading)
              const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
            else if (_deleted.isEmpty)
              Text('Nothing deleted in the last 30 days.', style: TextStyle(color: p.muted, fontSize: 13))
            else
              for (final (table, id, label, _) in _deleted)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.text)),
                  trailing: TextButton(onPressed: () => _undelete(table, id), child: const Text('Restore')),
                ),
          ]),
        ),
      ]),
    );
  }
}
