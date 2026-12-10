import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config.dart';
import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/nav.dart';
import '../../core/prefs.dart';
import '../../core/reminders.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../capture/capture_screen.dart';
import '../coach/coach_screen.dart';
import '../connections/connections_screen.dart';
import '../experiments/experiments_screen.dart';
import '../family/family_screen.dart';
import '../fitness/fitness_screen.dart';
import '../focus/focus_screen.dart';
import '../food/food_screen.dart';
import '../goals/goals_screen.dart';
import '../habits/habits_screen.dart';
import '../habits/habits_store.dart';
import '../health/health_screen.dart';
import '../history/history_screen.dart';
import '../insights/insights_screen.dart';
import '../journal/journal_screen.dart';
import '../learn/learn_screen.dart';
import '../life/life_screen.dart';
import '../media/media_screen.dart';
import '../money/money_screen.dart';
import '../money/money_store.dart';
import '../money/plan_screen.dart';
import '../money/transaction_sheet.dart';
import '../money/wealth_screen.dart';
import '../notes/notes_screen.dart';
import '../projects/projects_screen.dart';
import '../review/review_screen.dart';
import '../settings/settings_screen.dart';
import '../share/share_screen.dart';
import '../share/wrapped_screen.dart';
import '../streaks/streaks.dart';
import '../study/study_lock.dart';
import '../study/study_screen.dart';
import '../stuff/stuff_screen.dart';
import '../tasks/tasks_screen.dart';
import '../timelog/timelog_screen.dart';
import '../today/today_screen.dart';
import '../trackers/trackers_screen.dart';
import '../travel/travel_screen.dart';

/// Signed-in app: a bottom bar with the daily areas, and More for the rest.
/// Areas switched off in Settings leave the bar and the More hub.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.themeMode, this.onSignOut});
  final ValueNotifier<ThemeMode> themeMode;
  final VoidCallback? onSignOut;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  String _tab = 'today';
  final _habits = HabitsStore();
  final _money = MoneyStore();
  final _tasksReload = ValueNotifier(0);
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _onTabRequest() {
    final t = tabRequest.value;
    if (t == null) return;
    tabRequest.value = null;
    setState(() => _tab = t);
  }

  Future<void> _start() async {
    tabRequest.addListener(_onTabRequest);
    final pro = Pro.refresh();
    await Prefs.loadZone();
    if (!mounted) return;
    setState(() => _ready = true);
    // Streak protection runs once the habits and Pro status are in.
    Future.wait([_habits.load(), pro]).then((_) async {
      final saved = await protectStreaks(_habits.habits, _habits.logs);
      if (saved.any) {
        streakSaved.value = saved;
        _habits.load();
      }
    });
    _money.load();
    Prefs.load(widget.themeMode);
    // A study session still running locks the app again.
    Reminders.reschedule().whenComplete(() async {
      try {
        final s = await runningStudy();
        if (s != null && mounted) openStudyLock(context, s);
      } catch (_) {}
    });
    // Demo builds can open an area straight away (?open=Study), for screenshots.
    final open = Config.demo ? Uri.base.queryParameters['open'] : null;
    if (open != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final page = open == 'Settings'
            ? SettingsScreen(onSignOut: widget.onSignOut)
            : _MoreScreen(money: _money).sections().expand((s) => s.$2).where((a) => a.title == open).firstOrNull?.page();
        if (page != null && mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => page));
      });
    }
  }

  @override
  void dispose() {
    tabRequest.removeListener(_onTabRequest);
    _habits.dispose();
    _money.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !_ready
      ? const Scaffold(backgroundColor: Colors.transparent, body: Aurora(child: Center(child: CircularProgressIndicator())))
      : ValueListenableBuilder(valueListenable: Prefs.hidden, builder: (context, hidden, _) => _build(context, hidden));

  Widget _build(BuildContext context, Set<String> hidden) {
    final p = context.pal;
    final tabs = <(String, NavigationDestination, Widget)>[
      ('today', const NavigationDestination(icon: Icon(Icons.wb_sunny_outlined), selectedIcon: Icon(Icons.wb_sunny), label: 'Today'), TodayScreen(habits: _habits, money: _money)),
      ('tasks', const NavigationDestination(icon: Icon(Icons.task_alt_outlined), selectedIcon: Icon(Icons.task_alt), label: 'Tasks'), TasksScreen(reload: _tasksReload)),
      if (!hidden.contains('habits'))
        ('habits', const NavigationDestination(icon: Icon(Icons.check_circle_outline), selectedIcon: Icon(Icons.check_circle), label: 'Habits'), HabitsScreen(store: _habits)),
      if (!hidden.contains('money'))
        ('money', const NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'Money'), MoneyScreen(store: _money)),
      ('more', const NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view_rounded), label: 'More'), _MoreScreen(money: _money, onSignOut: widget.onSignOut)),
    ];
    var index = tabs.indexWhere((t) => t.$1 == _tab);
    if (index < 0) index = 0;
    final tab = tabs[index].$1;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Aurora(child: SafeArea(bottom: false, child: IndexedStack(index: index, children: [for (final t in tabs) t.$3]))),
      floatingActionButton: tab == 'more'
          ? null
          : FloatingActionButton(
              backgroundColor: p.accent,
              foregroundColor: p.onAccent,
              onPressed: () async {
                if (tab == 'tasks') {
                  if (await showTaskSheet(context) == true) {
                    _tasksReload.value++;
                    Reminders.reschedule();
                  }
                  return;
                }
                if (tab == 'habits') return showAddHabit(context, _habits);
                if (!context.mounted) return;
                if (await showTransactionSheet(context) == true) _money.load();
              },
              child: const Icon(Icons.add),
            ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: p.surface,
        indicatorColor: p.accentSoft,
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => _tab = tabs[i].$1),
        destinations: [for (final t in tabs) t.$2],
      ),
    );
  }
}

/// One area on the More hub.
class _Area {
  const _Area(this.id, this.emoji, this.title, this.sub, this.colors, this.page);
  final String? id; // module id, or null when it's always on
  final String emoji;
  final String title;
  final String sub;
  final List<Color> colors;
  final Widget Function() page;
}

class _MoreScreen extends StatelessWidget {
  const _MoreScreen({required this.money, this.onSignOut});
  final MoneyStore money;
  final VoidCallback? onSignOut;

  static const _rose = [Color(0xFFE64980), Color(0xFFF783AC)];
  static const _green = [Color(0xFF2F9E44), Color(0xFF20C997)];
  static const _indigo = [Color(0xFF4C6EF5), Color(0xFF7048E8)];
  static const _amber = [Color(0xFFF08C00), Color(0xFFFFC078)];
  static const _teal = [Color(0xFF1098AD), Color(0xFF3BC9DB)];
  static const _violet = [Color(0xFF7048E8), Color(0xFFDA77F2)];
  static const _slate = [Color(0xFF495057), Color(0xFF868E96)];

  List<(String, List<_Area>)> sections() => [
        ('Body and mind', [
          _Area('health', '❤️', 'Health', 'Water, steps, sleep, weight', _rose, () => const HealthScreen()),
          _Area('food', '🥗', 'Food', 'Meals, caffeine, fasting', _green, () => const FoodScreen()),
          _Area('focus', '🧠', 'Focus', 'Timer and deep work', _indigo, () => const FocusScreen()),
          _Area('focus', '🧘', 'Time log', 'Meditation, reading, practice', _violet, () => const TimeLogScreen()),
          _Area('health', '🏋️', 'Fitness', 'Your workout plan', _amber, () => const FitnessScreen()),
          _Area('health', '🔗', 'Connected apps', 'Strava and Fitbit', _slate, () => const ConnectionsScreen()),
          _Area('trackers', '📊', 'Trackers', 'Your own daily trackers', _teal, () => const TrackersScreen()),
        ]),
        ('Plan and reflect', [
          _Area('goals', '🎯', 'Goals', 'Goals and key results', _amber, () => const GoalsScreen()),
          _Area('projects', '🗂️', 'Projects', 'Bigger work, step by step', _indigo, () => const ProjectsScreen()),
          _Area('journal', '📖', 'Journal', 'Wins and reflections', _violet, () => const JournalScreen()),
          _Area('notes', '📝', 'Notes', 'Notes and checklists', _amber, () => const NotesScreen()),
          _Area('study', '🎓', 'Study', 'Exams, chapters, sessions', _rose, () => const StudyScreen()),
          _Area('insights', '🧭', 'Coach', 'Life score and next steps', _indigo, () => const CoachScreen()),
          _Area('insights', '🗓️', 'Review', 'Your week, month, year', _violet, () => const ReviewScreen()),
          _Area('insights', '💡', 'Insights', 'What makes a better day', _teal, () => const InsightsScreen()),
          _Area('insights', '🧪', 'Experiments', 'Test one change at a time', _green, () => const ExperimentsScreen()),
          _Area(null, '📅', 'History', 'Every day, editable', _slate, () => const HistoryScreen()),
          _Area(null, '📸', 'Share', 'Your month as a card', _rose, () => const ShareScreen()),
          _Area(null, '✨', 'Year Wrapped', 'Your year as a story', _violet, () => const WrappedScreen()),
        ]),
        ('Money', [
          _Area('money', '🔁', 'Bills', 'Bills and subscriptions', _rose, () => PlanScreen(currency: money.currency)),
          _Area('money', '🏦', 'Net worth', 'Savings, debts, assets', _green, () => WealthScreen(currency: money.currency)),
        ]),
        ('Life', [
          _Area('life', '🪪', 'Life admin', 'Renewals and people', _indigo, () => const LifeScreen()),
          _Area('learn', '📚', 'Learn', 'Books, courses, skills', _amber, () => const LearnScreen()),
          _Area('media', '🎬', 'Watchlist', 'Movies, shows, games', _violet, () => const MediaScreen()),
          _Area('travel', '✈️', 'Travel', 'Trips and bucket list', _teal, () => const TravelScreen()),
          _Area('stuff', '📦', 'Things', 'What you own, cost per use', _slate, () => const StuffScreen()),
          _Area('family', '🏡', 'Family', 'Shared lists at home', _green, () => const FamilyScreen()),
        ]),
      ];

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final email = Config.demo ? 'demo@selfstacker.com' : Supabase.instance.client.auth.currentUser?.email ?? '';
    void open(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    return ValueListenableBuilder(
      valueListenable: Prefs.hidden,
      builder: (context, hidden, _) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
        PageHeader(
          title: 'Everything',
          subtitle: longDate(todayIso()),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton.filledTonal(tooltip: 'Search and capture', onPressed: () => open(const CaptureScreen()), icon: const Icon(Icons.search)),
            const SizedBox(width: 6),
            IconButton.filledTonal(
              tooltip: 'Settings',
              onPressed: () => open(SettingsScreen(onSignOut: onSignOut)),
              icon: const Icon(Icons.settings_outlined),
            ),
          ]),
        ),
        for (final (title, areas) in sections())
          if (areas.any((a) => a.id == null || !hidden.contains(a.id))) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 10),
              child: Text(title.toUpperCase(), style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
            ),
            LayoutBuilder(builder: (context, c) {
              final shown = areas.where((a) => a.id == null || !hidden.contains(a.id)).toList();
              final w = (c.maxWidth - 10) / 2;
              return Wrap(spacing: 10, runSpacing: 10, children: [
                for (var i = 0; i < shown.length; i++)
                  // An odd one out spans the row, so the grid never ends on a gap.
                  SizedBox(width: shown.length.isOdd && i == shown.length - 1 ? c.maxWidth : w, child: _Tile(area: shown[i], onTap: () => open(shown[i].page()))),
              ]);
            }),
            const SizedBox(height: 14),
          ],
        GlassCard(
          onTap: () => open(SettingsScreen(onSignOut: onSignOut)),
          child: Row(children: [
            const GradientIcon('⚙️', colors: _slate, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Settings', style: TextStyle(fontWeight: FontWeight.w600, color: p.text)),
                Text(email.isEmpty ? 'Profile, goals, areas' : email, style: TextStyle(color: p.muted, fontSize: 12), overflow: TextOverflow.ellipsis),
              ]),
            ),
            Icon(Icons.chevron_right, color: p.muted),
          ]),
        ),
      ]),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.area, required this.onTap});
  final _Area area;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: SizedBox(
        height: 92,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GradientIcon(area.emoji, colors: area.colors, size: 38),
          const Spacer(),
          Text(area.title, style: TextStyle(fontWeight: FontWeight.w700, color: p.text, fontSize: 15)),
          Text(area.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 11.5)),
        ]),
      ),
    );
  }
}
