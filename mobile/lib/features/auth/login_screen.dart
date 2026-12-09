import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';

/// Same accounts as selfstacker.com (Supabase Auth): email and password,
/// an email sign-in link, or Google.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.onDemo});
  final VoidCallback? onDemo;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

enum _Mode { password, link }

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  _Mode _mode = _Mode.password;
  bool _creating = false;
  bool _busy = false;
  String? _error;
  String? _sent;

  GoTrueClient get _auth => Supabase.instance.client.auth;

  Future<void> _run(Future<void> Function() f) async {
    if (widget.onDemo != null) return widget.onDemo!();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f();
    } on AuthException catch (e) {
      setState(() => _error = e.message == 'Invalid login credentials'
          ? "Wrong email or password. If you joined with an email link or Google and haven't set a password yet, tap “Forgot password?”."
          : e.message);
    } catch (e) {
      setState(() => _error = "Couldn't reach SelfStacker. Check your connection and try again.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() => _run(() async {
        final email = _email.text.trim();
        if (email.isEmpty) throw const AuthException('Enter your email');
        if (_mode == _Mode.link) {
          await _auth.signInWithOtp(email: email, emailRedirectTo: Config.authRedirect);
          setState(() => _sent = 'We sent a sign-in link to $email. Open it on this phone.');
          return;
        }
        if (_password.text.length < 6) throw const AuthException('Passwords are at least 6 characters');
        if (_creating) {
          final r = await _auth.signUp(email: email, password: _password.text, emailRedirectTo: Config.authRedirect);
          if (r.session == null) setState(() => _sent = 'We sent a confirmation link to $email. Open it, then sign in with your password.');
        } else {
          await _auth.signInWithPassword(email: email, password: _password.text);
        }
      });

  Future<void> _forgot() => _run(() async {
        final email = _email.text.trim();
        if (email.isEmpty) throw const AuthException('Type your email above first.');
        // The link opens the website's Settings › Password, the same as on the web.
        await _auth.resetPasswordForEmail(email, redirectTo: 'https://selfstacker.com/auth/callback?next=%2Fsettings%23password');
        setState(() => _sent = "We sent a link to $email. Open it, and you'll be signed in and asked to choose a new password.");
      });

  Future<void> _google() => _run(() async {
        await _auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: Config.authRedirect,
          authScreenLaunchMode: LaunchMode.externalApplication,
          queryParams: {'prompt': 'select_account'},
        );
      });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Aurora(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Center(
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), gradient: LinearGradient(colors: [p.accent, p.accent2], begin: Alignment.topLeft, end: Alignment.bottomRight)),
                      child: const Icon(Icons.layers_rounded, color: Colors.white, size: 34),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('SelfStacker', textAlign: TextAlign.center, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: p.text)),
                  const SizedBox(height: 4),
                  Text('Your day in about a minute.', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                  const SizedBox(height: 24),
                  if (_sent != null)
                    GlassCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Check your email', style: TextStyle(fontWeight: FontWeight.w600, color: p.text)),
                        const SizedBox(height: 4),
                        Text(_sent!, style: TextStyle(color: p.muted)),
                        TextButton(onPressed: () => setState(() => _sent = null), child: const Text('Back')),
                      ]),
                    )
                  else
                    GlassCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (Config.googleAuth) ...[
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _google,
                            icon: const Text('G', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: Color(0xFF4285F4))),
                            label: const Text('Continue with Google'),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: Row(children: [
                              Expanded(child: Divider(color: p.border)),
                              Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text('or', style: TextStyle(color: p.muted, fontSize: 12))),
                              Expanded(child: Divider(color: p.border)),
                            ]),
                          ),
                        ],
                        SegmentedButton<_Mode>(
                          segments: const [ButtonSegment(value: _Mode.password, label: Text('Password')), ButtonSegment(value: _Mode.link, label: Text('Email link'))],
                          selected: {_mode},
                          onSelectionChanged: (s) => setState(() => _mode = s.first),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          decoration: const InputDecoration(labelText: 'Email'),
                        ),
                        if (_mode == _Mode.password) ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: _password,
                            obscureText: true,
                            autofillHints: [_creating ? AutofillHints.newPassword : AutofillHints.password],
                            decoration: const InputDecoration(labelText: 'Password'),
                            onSubmitted: (_) => _submit(),
                          ),
                        ],
                        if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: TextStyle(color: p.bad, fontSize: 13))),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: Text(_busy ? 'Please wait…' : _mode == _Mode.link ? 'Email me a sign-in link' : _creating ? 'Create account' : 'Sign in'),
                        ),
                        if (_mode == _Mode.password)
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            TextButton(onPressed: () => setState(() => _creating = !_creating), child: Text(_creating ? 'I have an account' : 'Create an account')),
                            TextButton(onPressed: _busy ? null : _forgot, child: const Text('Forgot password?')),
                          ]),
                      ]),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
