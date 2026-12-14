import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config.dart';
import 'core/glass.dart';
import 'core/server.dart';
import 'core/theme.dart';
import 'data/api.dart';
import 'data/demo_api.dart';
import 'data/demo_rows.dart';
import 'data/demo_server.dart';
import 'data/supabase_api.dart';
import 'data/supabase_rows.dart';
import 'features/auth/login_screen.dart';
import 'features/pin/pin_lock.dart';
import 'features/shell/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The bundled fonts' licences, for the licences page.
  LicenseRegistry.addLicense(() async* {
    for (final (pkg, file) in [('Dancing Script', 'OFL-DancingScript.txt'), ('Fraunces', 'OFL-Fraunces.txt')]) {
      yield LicenseEntryWithLineBreaks([pkg], await rootBundle.loadString('assets/fonts/$file'));
    }
  });
  if (!Config.demo && Config.hasBackend) {
    await Supabase.initialize(url: Config.supabaseUrl, publishableKey: Config.supabaseAnonKey);
    Api.instance = SupabaseApi();
    Rows.instance = SupabaseRows();
  } else {
    Api.instance = DemoApi();
    Rows.instance = DemoRows();
    Server.demo = demoServer;
  }
  runApp(const SelfStackerApp());
}

class SelfStackerApp extends StatefulWidget {
  const SelfStackerApp({super.key});
  @override
  State<SelfStackerApp> createState() => _SelfStackerAppState();
}

class _SelfStackerAppState extends State<SelfStackerApp> {
  final _themeMode = ValueNotifier(ThemeMode.system);
  StreamSubscription<AuthState>? _sub;
  bool _signedIn = false;
  bool _demoIn = Config.demo && Config.demoSignedIn;

  bool get _live => !Config.demo && Config.hasBackend;

  @override
  void initState() {
    super.initState();
    if (_live) {
      final auth = Supabase.instance.client.auth;
      _signedIn = auth.currentSession != null;
      // Sign-in errors are shown by the login screen; don't let them end this listener.
      _sub = auth.onAuthStateChange.listen((s) => setState(() => _signedIn = s.session != null), onError: (_) {});
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: _themeMode,
        builder: (context, mode, _) => MaterialApp(
          title: 'SelfStacker',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: mode,
          home: _home(),
          // Above the navigator, so the lock covers every open page.
          builder: (context, child) => _inApp ? PinGate(key: ValueKey(_lockKey), onSignOut: _signOut, child: child!) : child!,
        ),
      );

  bool get _inApp => _live ? _signedIn : _demoIn;
  int get _lockKey => _live ? Supabase.instance.client.auth.currentUser.hashCode : 0;

  void _signOut() {
    if (_live) {
      Supabase.instance.client.auth.signOut();
    } else {
      setState(() => _demoIn = false);
    }
  }

  Widget _home() {
    if (!_live) {
      // Demo mode, or a build without backend settings: sample data only.
      if (!_demoIn && !Config.demo) return const _MissingConfig();
      if (!_demoIn) return LoginScreen(onDemo: () => setState(() => _demoIn = true));
      return HomeShell(themeMode: _themeMode, onSignOut: () => setState(() => _demoIn = false));
    }
    if (!_signedIn) return const LoginScreen();
    return HomeShell(themeMode: _themeMode, onSignOut: () => Supabase.instance.client.auth.signOut());
  }
}

class _MissingConfig extends StatelessWidget {
  const _MissingConfig();
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Aurora(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: GlassCard(
                child: Text(
                  'This build has no backend settings. Run with --dart-define=SUPABASE_URL=… --dart-define=SUPABASE_ANON_KEY=…, or --dart-define=DEMO=true for sample data. See mobile/README.md.',
                  style: TextStyle(color: context.pal.text),
                ),
              ),
            ),
          ),
        ),
      );
}
