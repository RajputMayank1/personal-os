import 'dart:convert';
import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// Hands a file to the phone's share sheet (save to Files, Drive, send…).
/// On the web it downloads instead.
Future<void> shareFile(String name, String mime, {String? text, Uint8List? bytes, String? caption}) async {
  final data = bytes ?? Uint8List.fromList(utf8.encode(text ?? ''));
  await SharePlus.instance.share(ShareParams(files: [XFile.fromData(data, name: name, mimeType: mime)], fileNameOverrides: [name], text: caption));
}

/// Several images at once (Year Wrapped "Share all").
Future<void> shareImages(List<(String name, Uint8List bytes)> files, {String? caption}) async {
  await SharePlus.instance.share(ShareParams(files: [for (final f in files) XFile.fromData(f.$2, name: f.$1, mimeType: 'image/png')], fileNameOverrides: [for (final f in files) f.$1], text: caption));
}
