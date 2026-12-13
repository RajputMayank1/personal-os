import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/features/capture/capture_parse.dart';
import 'package:selfstacker/features/voice/voice_inbox.dart';

// 2026-12-04 is a Friday.
const today = '2026-12-04';

VoiceItem item(String kind, String text, {String? title, String? date, String? time}) => VoiceItem(id: '1', kind: kind, text: text, title: title, date: date, time: time);
TaskCapture remind(String text, {String? date, String? time}) => voiceCapture(item('remind', text, date: date, time: time), today)! as TaskCapture;

void main() {
  test('a note keeps what was said', () {
    final n = voiceCapture(item('note', 'gift ideas for riya: a book'), today)! as NoteCapture;
    expect([n.title, n.body], [null, 'Gift ideas for riya: a book']);
    final named = voiceCapture(item('note', 'milk, eggs', title: 'Groceries'), today)! as NoteCapture;
    expect([named.title, named.body], ['Groceries', 'Milk, eggs']);
    expect(voiceCapture(item('note', '   '), today), isNull);
  });

  test('a reminder with a time becomes a task due then', () {
    final t = remind('pay rent tomorrow at 5pm');
    expect([t.title, t.dueDate, t.dueTime], ['Pay rent', '2026-12-05', '17:00']);
    final m = remind('remind me to call mom on monday 9:30am');
    expect([m.title, m.dueDate, m.dueTime], ['Call mom', '2026-12-07', '09:30']);
    // Money words stay a task: it's a reminder, not a spend.
    final r = remind('pay 500 to the plumber at 6pm');
    expect([r.title, r.dueDate, r.dueTime], ['Pay 500 to the plumber', today, '18:00']);
  });

  test('a date and time from the assistant win', () {
    final t = remind('water the plants', date: '2026-12-10', time: '07:15:00');
    expect([t.title, t.dueDate, t.dueTime], ['Water the plants', '2026-12-10', '07:15']);
    final only = remind('stretch', time: '8:00 PM');
    expect([only.dueDate, only.dueTime], [today, '20:00']);
  });

  test('a reminder without a time goes to the inbox', () {
    final t = remind('buy a charger');
    expect([t.title, t.dueDate, t.dueTime], ['Buy a charger', null, null]);
  });

  test('what the toast says', () {
    expect(voiceSavedMessage(remind('pay rent tomorrow at 5pm'), today), 'Reminder set: Pay rent, tomorrow at 5:00 PM');
    expect(voiceSavedMessage(remind('buy a charger'), today), startsWith('Added to your tasks: Buy a charger'));
    expect(voiceTime('12:05 am'), '00:05');
    expect(voiceTime('25:00'), isNull);
  });
}
