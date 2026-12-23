import 'package:intl/intl.dart';

const expenseCategories = ['Food', 'Shopping', 'Travel', 'Fuel', 'Bills', 'Rent', 'Education', 'Health', 'Entertainment', 'Family', 'Personal', 'Other'];
const incomeCategories = ['Salary', 'Professional', 'Business', 'Other income'];

String formatMoney(num amount, String currency, {bool compact = false}) {
  final f = NumberFormat.simpleCurrency(name: currency, locale: currency == 'INR' ? 'en_IN' : 'en');
  final s = f.format(amount);
  return amount == amount.roundToDouble() ? s.replaceAll(RegExp(r'\.00$'), '') : s;
}

/// Counts with separators: "7,228 steps".
String formatCount(num n) => NumberFormat.decimalPattern('en').format(n);
