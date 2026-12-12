import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

/// Things that never leave the phone: the motivation vault, selfies, letters
/// to future you and the gratitude jar. Each list is a small JSON file and
/// each photo, voice note or video is a file next to it, inside the app's own
/// documents folder (not the gallery, not Supabase). Paths are stored relative
/// to that folder, because iOS can move it between launches.
class PrivateStore {
  PrivateStore._();

  /// Tests point this at a temporary folder.
  static Directory? rootOverride;
  static Directory? _root;

  static Future<Directory> root() async {
    final r = rootOverride ?? (_root ??= Directory('${(await getApplicationDocumentsDirectory()).path}/private'));
    if (!await r.exists()) await r.create(recursive: true);
    return r;
  }

  static Future<File> _json(String name) async => File('${(await root()).path}/$name.json');

  static Future<List<Map<String, dynamic>>> read(String name) async {
    try {
      final f = await _json(name);
      if (!await f.exists()) return [];
      final v = jsonDecode(await f.readAsString());
      return v is List ? [for (final e in v) if (e is Map) Map<String, dynamic>.from(e)] : [];
    } catch (_) {
      return [];
    }
  }

  /// Writes through a temporary file, so a crash mid-write can't leave half a list.
  static Future<void> write(String name, List<Map<String, dynamic>> rows) async {
    final f = await _json(name);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(rows), flush: true);
    await tmp.rename(f.path);
  }

  static Future<Map<String, dynamic>> readMap(String name) async {
    final r = await read(name);
    return r.isEmpty ? {} : r.first;
  }

  static Future<void> writeMap(String name, Map<String, dynamic> v) => write(name, [v]);

  /// Copies a picked or recorded file into [folder] and returns its relative path.
  static Future<String> keep(String sourcePath, String folder) async {
    final dir = Directory('${(await root()).path}/$folder');
    if (!await dir.exists()) await dir.create(recursive: true);
    final dot = sourcePath.lastIndexOf('.');
    final ext = dot > sourcePath.lastIndexOf('/') ? sourcePath.substring(dot).toLowerCase() : '';
    final rel = '$folder/${newId()}$ext';
    await File(sourcePath).copy('${(await root()).path}/$rel');
    return rel;
  }

  /// A fresh path inside [folder] for something about to be recorded.
  static Future<(String rel, String abs)> fresh(String folder, String ext) async {
    final dir = Directory('${(await root()).path}/$folder');
    if (!await dir.exists()) await dir.create(recursive: true);
    final rel = '$folder/${newId()}$ext';
    return (rel, '${(await root()).path}/$rel');
  }

  static Future<File> file(String rel) async => File('${(await root()).path}/$rel');

  /// The root's path, once known, so widgets can build file paths without waiting.
  static String? get rootPath => (rootOverride ?? _root)?.path;

  static Future<void> remove(String? rel) async {
    if (rel == null || rel.isEmpty) return;
    try {
      final f = await file(rel);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  static final _rand = Random();
  static String newId() => '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_rand.nextInt(1 << 20).toRadixString(36)}';
}
