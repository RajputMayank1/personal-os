import 'dart:convert';
import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// Hands a file to the phone's share sheet (save to Files, Drive, send…).
/// On the web it downloads instead.
Future<void> shareFile(String name, String mime, {String? text, Uint8List? bytes, String? caption}) async {
  final data = bytes ?? Uint8List.fromList(utf8.encode(text ?? ''));
  await SharePlus.instance.share(ShareParams(files: [XFile.fromData(data, name: name, mimeType: mime)], fileNameOverrides: [name], text: caption));
}
