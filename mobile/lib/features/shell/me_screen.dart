import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config.dart';
import '../../core/glass.dart';
import '../../core/home_widgets.dart';
import '../../core/nav.dart';
import '../../core/prefs.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../capture/capture_screen.dart';
import '../coach/coach_screen.dart';
import '../connections/connections_screen.dart';
import '../experiments/experiments_screen.dart';
import '../family/family_screen.dart';
import '../fitness/fitness_screen.dart';
import '../focus/focus_screen.dart';
import '../food/food_screen.dart';
import '../goals/goals_screen.dart';
import '../health/health_screen.dart';
import '../history/history_screen.dart';
import '../insights/insights_screen.dart';
import '../journal/journal_screen.dart';
import '../learn/learn_screen.dart';
import '../life/life_screen.dart';
import '../memories/jar_screen.dart';
import '../memories/letters_screen.dart';
import '../memories/selfie_screen.dart';
import '../memories/vault_screen.dart';
import '../memories/winddown_screen.dart';
import '../media/media_screen.dart';
import '../money/money_store.dart';
import '../money/plan_screen.dart';
import '../money/wealth_screen.dart';
import '../notes/notes_screen.dart';
import '../onboarding/focus_screen.dart';
import '../projects/projects_screen.dart';
import '../rewards/day_hero.dart';
import '../rewards/lantern_screen.dart';
import '../rewards/rewards_calc.dart';
import '../rewards/rewards_screen.dart';
import '../rewards/rewards_store.dart';
import '../review/review_screen.dart';
import '../settings/settings_screen.dart';
import '../share/share_screen.dart';
import '../share/wrapped_screen.dart';
import '../study/study_screen.dart';
import '../today/featured_spaces.dart';
import '../stuff/stuff_screen.dart';
import '../timelog/timelog_screen.dart';
import '../trackers/trackers_screen.dart';
import '../travel/travel_screen.dart';

/// One area: a tile in Spaces (Me) or in "Go deeper" (Insights).
class Space {
  const Space(this.id, this.emoji, this.title, this.sub, this.colors, this.page, {this.tab});
  final String? id; // module id, or null when it's always on
  final String emoji;
  final String title;
  final String sub;
  final List<Color> colors;
  final Widget Function() page;

  /// Lives in a tab (habits, money, tasks) rather than a page of its own.
  final String? tab;

  bool get shown => id == null || Prefs.shows(id!);

  /// Fitness and Study stand out wherever spaces are listed.
  bool get featured => tab == null && (title == 'Fitness' || title == 'Study');

  void open(BuildContext context) {
    if (tab != null) {
      tabRequest.value = tab;
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => page()));
  }
}

const _rose = [Color(0xFFE64980), Color(0xFFF783AC)];
const _green = [Color(0xFF2F9E44), Color(0xFF20C997)];
const _indigo = [Color(0xFF4C6EF5), Color(0xFF7048E8)];
const _amber = [Color(0xFFF08C00), Color(0xFFFFC078)];
const _teal = [Color(0xFF1098AD), Color(0xFF3BC9DB)];
const _violet = [Color(0xFF7048E8), Color(0xFFDA77F2)];
const _slate = [Color(0xFF495057), Color(0xFF868E96)];

/// Everything that isn't a daily tab, grouped. Areas switched off are left out.
List<(String, List<Space>)> spaces(MoneyStore money) => [
      ('Keep going', [
        Space(null, '💖', 'Motivation vault', 'Loved ones, voices, dreams', _rose, () => const VaultScreen()),
        Space(null, '🤳', 'Selfie journal', 'Morning and night, timelapse', _violet, () => const SelfieScreen()),
        Space(null, '💌', 'Future letters', 'Write to future you', _amber, () => const LettersScreen()),
        Space(null, '🫙', 'Gratitude jar', 'Shake out a good memory', _green, () => const JarScreen()),
        Space(null, '🛏️', 'Wind down', 'Plan, calm sound, lights off', _indigo, () => const WindDownScreen()),
      ]),
      ('Body and mind', [
        Space('health', '❤️', 'Health', 'Water, steps, sleep, weight', _rose, () => const HealthScreen()),
        Space('health', '🏋️', 'Fitness', 'Your workout plan', _amber, () => const FitnessScreen()),
        Space('food', '🥗', 'Food', 'Meals, caffeine, fasting', _green, () => const FoodScreen()),
        Space('focus', '🧠', 'Focus', 'Timer and deep work', _indigo, () => const FocusScreen()),
        Space('focus', '🧘', 'Time log', 'Meditation, reading, practice', _violet, () => const TimeLogScreen()),
        Space('journal', '📖', 'Journal', 'Wins and reflections', _violet, () => const JournalScreen()),
        Space('trackers', '📊', 'Trackers', 'Your own daily trackers', _teal, () => const TrackersScreen()),
        Space('health', '🔗', 'Connected apps', 'Strava and Fitbit', _slate, () => const ConnectionsScreen()),
      ]),
      ('Grow', [
        Space('study', '🎓', 'Study', 'Exams, chapters, sessions', _rose, () => const StudyScreen()),
        Space('learn', '📚', 'Learn', 'Books, courses, skills', _amber, () => const LearnScreen()),
        Space('goals', '🎯', 'Goals', 'Goals and key results', _amber, () => const GoalsScreen()),
        Space('projects', '🗂️', 'Projects', 'Bigger work, step by step', _indigo, () => const ProjectsScreen()),
        Space('notes', '📝', 'Notes', 'Notes and checklists', _amber, () => const NotesScreen()),
      ]),
      ('Money', [
        Space('money', '🔁', 'Bills', 'Bills and subscriptions', _rose, () => PlanScreen(currency: money.currency)),
        Space('money', '🏦', 'Net worth', 'Savings, debts, assets', _green, () => WealthScreen(currency: money.currency)),
      ]),
      ('Life', [
        Space('life', '🪪', 'Life admin', 'Renewals and people', _indigo, () => const LifeScreen()),
        Space('media', '🎬', 'Watchlist', 'Movies, shows, games', _violet, () => const MediaScreen()),
        Space('travel', '✈️', 'Travel', 'Trips and bucket list', _teal, () => const TravelScreen()),
        Space('stuff', '📦', 'Things', 'What you own, cost per use', _slate, () => const StuffScreen()),
        Space('family', '🏡', 'Family', 'Shared lists at home', _green, () => const FamilyScreen()),
      ]),
    ];

/// Every space you have switched on, for the home page: the Log sections
/// first, then your areas, then the always-on keepsakes.
List<Space> homeSpaces(MoneyStore money) {
  final groups = spaces(money);
  final keep = groups.first.$2;
  return [
    Space('habits', '✅', 'Habits', 'Streaks and ticks', _green, () => const SizedBox(), tab: 'habits'),
    Space('money', '💸', 'Money', 'Spending and budgets', _teal, () => const SizedBox(), tab: 'money'),
    Space(null, '☑️', 'Tasks', 'Today and upcoming', _indigo, () => const SizedBox(), tab: 'tasks'),
    // Fitness and Study first among your areas, so they're never folded away.
    for (final (_, list) in groups.skip(1)) ...list.where((s) => s.featured),
    for (final (_, list) in groups.skip(1)) ...list.where((s) => !s.featured),
    ...keep,
  ].where((s) => s.shown).toList();
}

/// The deeper looks at your data, on top of the Insights tab.
List<Space> deeperSpaces() => [
      Space(null, '🏆', 'Rewards', 'Level, badges, game', _amber, () => const RewardsScreen()),
      Space('insights', '🧭', 'Coach', 'Life score', _indigo, () => const CoachScreen()),
      Space('insights', '🗓️', 'Review', 'Week, month, year', _violet, () => const ReviewScreen()),
      Space(null, '✨', 'Wrapped', 'Your year story', _rose, () => const WrappedScreen()),
      Space(null, '📸', 'Share', 'Month card', _amber, () => const ShareScreen()),
      Space('insights', '🧪', 'Experiments', 'Test a change', _green, () => const ExperimentsScreen()),
      Space(null, '📅', 'History', 'Every day', _slate, () => const HistoryScreen()),
    ];

/// For demo builds that open an area by name (?open=Study).
Widget? pageByTitle(String title, MoneyStore money) {
  if (title == 'Insights') return const InsightsScreen();
  if (title == 'Lantern Lift') return const LanternScreen();
  final all = [for (final (_, s) in spaces(money)) ...s, ...deeperSpaces()];
  return all.where((s) => s.title == title).firstOrNull?.page();
}

/// The Me tab: you, your spaces, widgets and settings.
class MeScreen extends StatefulWidget {
  const MeScreen({super.key, required this.money, this.onSignOut});
  final MoneyStore money;
  final VoidCallback? onSignOut;

  @override
  State<MeScreen> createState() => _MeScreenState();
}

class _MeScreenState extends State<MeScreen> {
  String _name = '';
  bool _canPin = false;

  @override
  void initState() {
    super.initState();
    Api.instance.profile().then((p) {
      if (mounted) setState(() => _name = p.name);
    }).catchError((_) {});
    HomeWidgets.canPin().then((v) {
      if (mounted) setState(() => _canPin = v);
    });
  }

  void _open(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  /// Change the name the app calls you by (the same name on the website).
  Future<void> _rename() async {
    final c = TextEditingController(text: _name);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Your name'),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'What should we call you?'),
          onSubmitted: (t) => Navigator.pop(ctx, t),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save')),
        ],
      ),
    );
    c.dispose();
    final name = v?.trim();
    if (name == null || name == _name || !mounted) return;
    if (await attempt(context, () => Rows.instance.update('profiles', {}, {'display_name': name.isEmpty ? null : name}), done: 'Name saved')) {
      if (mounted) setState(() => _name = name);
    }
  }

  String get _email => Config.demo || !Config.hasBackend ? 'demo@selfstacker.com' : Supabase.instance.client.auth.currentUser?.email ?? '';

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: Prefs.hidden, builder: (context, hidden, _) => _build(context, hidden));

  Widget _build(BuildContext context, Set<String> hidden) {
    final p = context.pal;
    final groups = [
      for (final (title, list) in spaces(widget.money))
        if (list.any((s) => s.shown)) (title, list.where((s) => s.shown).toList()),
    ];
    final offList = [for (final m in modules) if (hidden.contains(m.$1)) m.$3.toLowerCase()];
    final off = offList.length;
    final initial = (_name.isNotEmpty ? _name : _email).characters.firstOrNull?.toUpperCase() ?? '🙂';
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 18),
        child: Row(children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [p.accent, p.accent2], begin: Alignment.topLeft, end: Alignment.bottomRight)),
            child: Text(initial, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: _rename,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: Text(_name.isEmpty ? 'Add your name' : _name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.scriptHeading(32, p.text))),
                  const SizedBox(width: 6),
                  Icon(Icons.edit_outlined, size: 16, color: p.muted, semanticLabel: 'Change your name'),
                ]),
              ),
              if (_email.isNotEmpty) Text(_email, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 13)),
            ]),
          ),
          IconButton.filledTonal(tooltip: 'Search and capture', onPressed: () => _open(const CaptureScreen()), icon: const Icon(Icons.search)),
          const SizedBox(width: 6),
          IconButton.filledTonal(tooltip: 'Settings', onPressed: () => _open(SettingsScreen(onSignOut: widget.onSignOut)), icon: const Icon(Icons.settings_outlined)),
        ]),
      ),
      ListenableBuilder(
        listenable: RewardsStore.instance,
        builder: (context, _) {
          final l = LevelInfo(RewardsStore.instance.xp);
          return GlassCard(
            onTap: () => _open(const RewardsScreen()),
            child: Row(children: [
              const GradientIcon('🏆', colors: _amber, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text('Level ${l.level} ', style: TextStyle(fontWeight: FontWeight.w700, color: p.text)),
                    Text(l.title, style: AppType.scriptHeading(19, p.accent2)),
                    const Spacer(),
                    Text('${l.xp} XP', style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                  ]),
                  const SizedBox(height: 6),
                  XpBar(l.progress, height: 6),
                ]),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right, color: p.muted),
            ]),
          );
        },
      ),
      const SizedBox(height: 18),
      _label(p, 'Your spaces'),
      const FeaturedSpaces(kicker: 'Featured'),
      const SizedBox(height: 14),
      for (final (title, list) in groups) ...[
        Padding(padding: const EdgeInsets.fromLTRB(4, 2, 4, 8), child: Text(title, style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 13))),
        _grid(list),
        const SizedBox(height: 14),
      ],
      GlassCard(
        onTap: _addSpaces,
        child: Row(children: [
          GradientIcon('＋', colors: [p.accent, p.accent2], size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(off == 0 ? 'Choose your spaces' : 'Add more spaces', style: TextStyle(fontWeight: FontWeight.w600, color: p.text)),
              Text(off == 0 ? 'Hide what you don\'t use to keep things simple' : '$off more to switch on: ${offList.take(3).join(', ')}${off > 3 ? '…' : ''}', style: TextStyle(color: p.muted, fontSize: 12)),
            ]),
          ),
          Icon(Icons.chevron_right, color: p.muted),
        ]),
      ),
      if (HomeWidgets.supported) ...[const SizedBox(height: 18), _label(p, 'On your home screen'), _widgetsCard(p)],
      const SizedBox(height: 18),
      GlassCard(
        onTap: () => _open(SettingsScreen(onSignOut: widget.onSignOut)),
        child: Row(children: [
          const GradientIcon('⚙️', colors: _slate, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Settings', style: TextStyle(fontWeight: FontWeight.w600, color: p.text)),
              Text('Profile, goals, reminders, privacy', style: TextStyle(color: p.muted, fontSize: 12)),
            ]),
          ),
          Icon(Icons.chevron_right, color: p.muted),
        ]),
      ),
    ]);
  }

  Widget _label(Palette p, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
        child: Text(text.toUpperCase(), style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
      );

  Widget _grid(List<Space> shown) => LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - 10) / 2;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (var i = 0; i < shown.length; i++)
            // An odd one out spans the row, so the grid never ends on a gap.
            SizedBox(width: shown.length.isOdd && i == shown.length - 1 ? c.maxWidth : w, child: SpaceTile(space: shown[i], onTap: () => _open(shown[i].page()))),
        ]);
      });

  Widget _widgetsCard(Palette p) => GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            _canPin ? 'See your day without opening the app.' : 'Long-press your home screen, tap Widgets and find SelfStacker.',
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
          const SizedBox(height: 6),
          for (final (name, emoji, title, blurb) in HomeWidgets.all)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Text(emoji, style: const TextStyle(fontSize: 22)),
              title: Text(title, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
              subtitle: Text(blurb, style: TextStyle(color: p.muted, fontSize: 12)),
              trailing: _canPin ? FilledButton.tonal(onPressed: () => HomeWidgets.pin(name), child: const Text('Add')) : null,
            ),
        ]),
      );

  Future<void> _addSpaces() => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => SpacesSheet(onRefocus: () {
          Navigator.pop(context);
          _open(FocusPickScreen(onDone: () => Navigator.pop(this.context)));
        }),
      );
}

/// Switch areas on and off, from Me.
class SpacesSheet extends StatelessWidget {
  const SpacesSheet({super.key, required this.onRefocus});
  final VoidCallback onRefocus;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.92,
      builder: (context, scroll) => ValueListenableBuilder(
        valueListenable: Prefs.hidden,
        builder: (context, hidden, _) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 0, 20, 32), children: [
          Text('Your spaces', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: p.text)),
          const SizedBox(height: 4),
          Text("Switch on what you want to track. Switching off keeps your data; it comes back when you switch it on.", style: TextStyle(color: p.muted, fontSize: 13)),
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: onRefocus, icon: const Icon(Icons.auto_awesome_outlined, size: 18), label: const Text('Pick my focus again'))),
          for (final (id, emoji, label, blurb) in modules)
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              secondary: Text(emoji, style: const TextStyle(fontSize: 22)),
              title: Text(label, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
              subtitle: Text(blurb, style: TextStyle(color: p.muted, fontSize: 12)),
              value: !hidden.contains(id),
              onChanged: (on) {
                final h = {...hidden};
                on ? h.remove(id) : h.add(id);
                attempt(context, () => Prefs.setHidden(h));
              },
            ),
        ]),
      ),
    );
  }
}

class SpaceTile extends StatelessWidget {
  const SpaceTile({super.key, required this.space, required this.onTap, this.height = 92});
  final Space space;
  final VoidCallback onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      borderColor: space.featured ? space.colors.first.withValues(alpha: 0.55) : null,
      child: SizedBox(
        height: height,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GradientIcon(space.emoji, colors: space.colors, size: 38),
            const Spacer(),
            if (space.featured) Text('★', style: TextStyle(color: space.colors.first, fontSize: 14)),
          ]),
          const Spacer(),
          Text(space.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: p.text, fontSize: 15)),
          Text(space.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 11.5)),
        ]),
      ),
    );
  }
}
