import 'package:flutter/material.dart';

import 'dates.dart';
import 'glass.dart';
import 'theme.dart';

enum FieldKind { text, longText, number, date, choice, toggle, time, secret }

/// One input in a [showFormSheet].
class FormFieldSpec {
  const FormFieldSpec(this.key, this.label, {this.kind = FieldKind.text, this.options, this.required = false, this.hint, this.suffix, this.max, this.min, this.decimals = true});
  final String key;
  final String label;
  final FieldKind kind;
  final Map<String, String>? options; // value → label, for choice
  final bool required;
  final String? hint;
  final String? suffix;
  final num? max;
  final num? min;
  final bool decimals;
}

/// A bottom sheet form built from [fields]. Returns the values (empty text as
/// null, numbers parsed), or null when dismissed. [onDelete] adds a Delete button.
Future<Map<String, dynamic>?> showFormSheet(
  BuildContext context, {
  required String title,
  required List<FormFieldSpec> fields,
  Map<String, dynamic> initial = const {},
  String saveLabel = 'Save',
  Future<void> Function()? onDelete,
}) =>
    showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FormSheet(title: title, fields: fields, initial: initial, saveLabel: saveLabel, onDelete: onDelete),
    );

class _FormSheet extends StatefulWidget {
  const _FormSheet({required this.title, required this.fields, required this.initial, required this.saveLabel, this.onDelete});
  final String title;
  final List<FormFieldSpec> fields;
  final Map<String, dynamic> initial;
  final String saveLabel;
  final Future<void> Function()? onDelete;

  @override
  State<_FormSheet> createState() => _FormSheetState();
}

class _FormSheetState extends State<_FormSheet> {
  late final Map<String, dynamic> _values = {...widget.initial};
  final _controllers = <String, TextEditingController>{};

  TextEditingController _c(FormFieldSpec f) => _controllers[f.key] ??= TextEditingController(text: widget.initial[f.key] == null ? '' : _fmt(widget.initial[f.key]));

  static String _fmt(dynamic v) => v is num && v == v.roundToDouble() ? v.toInt().toString() : '$v';

  void _save() {
    final out = <String, dynamic>{};
    for (final f in widget.fields) {
      dynamic v;
      switch (f.kind) {
        case FieldKind.text || FieldKind.longText || FieldKind.secret:
          final s = _c(f).text.trim();
          v = s.isEmpty ? null : s;
        case FieldKind.number:
          final s = _c(f).text.trim().replaceAll(',', '');
          if (s.isNotEmpty) {
            v = num.tryParse(s);
            if (v == null) return toast(context, '${f.label}: enter a number');
            if (!f.decimals) v = (v as num).round();
            if (f.min != null && v < f.min!) return toast(context, '${f.label}: at least ${f.min}');
            if (f.max != null && v > f.max!) return toast(context, '${f.label}: at most ${f.max}');
          }
        default:
          v = _values[f.key];
      }
      if (f.required && (v == null || (v is String && v.isEmpty))) return toast(context, 'Fill in ${f.label.toLowerCase()}');
      out[f.key] = v;
    }
    Navigator.pop(context, out);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: p.text)),
          const SizedBox(height: 14),
          for (final f in widget.fields) Padding(padding: const EdgeInsets.only(bottom: 12), child: _field(f, p)),
          const SizedBox(height: 4),
          FilledButton(onPressed: _save, child: Text(widget.saveLabel)),
          if (widget.onDelete != null)
            TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Delete this?'),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete'))],
                  ),
                );
                if (ok != true) return;
                await widget.onDelete!();
                if (context.mounted) Navigator.pop(context);
              },
              child: Text('Delete', style: TextStyle(color: p.bad)),
            ),
        ]),
      ),
    );
  }

  /// Secret fields the person has chosen to see while typing.
  final _revealed = <String>{};

  Widget _field(FormFieldSpec f, Palette p) {
    switch (f.kind) {
      case FieldKind.text || FieldKind.longText || FieldKind.number || FieldKind.secret:
        return TextField(
          controller: _c(f),
          obscureText: f.kind == FieldKind.secret && !_revealed.contains(f.key),
          autocorrect: f.kind != FieldKind.secret,
          enableSuggestions: f.kind != FieldKind.secret,
          autofocus: f == widget.fields.first && widget.initial.isEmpty,
          minLines: f.kind == FieldKind.longText ? 3 : 1,
          maxLines: f.kind == FieldKind.longText ? 8 : 1,
          textCapitalization: f.kind == FieldKind.number || f.kind == FieldKind.secret ? TextCapitalization.none : TextCapitalization.sentences,
          keyboardType: f.kind == FieldKind.number ? TextInputType.numberWithOptions(decimal: f.decimals) : null,
          decoration: InputDecoration(
            labelText: f.label,
            hintText: f.hint,
            suffixText: f.suffix,
            alignLabelWithHint: true,
            suffixIcon: f.kind == FieldKind.secret ? PasswordEye(shown: _revealed.contains(f.key), onTap: () => setState(() => _revealed.contains(f.key) ? _revealed.remove(f.key) : _revealed.add(f.key))) : null,
          ),
        );
      case FieldKind.choice:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(f.label, style: TextStyle(color: p.muted, fontSize: 12)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final o in f.options!.entries)
              ChoiceChip(label: Text(o.value), selected: _values[f.key] == o.key, onSelected: (on) => setState(() => _values[f.key] = on ? o.key : (f.required ? o.key : null))),
          ]),
        ]);
      case FieldKind.toggle:
        return SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(f.label), subtitle: f.hint == null ? null : Text(f.hint!), value: _values[f.key] == true, onChanged: (v) => setState(() => _values[f.key] = v));
      case FieldKind.date:
        final v = _values[f.key] as String?;
        return InkWell(
          onTap: () async {
            final d = await showDatePicker(context: context, initialDate: v == null ? DateTime.now() : parseIso(v).toLocal(), firstDate: DateTime(1900), lastDate: DateTime(2200));
            if (d != null) setState(() => _values[f.key] = isoDate(d));
          },
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: f.label,
              suffixIcon: v != null && !f.required ? IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => _values[f.key] = null)) : const Icon(Icons.event, size: 18),
            ),
            child: Text(v == null ? '—' : longDate(v)),
          ),
        );
      case FieldKind.time:
        final v = _values[f.key] as String?;
        return InkWell(
          onTap: () async {
            final t = await showTimePicker(context: context, initialTime: v == null ? TimeOfDay.now() : TimeOfDay(hour: int.parse(v.substring(0, 2)), minute: int.parse(v.substring(3, 5))));
            if (t != null) setState(() => _values[f.key] = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
          },
          child: InputDecorator(decoration: InputDecoration(labelText: f.label, suffixIcon: const Icon(Icons.schedule, size: 18)), child: Text(v ?? '—')),
        );
    }
  }
}

/// The eye button on a password field: shows what you've typed, or hides it again.
class PasswordEye extends StatelessWidget {
  const PasswordEye({super.key, required this.shown, required this.onTap});
  final bool shown;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: shown ? 'Hide password' : 'Show password',
        onPressed: onTap,
        icon: Icon(shown ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
      );
}
