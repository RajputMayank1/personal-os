import '../../core/dates.dart';
import '../../data/models.dart';

/// The Tasks page's groups, in the web app's order.
class TaskSections {
  TaskSections(List<Task> tasks, String today) {
    final week = addDays(today, 7);
    for (final t in tasks) {
      final d = t.dueDate;
      if (d == null) {
        (t.focusDate == today ? this.today : inbox).add(t);
      } else if (d.compareTo(today) < 0) {
        overdue.add(t);
      } else if (d == today) {
        this.today.add(t);
      } else if (d.compareTo(week) <= 0) {
        next7.add(t);
      } else {
        later.add(t);
      }
    }
    int byTime(Task a, Task b) {
      final c = (a.dueDate ?? '').compareTo(b.dueDate ?? '');
      if (c != 0) return c;
      final t = (a.dueTime ?? '99').compareTo(b.dueTime ?? '99');
      return t != 0 ? t : a.priority.compareTo(b.priority);
    }

    for (final l in [overdue, this.today, next7, later]) {
      l.sort(byTime);
    }
    inbox.sort((a, b) => a.priority.compareTo(b.priority));
  }

  final overdue = <Task>[];
  final today = <Task>[];
  final next7 = <Task>[];
  final later = <Task>[];
  final inbox = <Task>[];
}

String dueLabel(Task t, String today) {
  final d = t.dueDate;
  if (d == null) return '';
  final diff = parseIso(d).difference(parseIso(today)).inDays;
  final day = switch (diff) {
    0 => 'Today',
    1 => 'Tomorrow',
    -1 => 'Yesterday',
    < -1 => '${-diff} days ago',
    < 7 => weekdayShort[weekdayBit(d)],
    _ => '${parseIso(d).day} ${monthNames[parseIso(d).month - 1].substring(0, 3)}',
  };
  return t.dueTime == null ? day : '$day ${t.dueTime}';
}

const repeatLabels = {'daily': 'Every day', 'weekdays': 'Weekdays', 'weekly': 'Every week', 'monthly': 'Every month'};
