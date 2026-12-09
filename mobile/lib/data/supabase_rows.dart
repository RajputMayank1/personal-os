import 'package:supabase_flutter/supabase_flutter.dart';

import 'api.dart';

class SupabaseRows implements Rows {
  SupabaseClient get _db => Supabase.instance.client;
  String get _uid => _db.auth.currentUser!.id;

  /// Tables keyed by something other than id that still carry user_id.
  PostgrestFilterBuilder<T> _match<T>(PostgrestFilterBuilder<T> q, Map<String, Object?> m) {
    var out = q.eq('user_id', _uid);
    m.forEach((k, v) => out = v == null ? out.isFilter(k, null) : out.eq(k, v));
    return out;
  }

  @override
  Future<List<Map<String, dynamic>>> list(String table, {Map<String, Object?> eq = const {}, String? order, bool ascending = true, int? limit, String? gteColumn, String? gteValue}) async {
    var q = _match(_db.from(table).select(), eq);
    if (gteColumn != null && gteValue != null) q = q.gte(gteColumn, gteValue);
    PostgrestTransformBuilder<List<Map<String, dynamic>>> t = q;
    if (order != null) t = t.order(order, ascending: ascending);
    if (limit != null) t = t.limit(limit);
    return await t;
  }

  @override
  Future<Map<String, dynamic>> insert(String table, Map<String, dynamic> row) async =>
      await _db.from(table).insert({...row, 'user_id': _uid}).select().single();

  @override
  Future<void> update(String table, Map<String, Object?> match, Map<String, dynamic> values) async {
    await _match(_db.from(table).update(values), match);
  }

  @override
  Future<void> delete(String table, Map<String, Object?> match) async {
    await _match(_db.from(table).delete(), match);
  }

  @override
  Future<dynamic> rpc(String fn, [Map<String, dynamic>? params]) => _db.rpc(fn, params: params);
}
