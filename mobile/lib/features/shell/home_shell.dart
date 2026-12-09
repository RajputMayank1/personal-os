import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../habits/habits_screen.dart';
import '../habits/habits_store.dart';
import '../money/money_screen.dart';
import '../money/money_store.dart';
import '../money/transaction_sheet.dart';
import '../focus/focus_screen.dart';
import '../health/health_screen.dart';
import '../history/history_screen.dart';
import '../tasks/tasks_screen.dart';
import '../today/today_screen.dart';

/// Signed-in app: a bottom bar with the core areas. New areas get a tab or a
/// tile on More (see mobile/README.md).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.themeMode, this.onSignOut});
  final ValueNotifier<ThemeMode> themeMode;
  final VoidCallback? onSignOut;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  final _habits = HabitsStore();
  final _money = MoneyStore();
  final _tasksReload = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    _habits.load();
    _money.load();
  }

  @override
  void dispose() {
    _habits.dispose();
    _money.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final pages = [
      TodayScreen(habits: _habits, money: _money),
      TasksScreen(reload: _tasksReload),
      HabitsScreen(store: _habits),
      MoneyScreen(store: _money),
      _MoreScreen(themeMode: widget.themeMode, onSignOut: widget.onSignOut),
    ];
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Aurora(child: SafeArea(bottom: false, child: IndexedStack(index: _tab, children: pages))),
      floatingActionButton: _tab == 4
          ? null
          : FloatingActionButton(
              backgroundColor: p.accent,
              foregroundColor: p.onAccent,
              onPressed: () async {
                if (_tab == 1) {
                  if (await showTaskSheet(context) == true) _tasksReload.value++;
                  return;
                }
                if (_tab == 2) return showAddHabit(context, _habits);
                if (await showTransactionSheet(context) == true) _money.load();
              },
              child: const Icon(Icons.add),
            ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: p.surface,
        indicatorColor: p.accentSoft,
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.wb_sunny_outlined), selectedIcon: Icon(Icons.wb_sunny), label: 'Today'),
          NavigationDestination(icon: Icon(Icons.task_alt_outlined), selectedIcon: Icon(Icons.task_alt), label: 'Tasks'),
          NavigationDestination(icon: Icon(Icons.check_circle_outline), selectedIcon: Icon(Icons.check_circle), label: 'Habits'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'Money'),
          NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view), label: 'More'),
        ],
      ),
    );
  }
}

class _MoreScreen extends StatelessWidget {
  const _MoreScreen({required this.themeMode, this.onSignOut});
  final ValueNotifier<ThemeMode> themeMode;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final email = Config.demo ? 'demo@selfstacker.com' : Supabase.instance.client.auth.currentUser?.email ?? '';
    Widget area(String emoji, String title, String sub, Widget Function() page) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GlassCard(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page())),
            child: Row(children: [
              Text(emoji, style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: p.text)),
                  Text(sub, style: TextStyle(color: p.muted, fontSize: 12)),
                ]),
              ),
              Icon(Icons.chevron_right, color: p.muted),
            ]),
          ),
        );
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
      PageHeader(title: 'More', subtitle: email),
      area('❤️', 'Health', 'Water, steps, sleep and weight with charts', () => const HealthScreen()),
      area('🧠', 'Focus', 'Focus sessions and deep work', () => const FocusScreen()),
      area('📅', 'History', 'The last 6 weeks; open any day to edit it', () => const HistoryScreen()),
      const SizedBox(height: 2),
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const CardTitle('Appearance'),
          ValueListenableBuilder(
            valueListenable: themeMode,
            builder: (context, mode, _) => SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('System')),
                ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
              ],
              selected: {mode},
              onSelectionChanged: (s) => themeMode.value = s.first,
            ),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      GlassCard(
        onTap: () => launchUrl(Uri.parse('https://selfstacker.com'), mode: LaunchMode.externalApplication),
        child: Row(children: [
          const Text('🧭', style: TextStyle(fontSize: 22)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Everything else', style: TextStyle(fontWeight: FontWeight.w600, color: p.text)),
              Text('Food, goals, insights, journal and more are on selfstacker.com for now. Same account, same data.', style: TextStyle(color: p.muted, fontSize: 12)),
            ]),
          ),
          Icon(Icons.open_in_new, color: p.muted, size: 18),
        ]),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(onPressed: onSignOut, icon: const Icon(Icons.logout), label: const Text('Sign out')),
    ]);
  }
}
