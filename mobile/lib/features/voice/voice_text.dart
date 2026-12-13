import '../quicklog/parse.dart';

/// Joins what the speech recognizer heard into one note. Android's
/// recognizer stops after a pause, so a long recap arrives as several
/// pieces; each becomes its own sentence so the reader can split them.
String joinSpoken(Iterable<String> pieces) {
  final out = <String>[];
  for (final raw in pieces) {
    var p = raw.trim();
    if (p.isEmpty) continue;
    p = p[0].toUpperCase() + p.substring(1);
    if (!RegExp(r'[.!?]$').hasMatch(p)) p = '$p.';
    out.add(p);
  }
  return out.join(' ');
}

final _tomorrow = RegExp(r'\b(tomorrow|tmrw|kal)\b', caseSensitive: false);

/// A spoken recap is usually said in the evening, so a task that mentions
/// tomorrow ("tomorrow I need to call the bank") goes to tomorrow, not today.
/// The AI marks these itself; this does it for the app's own reader.
Parsed markTomorrow(Parsed p) {
  for (final (n, i) in p.items.indexed) {
    if (i.kind != 'task' || !(_tomorrow.hasMatch(i.source) || _tomorrow.hasMatch(i.text ?? ''))) continue;
    final title = (i.text ?? '').replaceAll(_tomorrow, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    p.items[n] = LogItem('task', text: title.isEmpty ? i.text : title, source: i.source)..tomorrow = true;
  }
  return p;
}

/// Spoken notes run long; the AI reads up to this many characters.
const maxSpoken = 4000;

final _laterTask = RegExp(r"\b(?:tomorrow|tmrw),?\s+(?:i\s+)?(?:need to|have to|must|got to|gotta|should|want to)\s+([^.,;!?\n]+)", caseSensitive: false);
final _iNeed = RegExp(r"\b(?:i|we)\s+(?:still\s+)?(?:need to|have to|must|got to|gotta|should)\s+", caseSensitive: false);

/// Reshapes how people talk ("tomorrow I need to call the bank", "I have to
/// pay rent") into the short forms the app's own reader knows ("need to call
/// the bank tomorrow"). Only used for the reader; the AI gets the words as said.
String spokenForReader(String text) => text
    .replaceAllMapped(_laterTask, (m) => 'need to ${m[1]!.trim()} tomorrow')
    .replaceAll(_iNeed, 'need to ');
