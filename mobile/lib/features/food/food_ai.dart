import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/glass.dart';
import '../../core/server.dart';
import '../../core/theme.dart';

/// A meal ready for the meal form: from the AI (a photo or a few words) or a
/// scanned packet. [items] is what was on the plate, saved with the meal.
class MealDraft {
  const MealDraft(this.description, this.calories, this.protein, this.carbs, this.fat, this.source, {this.items, this.note});
  final String description, source;
  final num calories, protein, carbs, fat;
  final List<Map<String, dynamic>>? items;
  final String? note;

  Map<String, dynamic> get initial => {'description': description, 'calories': calories, 'protein_g': protein, 'carbs_g': carbs, 'fat_g': fat};
}

num _n(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;

MealDraft? _fromEstimate(Map<String, dynamic> e, String source, String typed) {
  final items = [for (final i in (e['items'] as List? ?? const [])) if (i is Map) Map<String, dynamic>.from(i)];
  final sure = e['confidence'] == 'low' ? " The AI wasn't sure about this one, so check the portions closely." : '';
  return MealDraft(
    typed.isNotEmpty ? typed : '${e['description'] ?? 'Meal'}',
    _n(e['calories']).round(),
    _n(e['protein_g']),
    _n(e['carbs_g']),
    _n(e['fat_g']),
    source,
    items: items.isEmpty ? null : items.take(20).toList(),
    note: 'AI estimate: ${e['note'] ?? ''}$sure Edit any number before you save.',
  );
}

/// Photo of the plate → the AI's estimate. Null when cancelled or it failed (with a toast).
Future<MealDraft?> estimateFromPhoto(BuildContext context, ImageSource from) async {
  final XFile? shot;
  try {
    shot = await ImagePicker().pickImage(source: from, maxWidth: 1280, maxHeight: 1280, imageQuality: 80);
  } on PlatformException {
    if (context.mounted) toast(context, "Couldn't open the camera. Check SelfStacker's camera permission in Settings.");
    return null;
  }
  if (shot == null || !context.mounted) return null;
  final bytes = await shot.readAsBytes();
  if (!context.mounted) return null;
  return _run(context, {'text': '', 'image': base64Encode(bytes), 'mediaType': 'image/jpeg'}, 'ai_photo', '');
}

/// A few words ("2 rotis, dal, a bowl of curd") → the AI's estimate.
Future<MealDraft?> estimateFromText(BuildContext context) async {
  final c = TextEditingController();
  final text = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Describe your meal'),
      content: TextField(
        controller: c,
        autofocus: true,
        minLines: 2,
        maxLines: 4,
        maxLength: 500,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: '2 rotis, dal, sabzi and a bowl of curd'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Estimate')),
      ],
    ),
  );
  c.dispose();
  if (text == null || text.isEmpty || !context.mounted) return null;
  return _run(context, {'text': text}, 'ai_text', text);
}

Future<MealDraft?> _run(BuildContext context, Map<String, dynamic> body, String source, String typed) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [CircularProgressIndicator(), SizedBox(height: 14), Text('Reading your meal…')]),
          ),
        ),
      ),
    ),
  );
  final r = await Server.call('food', body);
  if (!context.mounted) return null;
  Navigator.of(context, rootNavigator: true).pop();
  if (r['ok'] == true && r['estimate'] is Map) return _fromEstimate(Map<String, dynamic>.from(r['estimate'] as Map), source, typed);
  toast(context, '${r['error'] ?? "Couldn't get an estimate. Please try again."}');
  return null;
}

// ---------------------------------------------------------------------------
// Barcodes.

/// Nutrition for an amount in grams (or ml), from the per-100 numbers.
({int calories, double protein, double carbs, double fat}) forAmount(Map<String, dynamic> per100, num grams) {
  final f = (grams < 0 ? 0 : grams) / 100;
  double r1(num v) => (v * f * 10).round() / 10;
  return (calories: (_n(per100['calories']) * f).round(), protein: r1(_n(per100['protein_g'])), carbs: r1(_n(per100['carbs_g'])), fat: r1(_n(per100['fat_g'])));
}

/// Scan a packet (or type its number), pick how much, and get it back as a meal.
Future<MealDraft?> scanBarcode(BuildContext context) => showModalBottomSheet<MealDraft>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => const _BarcodeSheet());

class _BarcodeSheet extends StatefulWidget {
  const _BarcodeSheet();
  @override
  State<_BarcodeSheet> createState() => _BarcodeSheetState();
}

class _BarcodeSheetState extends State<_BarcodeSheet> {
  final _scanner = MobileScannerController(formats: const [BarcodeFormat.ean13, BarcodeFormat.ean8, BarcodeFormat.upcA, BarcodeFormat.upcE], detectionSpeed: DetectionSpeed.noDuplicates);
  final _code = TextEditingController();
  final _amount = TextEditingController();
  bool _busy = false, _cameraOff = false;
  String? _error;
  Map<String, dynamic>? _product;

  @override
  void dispose() {
    _scanner.dispose();
    _code.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _lookup(String raw, [String? format]) async {
    if (_busy || raw.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await Server.call('barcode', {'code': raw.trim(), 'format': ?format});
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (r['ok'] == true && r['product'] is Map) {
        _product = Map<String, dynamic>.from(r['product'] as Map);
        final serving = _product!['serving'];
        _amount.text = '${serving is Map ? _n(serving['grams']) : 100}';
        unawaited(_scanner.stop());
      } else {
        _error = '${r['error'] ?? "Couldn't look that up. Please try again."}';
      }
    });
  }

  String? _format(BarcodeFormat f) => switch (f) {
    BarcodeFormat.ean13 => 'ean_13',
    BarcodeFormat.ean8 => 'ean_8',
    BarcodeFormat.upcA => 'upc_a',
    BarcodeFormat.upcE => 'upc_e',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final product = _product;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text('Scan a barcode', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text('Point the camera at the barcode on the packet.', style: TextStyle(color: p.muted, fontSize: 13)),
          const SizedBox(height: 12),
          if (product == null) ...[
            if (!_cameraOff)
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Stack(fit: StackFit.expand, children: [
                    MobileScanner(
                      controller: _scanner,
                      onDetect: (cap) {
                        final hit = cap.barcodes.where((b) => (b.rawValue ?? '').isNotEmpty).firstOrNull;
                        if (hit == null || _busy) return;
                        HapticFeedback.selectionClick();
                        _code.text = hit.rawValue!;
                        _lookup(hit.rawValue!, _format(hit.format));
                      },
                      errorBuilder: (_, _) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted && !_cameraOff) setState(() => _cameraOff = true);
                        });
                        return const SizedBox.shrink();
                      },
                    ),
                    Center(
                      child: Container(
                        width: 240,
                        height: 120,
                        decoration: BoxDecoration(border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 2), borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    if (_busy) const ColoredBox(color: Color(0x66000000), child: Center(child: CircularProgressIndicator())),
                  ]),
                ),
              )
            else
              Text("The camera isn't available, so type the number under the barcode.", style: TextStyle(color: p.muted, fontSize: 13)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(14)],
                  decoration: const InputDecoration(hintText: 'Or type the barcode number'),
                  onSubmitted: _lookup,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(onPressed: _busy ? null : () => _lookup(_code.text), child: Text(_busy ? 'Looking…' : 'Look up')),
            ]),
          ] else
            _pick(p, product),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: p.bad, fontSize: 13)),
          ],
        ]),
      ),
    );
  }

  Widget _pick(Palette p, Map<String, dynamic> pr) {
    final per100 = Map<String, dynamic>.from(pr['per100'] as Map);
    final unit = '${pr['unit'] ?? 'g'}';
    final serving = pr['serving'] is Map ? Map<String, dynamic>.from(pr['serving'] as Map) : null;
    final grams = (num.tryParse(_amount.text) ?? 0).clamp(0, 2000);
    final n = forAmount(per100, grams);
    final chips = [
      if (serving != null) ('1 serving (${serving['label']})', _n(serving['grams'])),
      if (serving != null) ('2 servings', _n(serving['grams']) * 2),
      ('100 $unit', 100),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text.rich(TextSpan(children: [
        TextSpan(text: '${pr['name']}', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
        if (pr['brand'] != null) TextSpan(text: ' · ${pr['brand']}', style: TextStyle(color: p.muted)),
      ])),
      const SizedBox(height: 2),
      Text('Per 100 $unit: ${per100['calories']} kcal · ${per100['protein_g']}g protein · ${per100['carbs_g']}g carbs · ${per100['fat_g']}g fat', style: TextStyle(color: p.muted, fontSize: 12)),
      const SizedBox(height: 10),
      Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final c in chips) ChoiceChip(label: Text(c.$1), selected: grams == c.$2, onSelected: (_) => setState(() => _amount.text = '${c.$2}')),
        SizedBox(
          width: 90,
          child: TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(isDense: true, suffixText: unit),
            onChanged: (_) => setState(() {}),
          ),
        ),
      ]),
      const SizedBox(height: 10),
      Text.rich(TextSpan(children: [
        TextSpan(text: '${n.calories} kcal', style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
        TextSpan(text: ' · ${n.protein}g protein · ${n.carbs}g carbs · ${n.fat}g fat', style: TextStyle(color: p.muted)),
      ])),
      const SizedBox(height: 12),
      Row(children: [
        FilledButton(
          onPressed: grams <= 0 || n.calories > 5000
              ? null
              : () => Navigator.pop(
                  context,
                  MealDraft(
                    '${pr['name']}',
                    n.calories,
                    n.protein,
                    n.carbs,
                    n.fat,
                    'barcode',
                    items: [
                      {'name': '${pr['name']}', 'portion': '$grams $unit', 'grams': grams.round(), 'calories': n.calories, 'protein_g': n.protein, 'carbs_g': n.carbs, 'fat_g': n.fat, 'qty': 1},
                    ],
                  ),
                ),
          child: const Text('Add to meal'),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: () {
            setState(() {
              _product = null;
              _code.clear();
            });
            _scanner.start();
          },
          child: const Text('Scan another'),
        ),
      ]),
    ]);
  }
}
