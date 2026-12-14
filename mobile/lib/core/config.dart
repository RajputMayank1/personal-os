/// Build-time settings, passed with --dart-define (see mobile/README.md).
class Config {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Runs the app on built-in sample data with no backend (screenshots, UI work).
  static const demo = bool.fromEnvironment('DEMO');

  /// Demo builds only: open straight into the app (CI uses it to launch-test the home screen).
  static const demoSignedIn = bool.fromEnvironment('DEMO_SIGNED_IN');

  /// Same switch as NEXT_PUBLIC_GOOGLE_AUTH on the web app.
  static const googleAuth = bool.fromEnvironment('GOOGLE_AUTH', defaultValue: true);

  /// Where Google sends the user back to. Must be listed in Supabase under
  /// Authentication > URL Configuration > Redirect URLs.
  static const authRedirect = 'com.selfstacker.app://login-callback';

  /// The website, for Play purchase checks (/api/play/verify) and account pages.
  static const siteUrl = String.fromEnvironment('SITE_URL', defaultValue: 'https://selfstacker.com');

  /// The Pro subscription in Play Console, with base plans "monthly" and "yearly".
  static const playProduct = String.fromEnvironment('PLAY_PRO_PRODUCT', defaultValue: 'selfstacker_pro');

  static bool get hasBackend => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
