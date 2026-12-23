import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config.dart';
import '../../core/dates.dart';
import '../../core/focus.dart';
import '../../core/glass.dart';
import '../../core/home_widgets.dart';
import '../../core/nav.dart';
import '../../core/prefs.dart';
import '../../core/reminders.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../../data/api.dart';
import '../../data/supabase_api.dart';
import '../checkin/checkin_screen.dart';
import '../checkin/quick_checkin.dart';
import '../habits/habits_screen.dart';
import '../habits/habits_store.dart';
import '../insights/cross_life.dart';
import '../insights/insights_screen.dart';
import '../money/money_store.dart';
import '../money/transaction_sheet.dart';
import '../onboarding/focus_screen.dart';
import '../rewards/day_summary_screen.dart';
import '../rewards/rewards_store.dart';
import '../settings/settings_screen.dart';
import '../streaks/streaks.dart';
import '../study/study_lock.dart';
import '../tasks/tasks_screen.dart';
import '../today/today_screen.dart';
import '../voice/voice_inbox.dart';
import '../voice/voice_note_screen.dart';
import 'log_screen.dart';
import 'me_screen.dart';

/// Signed-in app: four tabs (Today, Log, Insights, Me). Everything else lives
/// in Spaces on Me, and areas switched off leave the app entirely.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.themeMode, this.onSignOut});
  final ValueNotifier<ThemeMode> themeMode;
  final VoidCallback? onSignOut;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  String _tab = 'today';
  String _logSection = 'habits';
  final _habits = HabitsStore();
  final _money = MoneyStore();
  final _tasksReload = ValueNotifier(0);
  final _todayReload = ValueNotifier(0);
  bool _ready = false;
  bool _askFocus = false;
  Uri? _pendingWidgetTap;
  StreamSubscription<Uri?>? _widgetTaps;

  bool get _live => !Config.demo && Config.hasBackend;
  String get _user => _live ? Supabase.instance.client.auth.currentUser?.id ?? 'me' : 'demo';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  /// Older links ask for the tabs that are now Log sections.
  void _onTabRequest() {
    final t = tabRequest.value;
    if (t == null) return;
    tabRequest.value = null;
    _go(t);
  }

  void _go(String t) => setState(() {
        switch (t) {
          case 'habits' || 'money' || 'tasks':
            _tab = 'log';
            _logSection = t;
          case 'more':
            _tab = 'me';
          default:
            _tab = t;
        }
      });

  void _syncWidgets() => HomeWidgets.schedule(_habits, _money);

  Future<void> _start() async {
    tabRequest.addListener(_onTabRequest);
    final pro = Pro.refresh();
    // Areas decide the tabs, and whether to ask what to focus on, so load them first.
    await Future.wait([Prefs.loadZone(), Prefs.load(widget.themeMode).timeout(const Duration(seconds: 6), onTimeout: () {}), RewardsStore.instance.open(_user)]);
    final open = Config.demo ? Uri.base.queryParameters['open'] : null;
    final ask = open == null && await FocusOnboarding.shouldAsk(_user);
    if (!mounted) return;
    setState(() {
      _ready = true;
      _askFocus = ask;
    });
    // Streak protection runs once the habits and Pro status are in.
    Future.wait([_habits.load(), pro]).then((_) async {
      final saved = await protectStreaks(_habits.habits, _habits.logs);
      if (saved.any) {
        streakSaved.value = saved;
        _habits.load();
      }
    });
    _money.load();
    _habits.addListener(_syncWidgets);
    _money.addListener(_syncWidgets);
    Prefs.hidden.addListener(_syncWidgets);
    // A study session still running locks the app again.
    Reminders.reschedule().whenComplete(() async {
      try {
        final s = await runningStudy();
        if (s != null && mounted) openStudyLock(context, s);
      } catch (_) {}
    });
    // Home-screen widget taps: the one that opened the app, then any later ones.
    _pendingWidgetTap = await HomeWidgets.launchedFrom();
    _widgetTaps = HomeWidgets.clicks.listen((uri) {
      _pendingWidgetTap = uri;
      _handleWidgetTap();
    });
    _handleWidgetTap();
    // Notes and reminders said to Google Assistant.
    VoiceInbox.attach((message, task) {
      if (task) _tasksReload.value++;
      if (mounted) toast(context, message);
    });
    // Demo builds can open an area straight away (?open=Study), for screenshots.
    if (open != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final page = open == 'Settings' ? SettingsScreen(onSignOut: widget.onSignOut) : pageByTitle(open, _money);
        if (page != null && mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => page));
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Leaving the app is when the widgets most need to be current.
    if (state == AppLifecycleState.paused && _ready) HomeWidgets.sync(_habits, _money);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    tabRequest.removeListener(_onTabRequest);
    Prefs.hidden.removeListener(_syncWidgets);
    _widgetTaps?.cancel();
    VoiceInbox.detach();
    _habits.dispose();
    _money.dispose();
    super.dispose();
  }

  Future<void> _focusDone() async {
    await FocusOnboarding.markDone(_user);
    if (!mounted) return;
    setState(() => _askFocus = false);
    _handleWidgetTap();
  }

  /// selfstacker://widget/habit?id=…, task?id=…, water?ml=250, mood?v=3, expense, checkin, open?to=habits
  Future<void> _handleWidgetTap() async {
    final uri = _pendingWidgetTap;
    if (uri == null || !_ready || _askFocus || !mounted) return;
    _pendingWidgetTap = null;
    if (uri.host != 'widget') return;
    final action = uri.pathSegments.firstOrNull ?? '';
    final today = todayIso();
    switch (action) {
      case 'habit':
        if (_habits.loading) await _habits.load();
        final h = _habits.habits.where((h) => h.id == uri.queryParameters['id']).firstOrNull;
        if (h == null || h.goalValue != null) return _go('habits');
        if (_habits.logFor(h.id, today)?.status == 'done') return _go('today');
        _go('today');
        try {
          await _habits.setStatus(h, today, 'done');
          final streak = _habits.streak(h);
          if (mounted) toast(context, '${h.emoji ?? '✅'} ${h.name} done${streak > 1 ? '. 🔥 $streak in a row!' : '. Nice start!'}');
        } catch (e) {
          if (mounted) toast(context, friendlyError(e));
        }
      case 'mood':
        final v = int.tryParse(uri.queryParameters['v'] ?? '');
        _go('today');
        if (v != null && v >= 1 && v <= 5) {
          try {
            await Api.instance.saveEntry(today, {'mood': v});
            _todayReload.value++;
          } catch (e) {
            if (mounted) toast(context, friendlyError(e));
          }
        }
        await _openCheckin();
      case 'checkin':
        _go('today');
        await _openCheckin();
      case 'task':
        _go('today');
        final id = uri.queryParameters['id'];
        if (id == null) return;
        try {
          await Api.instance.setTaskDone(id, true);
          _todayReload.value++;
          if (mounted) toast(context, '☑️ Done. +10 XP');
        } catch (e) {
          if (mounted) toast(context, friendlyError(e));
        }
      case 'water':
        _go('today');
        final ml = int.tryParse(uri.queryParameters['ml'] ?? '') ?? 250;
        try {
          final total = await Api.instance.addWater(today, ml.clamp(50, 1000));
          _todayReload.value++;
          if (mounted) toast(context, '💧 ${(total / 1000).toStringAsFixed(2)} L today');
        } catch (e) {
          if (mounted) toast(context, friendlyError(e));
        }
      case 'expense':
        _go('money');
        if (await showTransactionSheet(context) == true) _money.load();
      case 'open':
        _go(uri.queryParameters['to'] ?? 'today');
    }
  }

  Future<void> _openCheckin() async {
    if (!mounted) return;
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CheckinScreen(date: todayIso())));
    if (saved == true) clearLifeLinks();
    _todayReload.value++;
    HomeWidgets.sync(_habits, _money);
    if (saved == true && mounted) await showDaySummary(context, _habits);
  }

  /// The + on Today: one place to log anything.
  Future<void> _logSheet() async {
    final p = context.pal;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 12), child: Text('Log something', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: p.text))),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.3,
              children: [
                if (Prefs.shows('money')) _LogChoice('💸', 'Expense', 'expense'),
                if (Prefs.shows('money')) _LogChoice('💰', 'Income', 'income'),
                const _LogChoice('⚡', '10-sec check-in', 'quick'),
                const _LogChoice('🎙️', 'Talk about your day', 'voice'),
                const _LogChoice('🌙', 'Full check-in', 'checkin'),
                const _LogChoice('☑️', 'Task', 'task'),
                if (Prefs.shows('habits')) const _LogChoice('✅', 'New habit', 'habit'),
              ],
            ),
          ]),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'expense' || 'income':
        if (await showTransactionSheet(context, type: choice) == true) _money.load();
      case 'quick':
        if (await showQuickCheckin(context, habits: _habits, money: _money) == true) _money.load();
        _todayReload.value++;
        HomeWidgets.sync(_habits, _money);
      case 'voice':
        final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => VoiceNoteScreen(habits: _habits)));
        if (saved == true) {
          _money.load();
          _habits.load();
          _tasksReload.value++;
          _todayReload.value++;
          HomeWidgets.sync(_habits, _money);
        }
      case 'checkin':
        await _openCheckin();
      case 'task':
        if (await showTaskSheet(context) == true) {
          _tasksReload.value++;
          _todayReload.value++;
          Reminders.reschedule();
        }
      case 'habit':
        await showAddHabit(context, _habits);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const Scaffold(backgroundColor: Colors.transparent, body: Aurora(child: Center(child: CircularProgressIndicator())));
    if (_askFocus) return FocusPickScreen(onDone: _focusDone);
    return ValueListenableBuilder(valueListenable: Prefs.hidden, builder: (context, hidden, _) => _build(context, hidden));
  }

  Widget _build(BuildContext context, Set<String> hidden) {
    final p = context.pal;
    final sections = logSections(hidden);
    final section = sections.any((s) => s.$1 == _logSection) ? _logSection : sections.first.$1;
    final tabs = <(String, NavigationDestination, Widget)>[
      (
        'today',
        const NavigationDestination(icon: Icon(Icons.wb_sunny_outlined), selectedIcon: Icon(Icons.wb_sunny), label: 'Today'),
        TodayScreen(habits: _habits, money: _money, refresh: _todayReload),
      ),
      (
        'log',
        const NavigationDestination(icon: Icon(Icons.edit_note_outlined), selectedIcon: Icon(Icons.edit_note), label: 'Log'),
        LogScreen(
          section: section,
          hidden: hidden,
          onSection: (s) => setState(() => _logSection = s),
          habits: _habits,
          money: _money,
          tasksReload: _tasksReload,
        ),
      ),
      (
        'insights',
        const NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights), label: 'Insights'),
        InsightsScreen(header: [
          const PageHeader(kicker: 'LOOK BACK', title: 'Insights', subtitle: 'How your days are really going'),
          _Deeper(hidden: hidden),
          const SizedBox(height: 14),
        ]),
      ),
      (
        'me',
        const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Me'),
        MeScreen(money: _money, onSignOut: _signOut),
      ),
    ];
    var index = tabs.indexWhere((t) => t.$1 == _tab);
    if (index < 0) index = 0;
    final tab = tabs[index].$1;
    // Tablets, foldables open and landscape: a frosted sidebar instead of the bottom bar.
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final pages = IndexedStack(index: index, children: [for (var i = 0; i < tabs.length; i++) TickerMode(enabled: i == index, child: tabs[i].$3)]);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Aurora(
        maxWidth: double.infinity,
        child: SafeArea(
          bottom: false,
          child: wide
              ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _Sidebar(items: [for (final t in tabs) (t.$2.icon, t.$2.selectedIcon ?? t.$2.icon, t.$2.label)], selected: index, onSelect: (i) => setState(() => _tab = tabs[i].$1), onAdd: _logSheet),
                  Expanded(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1000), child: pages))),
                ])
              : pages,
        ),
      ),
      floatingActionButton: switch (tab) {
        'today' when wide => null,
        'today' => FloatingActionButton(
            tooltip: 'Log something',
            backgroundColor: p.accent,
            foregroundColor: p.onAccent,
            onPressed: _logSheet,
            child: const Icon(Icons.add),
          ),
        'log' => FloatingActionButton(
            tooltip: switch (section) { 'habits' => 'New habit', 'money' => 'Add money', _ => 'New task' },
            backgroundColor: p.accent,
            foregroundColor: p.onAccent,
            onPressed: () async {
              if (section == 'tasks') {
                if (await showTaskSheet(context) == true) {
                  _tasksReload.value++;
                  Reminders.reschedule();
                }
                return;
              }
              if (section == 'habits') return showAddHabit(context, _habits);
              if (!context.mounted) return;
              if (await showTransactionSheet(context) == true) _money.load();
            },
            child: const Icon(Icons.add),
          ),
        _ => null,
      },
      extendBody: true,
      bottomNavigationBar: wide
          ? null
          : ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: DecoratedBox(
            decoration: BoxDecoration(color: p.navFill, border: Border(top: BorderSide(color: p.text.withValues(alpha: 0.08)))),
            child: NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (i) => setState(() => _tab = tabs[i].$1),
              destinations: [for (final t in tabs) t.$2],
            ),
          ),
        ),
      ),
    );
  }

  void _signOut() {
    HomeWidgets.clear();
    widget.onSignOut?.call();
  }
}

/// The frosted sidebar on wide screens: the app's name and one pill per tab.
class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.items, required this.selected, required this.onSelect, this.onAdd});
  final VoidCallback? onAdd;
  final List<(Widget, Widget, String)> items;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
      child: SizedBox(
        width: 200,
        child: GlassCard(
          radius: 26,
          padding: const EdgeInsets.fromLTRB(12, 18, 12, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        gradient: LinearGradient(colors: [p.accent, p.accent2]),
                      ),
                      child: Icon(Icons.layers_rounded, size: 18, color: p.onAccent),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'SelfStacker',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.text, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (onAdd != null) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: onAdd,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Log something'),
                    style: FilledButton.styleFrom(shape: const StadiumBorder(), alignment: Alignment.centerLeft, padding: const EdgeInsets.symmetric(horizontal: 16)),
                  ),
                ),
                const SizedBox(height: 18),
              ],
              Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 8), child: Text('YOUR DAY', style: AppType.kicker(p.muted))),
              for (var i = 0; i < items.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => onSelect(i),
                      child: Ink(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          // The current tab is a solid pill: ink by day, white at night.
                          color: i == selected ? p.accent : null,
                          border: i == selected ? Border.all(color: p.text.withValues(alpha: 0.12)) : null,
                        ),
                        child: Row(
                          children: [
                            IconTheme(
                              data: IconThemeData(size: 20, color: i == selected ? p.onAccent : p.muted),
                              child: i == selected ? items[i].$2 : items[i].$1,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              items[i].$3,
                              style: TextStyle(color: i == selected ? p.onAccent : p.muted, fontWeight: i == selected ? FontWeight.w700 : FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}


/// Coach, reviews, Wrapped and the rest, as a row of tiles on Insights.
class _Deeper extends StatelessWidget {
  const _Deeper({required this.hidden});
  final Set<String> hidden;

  @override
  Widget build(BuildContext context) {
    final list = deeperSpaces().where((s) => s.id == null || !hidden.contains(s.id)).toList();
    return SizedBox(
      height: 122,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) => SizedBox(
          width: 128,
          child: SpaceTile(space: list[i], height: 92, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => list[i].page()))),
        ),
      ),
    );
  }
}

class _LogChoice extends StatelessWidget {
  const _LogChoice(this.emoji, this.label, this.value);
  final String emoji;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Material(
      color: p.surface2,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.pop(context, value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: [
            Text(emoji, style: const TextStyle(fontSize: 24)),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 15))),
          ]),
        ),
      ),
    );
  }
}
