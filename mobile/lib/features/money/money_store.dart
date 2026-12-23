import 'package:flutter/foundation.dart';

import '../../core/dates.dart';
import '../../data/api.dart';
import '../../data/models.dart';

/// One month of money: transactions, budgets and accounts.
class MoneyStore extends ChangeNotifier {
  MoneyStore() : month = monthStart(todayIso());

  String month;
  String currency = 'INR';
  List<Txn> txns = [];
  List<Budget> budgets = [];
  List<Account> accounts = [];
  bool loading = true;

  /// Couldn't load, and there's nothing from an earlier load to show.
  bool get failed => !loading && error != null && accounts.isEmpty;
  Object? error;

  Future<void> load() async {
    try {
      // Catch up recurring payments that fell due, as the web app does on load.
      try {
        await Rows.instance.rpc('generate_due_recurring_now');
      } catch (_) {}
      final api = Api.instance;
      final r = await Future.wait([api.transactions(month, nextMonthStart(month)), api.budgets(), api.accounts(), api.profile()]);
      txns = r[0] as List<Txn>;
      budgets = r[1] as List<Budget>;
      accounts = r[2] as List<Account>;
      currency = (r[3] as dynamic).currency as String;
      error = null;
    } catch (e) {
      error = e;
    }
    loading = false;
    notifyListeners();
  }

  void shiftMonth(int delta) {
    final d = parseIso(month);
    month = isoDate(DateTime.utc(d.year, d.month + delta, 1));
    loading = true;
    notifyListeners();
    load();
  }

  num get income => txns.where((t) => t.type == 'income').fold<num>(0, (s, t) => s + t.amount);
  num get spent => txns.where((t) => t.type == 'expense').fold<num>(0, (s, t) => s + t.amount);
  num get net => income - spent;
  double? get savingsRate => income > 0 ? (net / income).toDouble() : null;

  num spentOn(String date) => txns.where((t) => t.type == 'expense' && t.date == date).fold<num>(0, (s, t) => s + t.amount);

  Map<String, num> get byCategory {
    final m = <String, num>{};
    for (final t in txns.where((t) => t.type == 'expense')) {
      m[t.category ?? 'Other'] = (m[t.category ?? 'Other'] ?? 0) + t.amount;
    }
    return Map.fromEntries(m.entries.toList()..sort((a, b) => b.value.compareTo(a.value)));
  }

  num spentFor(Budget b) => b.category == null ? spent : (byCategory[b.category] ?? 0);

  /// Share of the month gone, for the even-pace marker on budget bars.
  double get monthPace {
    final today = todayIso();
    if (monthStart(today) != month) return today.compareTo(month) > 0 ? 1 : 0;
    final d = parseIso(today);
    final days = DateTime.utc(d.year, d.month + 1, 0).day;
    return d.day / days;
  }
}
