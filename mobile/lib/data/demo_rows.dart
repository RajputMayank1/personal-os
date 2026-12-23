import '../core/dates.dart';
import 'api.dart';

/// In-memory tables for demo mode, seeded with believable sample data.
class DemoRows implements Rows {
  DemoRows() {
    _seed();
  }

  @override
  String get uid => 'me';

  final _tables = <String, List<Map<String, dynamic>>>{};
  var _id = 0;
  String _next() => 'row${_id++}';

  List<Map<String, dynamic>> _t(String name) => _tables[name] ??= [];

  bool _matches(Map<String, dynamic> r, Map<String, Object?> m) => m.entries.every((e) => r[e.key] == e.value);

  @override
  Future<List<Map<String, dynamic>>> list(String table, {Map<String, Object?> eq = const {}, String? order, bool ascending = true, int? limit, int offset = 0, String? gteColumn, String? gteValue}) async {
    var rows = _t(table).where((r) => _matches(r, eq)).where((r) => gteColumn == null || '${r[gteColumn]}'.compareTo(gteValue!) >= 0).map((r) => {...r}).toList();
    if (order != null) {
      rows.sort((a, b) {
        final x = a[order], y = b[order];
        if (x == null && y == null) return 0;
        if (x == null) return 1;
        if (y == null) return -1;
        final c = x is num && y is num ? x.compareTo(y) : '$x'.compareTo('$y');
        return ascending ? c : -c;
      });
    }
    if (offset > 0) rows = rows.skip(offset).toList();
    if (limit != null && rows.length > limit) rows = rows.sublist(0, limit);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    return rows;
  }

  @override
  Future<Map<String, dynamic>> insert(String table, Map<String, dynamic> row) async {
    final r = {'id': _next(), 'created_at': DateTime.now().toUtc().toIso8601String(), ...row};
    _t(table).add(r);
    return {...r};
  }

  @override
  Future<void> update(String table, Map<String, Object?> match, Map<String, dynamic> values) async {
    for (final r in _t(table).where((r) => _matches(r, match))) {
      r.addAll(values);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> search(String table, List<String> columns, String q, {int limit = 6, String? order, bool ascending = false, Map<String, Object?> eq = const {}}) async {
    final rows = await list(table, eq: eq, order: order, ascending: ascending);
    final needle = q.toLowerCase();
    return rows.where((r) => columns.any((c) => '${r[c] ?? ''}'.toLowerCase().contains(needle))).take(limit).toList();
  }

  @override
  Future<int> addMissing(String table, List<Map<String, dynamic>> rows, {String onConflict = 'id'}) async {
    final keys = onConflict.split(',').where((k) => k != 'user_id').toList();
    var added = 0;
    for (final r in rows) {
      if (_t(table).any((x) => keys.every((k) => x[k] == r[k]))) continue;
      _t(table).add({...r});
      added++;
    }
    return added;
  }

  @override
  Future<void> delete(String table, Map<String, Object?> match) async => _t(table).removeWhere((r) => _matches(r, match));

  @override
  Future<dynamic> rpc(String fn, [Map<String, dynamic>? params]) async {
    if (fn.contains('privacy_')) return _pinRpc(fn, params ?? const {});
    if (fn == 'create_household' || fn == 'join_household') {
      final hid = _next();
      _t('households').add({'id': hid, 'name': fn == 'create_household' ? params!['p_name'] : 'Home', 'invite_code': 'K7Q2M9XR4D'});
      _t('household_members').add({'household_id': hid, 'user_id': 'me', 'display_name': params!['p_display_name'], 'role': 'owner', 'joined_at': DateTime.now().toUtc().toIso8601String()});
      return hid;
    }
    if (fn == 'leave_household') {
      _t('household_members').removeWhere((m) => m['user_id'] == 'me');
      return null;
    }
    if (fn == 'reset_household_code') {
      final code = 'N${DateTime.now().millisecondsSinceEpoch % 100000000}X';
      for (final h in _t('households')) {
        h['invite_code'] = code;
      }
      return code;
    }
    if (fn == 'create_exam') return _createExam(params!['p_name'] as String, params['p_date'] as String?, (params['p_subjects'] as List).cast<Map<String, dynamic>>());
    if (fn == 'confirm_recurring' || fn == 'skip_recurring') {
      final r = _t('recurring_rules').firstWhere((r) => r['id'] == params!['p_rule']);
      if (fn == 'confirm_recurring') {
        await Api.instance.addTransaction(type: r['type'], amount: r['amount'], date: r['next_due'], accountId: r['account_id'], category: r['category'], description: r['name']);
      }
      final d = parseIso(r['next_due'] as String);
      r['next_due'] = isoDate(switch (r['frequency']) { 'weekly' => d.add(const Duration(days: 7)), 'yearly' => DateTime.utc(d.year + 1, d.month, d.day), _ => DateTime.utc(d.year, d.month + 1, d.day) });
    }
    return null;
  }

  String? _pin;
  int _pinMinutes = 1;

  dynamic _pinRpc(String fn, Map<String, dynamic> p) {
    switch (fn) {
      case 'privacy_pin_status':
        return _pin == null ? {'enabled': false} : {'enabled': true, 'length': _pin!.length, 'lock_minutes': _pinMinutes};
      case 'set_privacy_pin':
        if (_pin != null && p['p_current'] != _pin) return false;
        _pin = p['p_new'] as String;
        _pinMinutes = (p['p_lock_minutes'] as int?) ?? _pinMinutes;
        return true;
      case 'set_privacy_lock_minutes':
        _pinMinutes = p['p_lock_minutes'] as int;
        return null;
      case 'verify_privacy_pin':
        return p['p_pin'] == _pin ? {'ok': true} : {'ok': false, 'left': 4, 'wait': 0};
      case 'remove_privacy_pin':
        if (p['p_pin'] != _pin) return false;
        _pin = null;
        return true;
      case 'reset_privacy_pin_after_sign_in':
        _pin = null;
        return true;
    }
    return null;
  }

  String _createExam(String name, String? date, List<Map<String, dynamic>> subjects) {
    final ex = _next();
    _t('exams').add({'id': ex, 'name': name, 'exam_date': date, 'archived': false, 'created_at': DateTime.now().toUtc().toIso8601String()});
    for (var si = 0; si < subjects.length; si++) {
      final sub = _next();
      _t('exam_subjects').add({'id': sub, 'exam_id': ex, 'name': subjects[si]['name'], 'sort_order': si});
      final ch = (subjects[si]['chapters'] as List).cast<String>();
      for (var ci = 0; ci < ch.length; ci++) {
        _t('exam_chapters').add({'id': _next(), 'exam_id': ex, 'subject_id': sub, 'name': ch[ci], 'sort_order': ci, 'stage': 0, 'revisions': 0, 'weak': false});
      }
    }
    return ex;
  }

  void _seed() {
    final t = todayIso();
    void add(String table, List<Map<String, dynamic>> rows) {
      for (final r in rows) {
        _t(table).add({'id': _next(), 'created_at': '2026-11-01T10:00:00Z', ...r});
      }
    }

    add('profiles', [{'display_name': 'Mayank', 'currency': 'INR', 'timezone': 'Asia/Kolkata', 'week_start': 1, 'monthly_savings_target': 20000}]);
    add('user_settings', [{'hidden_modules': <String>[], 'theme': 'system', 'calorie_goal': 2200, 'protein_goal_g': 110, 'caffeine_limit_mg': 400, 'water_goal_ml': 2500, 'steps_goal': 8000, 'sleep_goal_min': 450, 'deep_work_goal_min': 120, 'weight_goal_kg': 72}]);
    final exam = _createExam('Semester finals', addDays(t, 26), [
      {'name': 'Data structures', 'chapters': ['Arrays', 'Linked lists', 'Trees', 'Graphs', 'Heaps', 'Hashing']},
      {'name': 'Operating systems', 'chapters': ['Processes', 'Scheduling', 'Memory', 'File systems', 'Deadlocks']},
      {'name': 'Maths', 'chapters': ['Probability', 'Linear algebra', 'Calculus']},
    ]);
    var k = 0;
    for (final c in _t('exam_chapters').where((c) => c['exam_id'] == exam)) {
      c['stage'] = const [3, 3, 2, 1, 0, 1, 3, 2, 1, 0, 0, 2, 3, 1][k++ % 14];
      if (k == 5 || k == 10) c['weak'] = true;
      if (k == 1) c['revisions'] = 1;
    }
    add('study_sessions', [
      for (var i = 1; i <= 5; i++)
        {
          'started_at': DateTime.now().toUtc().subtract(Duration(days: i, hours: 3)).toIso8601String(),
          // Finished, so the demo doesn't open on the study lock.
          'ended_at': DateTime.now().toUtc().subtract(Duration(days: i, hours: 2, minutes: 10)).toIso8601String(),
          'planned_min': 50,
          'status': 'done',
          'focus_min': 40 + i * 7,
          'intent': 'Revision',
        },
    ]);
    add('households', [{'id': 'h1', 'name': 'Sharma home', 'invite_code': 'K7Q2M9XR4D'}]);
    _t('household_members').addAll([
      {'household_id': 'h1', 'user_id': 'me', 'display_name': 'Mayank', 'role': 'owner', 'joined_at': '2026-11-01T10:00:00Z'},
      {'household_id': 'h1', 'user_id': 'u2', 'display_name': 'Priya', 'role': 'member', 'joined_at': '2026-11-02T10:00:00Z'},
      {'household_id': 'h1', 'user_id': 'u3', 'display_name': 'Mom', 'role': 'member', 'joined_at': '2026-11-03T10:00:00Z'},
    ]);
    add('household_items', [
      {'household_id': 'h1', 'kind': 'grocery', 'title': 'Milk', 'quantity': '2 L', 'created_by': 'u3'},
      {'household_id': 'h1', 'kind': 'grocery', 'title': 'Atta', 'quantity': '5 kg', 'created_by': 'me'},
      {'household_id': 'h1', 'kind': 'grocery', 'title': 'Bananas', 'quantity': '1 dozen', 'created_by': 'u2'},
      {'household_id': 'h1', 'kind': 'grocery', 'title': 'Dish soap', 'created_by': 'u2', 'done_at': '2026-12-08T10:00:00Z', 'done_by': 'me'},
      {'household_id': 'h1', 'kind': 'todo', 'title': 'Pay the electricity bill', 'due_on': addDays(t, 2), 'assigned_to': 'me', 'created_by': 'u3'},
      {'household_id': 'h1', 'kind': 'todo', 'title': 'Book the AC service', 'assigned_to': 'u2', 'created_by': 'me'},
      {'household_id': 'h1', 'kind': 'todo', 'title': 'Water the plants', 'due_on': t, 'created_by': 'u3'},
    ]);
    add('projects', [
      {'id': 'pj1', 'name': 'Ship SelfStacker 2.0', 'emoji': '🚀', 'color': 'purple', 'status': 'active', 'description': 'The native app on the Play Store, replacing the web wrapper.', 'due_date': addDays(t, 24)},
      {'id': 'pj2', 'name': 'Move to the new flat', 'emoji': '🏠', 'color': 'teal', 'status': 'planning', 'due_date': addDays(t, 52)},
      {'id': 'pj3', 'name': 'Tax filing', 'emoji': '🧾', 'color': 'orange', 'status': 'done'},
    ]);
    var so = 0;
    add('tasks', [
      for (final (pj, title, done) in [
        ('pj1', 'Port the core screens to Flutter', true),
        ('pj1', 'Every area on the phone', true),
        ('pj1', 'Screenshots for the store listing', false),
        ('pj1', 'Roll out to 20% of users', false),
        ('pj2', 'Book the movers', false),
        ('pj2', 'Change address at the bank', false),
        ('pj2', 'Pack the books', false),
        ('pj3', 'Collect Form 16', true),
        ('pj3', 'File ITR', true),
      ])
        {'project_id': pj, 'title': title, 'status': done ? 'completed' : 'not_started', 'priority': 2, 'sort_order': so++},
    ]);
    add('accounts', [
      {'id': 'a1', 'name': 'HDFC Savings', 'type': 'bank', 'opening_balance': 42000, 'archived': false},
      {'id': 'a2', 'name': 'Cash', 'type': 'cash', 'opening_balance': 3000, 'archived': false},
    ]);
    add('recurring_rules', [
      {'name': 'Rent', 'type': 'expense', 'amount': 18000, 'category': 'Rent', 'account_id': 'a1', 'frequency': 'monthly', 'anchor_day': 1, 'next_due': monthStart(nextMonthStart(t)), 'auto_add': true, 'paused': false, 'is_subscription': false},
      {'name': 'Netflix', 'type': 'expense', 'amount': 649, 'category': 'Bills', 'account_id': 'a1', 'frequency': 'monthly', 'anchor_day': 12, 'next_due': addDays(t, 3), 'auto_add': false, 'paused': false, 'is_subscription': true},
      {'name': 'Spotify', 'type': 'expense', 'amount': 119, 'category': 'Bills', 'account_id': 'a1', 'frequency': 'monthly', 'anchor_day': 20, 'next_due': addDays(t, 11), 'auto_add': true, 'paused': false, 'is_subscription': true},
      {'name': 'Amazon Prime', 'type': 'expense', 'amount': 1499, 'category': 'Bills', 'account_id': 'a1', 'frequency': 'yearly', 'anchor_day': 5, 'next_due': addDays(t, 140), 'auto_add': true, 'paused': false, 'is_subscription': true},
      {'name': 'Salary', 'type': 'income', 'amount': 85000, 'category': 'Salary', 'account_id': 'a1', 'frequency': 'monthly', 'anchor_day': 1, 'next_due': nextMonthStart(t), 'auto_add': true, 'paused': false, 'is_subscription': false},
    ]);
    add('savings_goals', [
      {'name': 'Emergency fund', 'emoji': '🛟', 'target_amount': 300000, 'saved_amount': 185000, 'target_date': '2027-06-30'},
      {'name': 'Goa trip', 'emoji': '🏖️', 'target_amount': 40000, 'saved_amount': 26500, 'target_date': addDays(t, 60)},
      {'name': 'New laptop', 'emoji': '💻', 'target_amount': 120000, 'saved_amount': 30000},
    ]);
    add('debts', [
      {'name': 'Car loan', 'kind': 'car_loan', 'balance': 310000, 'interest_rate': 9.5, 'min_payment': 11200},
      {'name': 'Credit card', 'kind': 'credit_card', 'balance': 14500, 'interest_rate': 36, 'min_payment': 1500},
    ]);
    add('assets', [
      {'name': 'Mutual funds', 'kind': 'investment', 'value': 420000, 'updated_on': t},
      {'name': 'PF', 'kind': 'retirement', 'value': 265000, 'updated_on': t},
      {'name': 'Gold', 'kind': 'gold', 'value': 90000, 'updated_on': t},
      {'name': 'Car', 'kind': 'vehicle', 'value': 480000, 'updated_on': t},
    ]);
    add('goals', [
      {'id': 'g1', 'title': 'Run a half marathon', 'why': 'Prove to myself I can', 'area': 'health', 'target_date': '2027-03-15', 'status': 'active'},
      {'id': 'g2', 'title': 'Save ₹3 lakh emergency fund', 'area': 'money', 'target_date': '2027-06-30', 'status': 'active'},
      {'id': 'g3', 'title': 'Read 24 books this year', 'area': 'learning', 'target_date': '2026-12-31', 'status': 'active'},
    ]);
    add('key_results', [
      {'goal_id': 'g1', 'title': 'Longest run', 'start_value': 5, 'target_value': 21, 'current_value': 14, 'unit': 'km'},
      {'goal_id': 'g1', 'title': 'Weight', 'start_value': 78, 'target_value': 72, 'current_value': 73.1, 'unit': 'kg'},
      {'goal_id': 'g2', 'title': 'Saved', 'start_value': 0, 'target_value': 300000, 'current_value': 185000, 'unit': '₹'},
      {'goal_id': 'g3', 'title': 'Books finished', 'start_value': 0, 'target_value': 24, 'current_value': 19, 'unit': 'books'},
    ]);
    add('life_items', [
      {'kind': 'insurance', 'title': 'Car insurance', 'due_date': addDays(t, 12), 'repeat_months': 12, 'remind_days': 30, 'archived': false},
      {'kind': 'document', 'title': 'Passport', 'due_date': '2029-04-02', 'repeat_months': 120, 'remind_days': 180, 'archived': false},
      {'kind': 'vehicle', 'title': 'Car service', 'due_date': addDays(t, 41), 'repeat_months': 6, 'remind_days': 14, 'archived': false},
      {'kind': 'warranty', 'title': 'Washing machine warranty', 'due_date': addDays(t, -3), 'remind_days': 30, 'archived': false},
    ]);
    final today = parseIso(t);
    final soon = today.add(const Duration(days: 6));
    add('people', [
      {'id': 'p1', 'name': 'Mom', 'relation': 'Family', 'birthday_month': soon.month, 'birthday_day': soon.day, 'birth_year': 1968, 'contact_every_days': 3, 'last_contacted': addDays(t, -1), 'gift_ideas': 'Silk saree, a day trip to Rishikesh', 'archived': false},
      {'id': 'p2', 'name': 'Rahul', 'relation': 'Friend', 'birthday_month': 3, 'birthday_day': 14, 'contact_every_days': 14, 'last_contacted': addDays(t, -20), 'archived': false},
      {'id': 'p3', 'name': 'Priya', 'relation': 'Friend', 'birthday_month': 8, 'birthday_day': 2, 'contact_every_days': 30, 'last_contacted': addDays(t, -9), 'archived': false},
    ]);
    add('books', [
      {'id': 'b1', 'title': 'Atomic Habits', 'author': 'James Clear', 'total_pages': 320, 'current_page': 212, 'status': 'reading', 'started_on': addDays(t, -14)},
      {'id': 'b2', 'title': 'The Psychology of Money', 'author': 'Morgan Housel', 'total_pages': 256, 'current_page': 256, 'status': 'finished', 'rating': 5, 'finished_on': addDays(t, -30)},
      {'id': 'b3', 'title': 'Deep Work', 'author': 'Cal Newport', 'total_pages': 296, 'current_page': 0, 'status': 'want'},
    ]);
    add('reading_logs', [for (var i = 1; i < 12; i++) {'book_id': 'b1', 'log_date': addDays(t, -i), 'pages': 10 + i % 4 * 6}]);
    add('courses', [{'title': 'Flutter & Dart', 'provider': 'Udemy', 'total_lessons': 120, 'done_lessons': 46, 'status': 'active'}]);
    add('skills', [
      {'id': 's1', 'name': 'Guitar', 'level': 4, 'target_level': 7, 'archived': false},
      {'id': 's2', 'name': 'Spanish', 'level': 2, 'target_level': 5, 'archived': false},
    ]);
    add('skill_practice', [for (var i = 0; i < 6; i++) {'skill_id': i.isEven ? 's1' : 's2', 'practiced_on': addDays(t, -i), 'minutes': 20 + i * 5}]);
    add('media_items', [
      {'kind': 'show', 'title': 'Panchayat', 'status': 'in_progress', 'progress': 'S3 E4', 'platform': 'Prime Video'},
      {'kind': 'movie', 'title': 'Interstellar', 'status': 'done', 'rating': 5, 'finished_on': addDays(t, -10)},
      {'kind': 'game', 'title': 'Hollow Knight', 'status': 'want'},
      {'kind': 'podcast', 'title': 'The Seen and the Unseen', 'status': 'in_progress', 'progress': 'Ep 312'},
      {'kind': 'anime', 'title': 'Frieren', 'status': 'want'},
    ]);
    add('trips', [
      {'id': 'tr1', 'name': 'Goa with friends', 'destination': 'North Goa', 'start_date': addDays(t, 9), 'end_date': addDays(t, 13), 'budget': 40000},
      {'id': 'tr2', 'name': 'Jaipur weekend', 'destination': 'Jaipur', 'start_date': addDays(t, -40), 'end_date': addDays(t, -38), 'budget': 15000},
    ]);
    add('packing_items', [for (final (n, p) in [('Sunscreen', true), ('Swimwear', false), ('Charger', true), ('ID card', false), ('Sunglasses', false)]) {'trip_id': 'tr1', 'name': n, 'packed': p}]);
    add('places', [
      {'name': 'Chapora Fort', 'location': 'Goa', 'trip_id': 'tr1', 'visited': false},
      {'name': 'Fontainhas', 'location': 'Panjim', 'trip_id': 'tr1', 'visited': false},
      {'name': 'Ladakh', 'location': 'India', 'visited': false},
      {'name': 'Kyoto', 'location': 'Japan', 'visited': false},
    ]);
    add('possessions', [
      {'name': 'MacBook Air', 'collection': 'Tech', 'purchase_price': 99000, 'current_value': 70000, 'condition': 'like_new', 'uses': 410, 'gone': false, 'purchased_on': '2025-01-10'},
      {'name': 'Road bike', 'collection': 'Sport', 'purchase_price': 32000, 'current_value': 22000, 'condition': 'good', 'uses': 64, 'gone': false},
      {'name': 'Kindle', 'collection': 'Tech', 'purchase_price': 11000, 'current_value': 6000, 'condition': 'good', 'uses': 220, 'gone': false},
    ]);
    add('notes', [
      {'title': 'Gift ideas', 'body': '', 'items': [{'text': 'Mom: silk saree', 'done': false}, {'text': 'Rahul: running watch', 'done': true}], 'color': 'yellow', 'pinned': true, 'archived': false, 'labels': <String>[], 'updated_at': '2026-12-08T10:00:00Z'},
      {'title': 'Book quotes', 'body': '“You do not rise to the level of your goals. You fall to the level of your systems.”', 'color': 'blue', 'pinned': false, 'archived': false, 'labels': ['reading'], 'updated_at': '2026-12-07T10:00:00Z'},
      {'title': 'Startup idea', 'body': 'A habit tracker that actually feels calm. Glass UI, no guilt.', 'color': 'purple', 'pinned': false, 'archived': false, 'labels': <String>[], 'updated_at': '2026-12-05T10:00:00Z'},
    ]);
    add('trackers', [
      {'id': 'tk1', 'name': 'Coffee', 'emoji': '☕', 'fields': [{'id': 'f1', 'label': 'Cups', 'type': 'number', 'unit': 'cups'}, {'id': 'f2', 'label': 'After 4pm', 'type': 'checkbox'}], 'archived': false, 'sort_order': 0},
      {'id': 'tk2', 'name': 'Headache', 'emoji': '🤕', 'fields': [{'id': 'f1', 'label': 'Had one', 'type': 'checkbox'}, {'id': 'f2', 'label': 'How bad', 'type': 'scale'}], 'archived': false, 'sort_order': 1},
    ]);
    add('tracker_entries', [for (var i = 1; i < 10; i++) {'tracker_id': 'tk1', 'entry_date': addDays(t, -i), 'data': {'f1': 1 + i % 3, 'f2': i % 4 == 0}}]);
    add('meals', [
      for (var i = 1; i < 7; i++) {'eaten_on': addDays(t, -i), 'meal': 'dinner', 'description': 'A day of home food', 'calories': 1750 + (i * 370) % 700, 'protein_g': 70 + (i * 17) % 40, 'carbs_g': 230, 'fat_g': 60},
      {'eaten_on': t, 'meal': 'breakfast', 'description': 'Poha with peanuts + chai', 'calories': 380, 'protein_g': 9, 'carbs_g': 58, 'fat_g': 12},
      {'eaten_on': t, 'meal': 'lunch', 'description': '2 rotis, dal, sabzi, curd', 'calories': 620, 'protein_g': 24, 'carbs_g': 86, 'fat_g': 18},
    ]);
    add('drinks', [{'drunk_on': t, 'drunk_at': '09:10', 'kind': 'caffeine', 'label': 'Chai', 'caffeine_mg': 40}, {'drunk_on': t, 'drunk_at': '14:30', 'kind': 'caffeine', 'label': 'Coffee', 'caffeine_mg': 95}]);
    add('grocery_items', [{'name': 'Milk', 'quantity': '2 L', 'done': false}, {'name': 'Eggs', 'quantity': '12', 'done': false}, {'name': 'Bananas', 'done': true}]);
    add('fitness_goals', [{'id': 'fg1', 'goal_text': 'Lose 3 kg before the wedding', 'category': 'lose_weight', 'level': 'intermediate', 'days_per_week': 4, 'minutes': 20, 'start_date': addDays(t, -16), 'end_date': addDays(t, 13), 'active': true}]);
    add('app_connections', [{'provider': 'strava', 'connected_at': '${addDays(t, -20)}T08:00:00Z', 'last_sync_at': DateTime.now().toUtc().subtract(const Duration(minutes: 24)).toIso8601String(), 'last_error': null}, {'provider': 'fitbit', 'connected_at': '${addDays(t, -40)}T08:00:00Z', 'last_sync_at': DateTime.now().toUtc().subtract(const Duration(minutes: 24)).toIso8601String(), 'last_error': null}]);
    add('synced_vitals', [
      for (var i = 0; i < 40; i++) {'provider': 'fitbit', 'reading_on': addDays(t, -i), 'hrv_ms': [52.4, 49.1, 50.3, 47.8, 43.2, 44.6, 48.0, 49.5, 46.9, 45.1, 47.3, 42.8, 44.9, 46.2][i % 14], 'resting_bpm': [57, 57, 58, 58, 60, 60, 58, 58, 59, 59, 58, 61, 60, 59][i % 14]},
    ]);
    add('synced_workouts', [
      {'provider': 'strava', 'done_on': addDays(t, -1), 'kind': 'Run', 'name': 'Morning run', 'duration_min': 32, 'distance_m': 5200, 'calories': 340},
      {'provider': 'strava', 'done_on': addDays(t, -3), 'kind': 'Ride', 'name': 'Evening ride', 'duration_min': 48, 'distance_m': 16400, 'calories': 410},
      {'provider': 'strava', 'done_on': addDays(t, -6), 'kind': 'Walk', 'name': 'Lunch walk', 'duration_min': 25, 'distance_m': 2100, 'calories': 110},
    ]);
    add('workout_logs', [for (final d in const [-16, -14, -12, -10, -7, -5, -3]) {'goal_id': 'fg1', 'done_on': addDays(t, d)}]);
    add('experiments', [
      {'id': 'ex1', 'title': 'No caffeine after noon', 'change': 'No coffee, tea or energy drinks after 12pm', 'metrics': ['sleep', 'sleep_quality', 'energy'], 'start_date': addDays(t, -8), 'days': 14, 'baseline_days': 14},
      {'id': 'ex2', 'title': 'No phone in bed', 'change': "Phone stays out of reach once I'm in bed", 'metrics': ['sleep', 'mood'], 'start_date': addDays(t, -40), 'days': 14, 'baseline_days': 14},
    ]);
    add('experiment_logs', [
      for (var i = 0; i < 8; i++) {'experiment_id': 'ex1', 'log_date': addDays(t, -8 + i), 'kept': i != 3},
      for (var i = 0; i < 14; i++) {'experiment_id': 'ex2', 'log_date': addDays(t, -40 + i), 'kept': i % 5 != 0},
    ]);
    add('pantry_items', [{'name': 'Rice', 'quantity': 2, 'unit': 'kg', 'low_at': 1}, {'name': 'Atta', 'quantity': 0.5, 'unit': 'kg', 'low_at': 1}, {'name': 'Paneer', 'quantity': 1, 'unit': 'pack', 'expires_on': addDays(t, 2)}]);
  }
}
