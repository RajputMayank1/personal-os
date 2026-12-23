import 'package:flutter/material.dart';

import '../data/supabase_api.dart';
import 'glass.dart';
import 'theme.dart';

/// A pushed page with the app's background and a transparent bar.
class AreaPage extends StatelessWidget {
  const AreaPage({super.key, required this.title, required this.body, this.actions, this.fab, this.bottom});
  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? fab;
  final PreferredSizeWidget? bottom;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        extendBodyBehindAppBar: true,
        appBar: AppBar(title: Text(title), actions: actions, bottom: bottom),
        floatingActionButton: fab,
        body: Aurora(child: body),
      );
}

class AddFab extends StatelessWidget {
  const AddFab({super.key, required this.onPressed, this.label});
  final VoidCallback onPressed;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return label == null
        ? FloatingActionButton(backgroundColor: p.accent, foregroundColor: p.onAccent, onPressed: onPressed, child: const Icon(Icons.add))
        : FloatingActionButton.extended(backgroundColor: p.accent, foregroundColor: p.onAccent, onPressed: onPressed, icon: const Icon(Icons.add), label: Text(label!));
  }
}

/// A friendly empty state: emoji, a line and a hint.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.emoji, required this.title, this.hint, this.action});
  final String emoji;
  final String title;
  final String? hint;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(children: [
        Text(emoji, style: const TextStyle(fontSize: 40)),
        const SizedBox(height: 10),
        Text(title, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w600, color: p.text, fontSize: 16)),
        if (hint != null) ...[const SizedBox(height: 4), Text(hint!, textAlign: TextAlign.center, style: TextStyle(color: p.muted))],
        if (action != null) ...[const SizedBox(height: 12), action!],
      ]),
    );
  }
}

/// Shown in place of a page that couldn't load, so an empty list never looks
/// like lost data and nobody is left watching a spinner.
class LoadError extends StatelessWidget {
  const LoadError({super.key, this.error, required this.onRetry});
  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => EmptyState(
        emoji: '📡',
        title: "Couldn't load this",
        hint: error is ApiError ? friendlyError(error!) : 'Check your connection and try again. Everything you saved is safe.',
        action: FilledButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh, size: 18), label: const Text('Try again')),
      );
}

/// A thin rounded progress bar.
class Bar extends StatelessWidget {
  const Bar(this.value, {super.key, this.color, this.height = 8});
  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final v = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(value: v, minHeight: height, backgroundColor: p.surface2, color: color ?? (v >= 1 ? p.good : p.accent)),
    );
  }
}

/// A square icon tile with the accent gradient, used for areas and headers.
class GradientIcon extends StatelessWidget {
  const GradientIcon(this.emoji, {super.key, this.colors, this.size = 44});
  final String emoji;
  final List<Color>? colors;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = colors ?? [p.accent2, p.accent2];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.32),
        gradient: LinearGradient(colors: [c.first.withValues(alpha: 0.22), c.last.withValues(alpha: 0.14)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        border: Border.all(color: c.first.withValues(alpha: 0.25)),
      ),
      child: Text(emoji, style: TextStyle(fontSize: size * 0.48)),
    );
  }
}

/// Small rounded label.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = color ?? p.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}

/// Runs a save and shows a friendly message on failure. Returns true on success.
Future<bool> attempt(BuildContext context, Future<void> Function() f, {String? done}) async {
  try {
    await f();
    if (done != null && context.mounted) toast(context, done);
    return true;
  } catch (e) {
    if (context.mounted) toast(context, friendlyError(e));
    return false;
  }
}

/// Loads rows and rebuilds; a tiny stateful helper for list pages.
mixin Loader<T extends StatefulWidget> on State<T> {
  bool loading = true;

  /// Why the first load failed. [loading] stays true, so pages keep showing [waiting].
  Object? loadError;
  bool _loadedOnce = false;
  Future<void> fetch();

  /// What a page shows until its first load is in: a spinner, or what went wrong with a way to retry.
  Widget get waiting => loadError == null
      ? const Center(child: CircularProgressIndicator())
      : Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: LoadError(
              error: loadError,
              onRetry: () {
                setState(() => loadError = null);
                reload();
              },
            ),
          ),
        );

  Future<void> reload() async {
    try {
      await fetch();
      _loadedOnce = true;
      loadError = null;
    } catch (e) {
      if (!mounted) return;
      if (!_loadedOnce) return setState(() => loadError = e);
      toast(context, "Couldn't refresh. Pull down to try again.");
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  void initState() {
    super.initState();
    reload();
  }
}

num asNum(dynamic v) => v is num ? v : num.tryParse('$v') ?? 0;
num? asNumOrNull(dynamic v) => v == null ? null : asNum(v);
