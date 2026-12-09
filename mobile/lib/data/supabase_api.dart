import 'package:supabase_flutter/supabase_flutter.dart';

import 'api.dart';
import 'models.dart';

/// The live backend: the same Supabase project, tables and row-level security
/// as the web app, so a user sees the same data on both.
class SupabaseApi implements Api {
  SupabaseClient get _db => Supabase.instance.client;
  String get _uid => _db.auth.currentUser!.id;

  @override
  Future<Profile> profile() async {
    final r = await _db.from('profiles').select('display_name,currency,timezone').eq('user_id', _uid).maybeSingle();
    final p = Profile.fromRow(r ?? {});
    if (p.name.isNotEmpty) return p;
    final email = _db.auth.currentUser?.email ?? '';
    return Profile(name: email.split('@').first, currency: p.currency, timezone: p.timezone);
  }

  @override
  Future<DailyEntry> entry(String date) async {
    final r = await _db.from('daily_entries').select(DailyEntry.fields.join(',')).eq('user_id', _uid).eq('entry_date', date).maybeSingle();
    return DailyEntry(date, r);
  }

  @override
  Future<void> saveEntry(String date, Map<String, dynamic> fields) async {
    await _db.from('daily_entries').upsert({...fields, 'user_id': _uid, 'entry_date': date}, onConflict: 'user_id,entry_date');
  }

  @override
  Future<int> addWater(String date, int ml) async {
    final total = await _db.rpc('add_water', params: {'p_date': date, 'p_ml': ml});
    return (total as num?)?.toInt() ?? 0;
  }

  @override
  Future<List<Habit>> habits() async {
    final rows = await _db
        .from('habits')
        .select('id,name,emoji,kind,days,start_date,color,time_of_day,goal_value,goal_unit')
        .eq('user_id', _uid)
        .eq('archived', false)
        .order('sort_order')
        .order('created_at');
    return rows.map(Habit.fromRow).toList();
  }

  @override
  Future<List<HabitLog>> habitLogs(String from, String to) async {
    final rows = await _db.from('habit_logs').select('habit_id,log_date,status,value').eq('user_id', _uid).gte('log_date', from).lte('log_date', to);
    return rows.map(HabitLog.fromRow).toList();
  }

  @override
  Future<void> setHabitLog(String habitId, String date, String? status, {num? value}) async {
    if (status == null) {
      await _db.from('habit_logs').delete().eq('habit_id', habitId).eq('log_date', date).eq('user_id', _uid);
    } else {
      await _db.from('habit_logs').upsert(
        {'user_id': _uid, 'habit_id': habitId, 'log_date': date, 'status': status, 'reason': null, 'value': value},
        onConflict: 'habit_id,log_date',
      );
    }
  }

  @override
  Future<void> addHabit(Habit habit) async {
    final count = await _db.from('habits').count().eq('user_id', _uid).eq('archived', false);
    if (count >= 30) throw const ApiError('You can have up to 30 habits. Archive one first.');
    await _db.from('habits').insert({...habit.toInsert(), 'user_id': _uid, 'sort_order': count});
  }

  @override
  Future<void> archiveHabit(String id) async {
    await _db.from('habits').update({'archived': true}).eq('id', id).eq('user_id', _uid);
  }

  @override
  Future<List<Account>> accounts() async {
    final rows = await _db.from('accounts').select('id,name,type,opening_balance').eq('user_id', _uid).eq('archived', false).order('created_at');
    return rows.map(Account.fromRow).toList();
  }

  @override
  Future<Account> addAccount(String name, String type) async {
    final r = await _db.from('accounts').insert({'user_id': _uid, 'name': name, 'type': type}).select('id,name,type,opening_balance').single();
    return Account.fromRow(r);
  }

  @override
  Future<List<Txn>> transactions(String from, String to) async {
    final rows = await _db
        .from('transactions')
        .select('id,occurred_on,amount,type,category,account_id,to_account_id,description')
        .eq('user_id', _uid)
        .isFilter('deleted_at', null)
        .gte('occurred_on', from)
        .lt('occurred_on', to)
        .order('occurred_on', ascending: false)
        .order('created_at', ascending: false);
    return rows.map(Txn.fromRow).toList();
  }

  @override
  Future<void> addTransaction({required String type, required num amount, required String date, required String accountId, String? category, String? description}) async {
    await _db.from('transactions').insert({
      'user_id': _uid,
      'type': type,
      'amount': (amount * 100).round() / 100,
      'occurred_on': date,
      'account_id': accountId,
      'category': category,
      'description': (description == null || description.trim().isEmpty) ? null : description.trim(),
    });
  }

  @override
  Future<void> deleteTransaction(String id) async {
    // Soft delete, like the web app: it can be restored from Settings there.
    await _db.from('transactions').update({'deleted_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id).eq('user_id', _uid);
  }

  @override
  Future<List<Budget>> budgets() async {
    final rows = await _db.from('budgets').select('id,category,monthly_limit').eq('user_id', _uid);
    return rows.map(Budget.fromRow).toList();
  }

  @override
  Future<void> setBudget(String? category, num limit) async {
    final q = _db.from('budgets').select('id').eq('user_id', _uid);
    final existing = await (category == null ? q.isFilter('category', null) : q.eq('category', category)).maybeSingle();
    if (existing != null) {
      await _db.from('budgets').update({'monthly_limit': limit}).eq('id', existing['id'] as String);
    } else {
      await _db.from('budgets').insert({'user_id': _uid, 'category': category, 'monthly_limit': limit});
    }
  }

  @override
  Future<void> deleteBudget(String id) async {
    await _db.from('budgets').delete().eq('id', id).eq('user_id', _uid);
  }

  @override
  Future<List<Task>> topTasks(String date) async {
    final rows = await _db.from('tasks').select('id,title,status').eq('user_id', _uid).eq('focus_date', date).isFilter('deleted_at', null).order('created_at');
    return rows.map(Task.fromRow).toList();
  }

  @override
  Future<void> addTopTask(String title, String date) async {
    await _db.from('tasks').insert({'user_id': _uid, 'title': title, 'focus_date': date});
  }

  @override
  Future<void> setTaskDone(String id, bool done) async {
    await _db.from('tasks').update({
      'status': done ? 'completed' : 'not_started',
      'completed_at': done ? DateTime.now().toUtc().toIso8601String() : null,
    }).eq('id', id).eq('user_id', _uid);
  }
}

class ApiError implements Exception {
  const ApiError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A short, human message for anything thrown by the API.
String friendlyError(Object e) {
  if (e is ApiError) return e.message;
  if (e is AuthException) return e.message;
  if (e is PostgrestException) {
    if (e.message.contains('freeze')) return 'No streak freezes left this month';
    if (e.message.contains('today or earlier')) return 'You can only log today or earlier';
  }
  return "Couldn't save. Check your connection and try again.";
}
