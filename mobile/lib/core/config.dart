/// Build-time settings, passed with --dart-define (see mobile/README.md).
class Config {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Runs the app on built-in sample data with no backend (screenshots, UI work).
  static const demo = bool.fromEnvironment('DEMO');

  /// Same switch as NEXT_PUBLIC_GOOGLE_AUTH on the web app.
  static const googleAuth = bool.fromEnvironment('GOOGLE_AUTH', defaultValue: true);

  /// Where Google sends the user back to. Must be listed in Supabase under
  /// Authentication > URL Configuration > Redirect URLs.
  static const authRedirect = 'com.selfstacker.app://login-callback';

  static bool get hasBackend => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
