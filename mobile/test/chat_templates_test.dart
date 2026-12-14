import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/features/coach/coach_chat_screen.dart';
import 'package:selfstacker/features/templates/templates.dart';

void main() {
  test('chat lines survive a save round trip', () {
    const l = ChatLine('coach', 'Sleep first.', ['Why?', 'How?']);
    final back = ChatLine.fromJson(l.toJson());
    expect(back.role, 'coach');
    expect(back.text, 'Sleep first.');
    expect(back.suggestions, ['Why?', 'How?']);
    expect(ChatLine.fromJson(const ChatLine('user', 'hi').toJson()).suggestions, isEmpty);
  });

  test('every template has a known group, unique id and something to add', () {
    final ids = <String>{};
    for (final t in starterTemplates) {
      expect(ids.add(t.id), isTrue, reason: t.id);
      expect(templateGroups, contains(t.group));
      expect(t.habits.isNotEmpty || t.project != null, isTrue, reason: t.id);
      expect(t.contents, isNotEmpty);
    }
  });
}
