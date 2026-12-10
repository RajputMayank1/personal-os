import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';

/// The few things that need the website's server: whether you have Pro, the
/// AI helpers, the barcode lookup and streak freezes (/api/app/ACTION).
/// Each answer is {ok: true, …} or {ok: false, error: "…"}.
class Server {
  Server._();

  /// Demo builds answer from here, so every screen can be shown without a backend.
  static Future<Map<String, dynamic>> Function(String action, Map<String, dynamic> body)? demo;

  static Future<Map<String, dynamic>> call(String action, [Map<String, dynamic> body = const {}]) async {
    if (Config.demo || !Config.hasBackend) {
      final d = demo;
      return d == null ? {'ok': false, 'error': 'Not available in the demo'} : await d(action, body);
    }
    final jwt = Supabase.instance.client.auth.currentSession?.accessToken;
    if (jwt == null) return {'ok': false, 'error': 'Sign in first'};
    try {
      final res = await http
          .post(
            Uri.parse('${Config.siteUrl}/api/app/$action'),
            headers: {'Authorization': 'Bearer $jwt', 'Content-Type': 'application/json', 'x-selfstacker-app': '1'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 60));
      final out = jsonDecode(res.body);
      if (out is Map<String, dynamic>) return out;
    } catch (_) {}
    return {'ok': false, 'error': "Couldn't reach SelfStacker. Check your connection and try again."};
  }
}

/// Whether this account has Pro, and whether the server has AI switched on.
/// Loaded when the app opens; Pro screens and locks listen to it.
class Pro {
  Pro._();
  static final state = ValueNotifier<({bool pro, bool ai, bool gating, String source})>((pro: true, ai: false, gating: false, source: 'open'));
  static bool get pro => state.value.pro;
  static bool get ai => state.value.ai;

  static Future<void> refresh() async {
    final r = await Server.call('me');
    if (r['ok'] != true) return; // offline: keep what we had
    state.value = (pro: r['pro'] == true, ai: r['ai'] == true, gating: r['gating'] == true, source: '${r['source'] ?? ''}');
  }
}
