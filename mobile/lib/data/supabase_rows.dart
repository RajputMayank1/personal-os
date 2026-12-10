import 'package:supabase_flutter/supabase_flutter.dart';

import 'api.dart';

class SupabaseRows implements Rows {
  SupabaseClient get _db => Supabase.instance.client;
  String get _uid => _db.auth.currentUser!.id;

  @override
  String get uid => _uid;

  /// Shared household tables: row-level security limits them to your
  /// household, and they have no user_id of their own to filter on.
  static const _shared = {'households', 'household_members', 'household_items'};

  PostgrestFilterBuilder<T> _match<T>(String table, PostgrestFilterBuilder<T> q, Map<String, Object?> m) {
    var out = _shared.contains(table) ? q : q.eq('user_id', _uid);
    m.forEach((k, v) => out = v == null ? out.isFilter(k, null) : out.eq(k, v));
    return out;
  }

  @override
  Future<List<Map<String, dynamic>>> list(String table, {Map<String, Object?> eq = const {}, String? order, bool ascending = true, int? limit, int offset = 0, String? gteColumn, String? gteValue}) async {
    var q = _match(table, _db.from(table).select(), eq);
    if (gteColumn != null && gteValue != null) q = q.gte(gteColumn, gteValue);
    PostgrestTransformBuilder<List<Map<String, dynamic>>> t = q;
    if (order != null) t = t.order(order, ascending: ascending);
    if (limit != null) t = offset > 0 ? t.range(offset, offset + limit - 1) : t.limit(limit);
    return await t;
  }

  @override
  Future<List<Map<String, dynamic>>> search(String table, List<String> columns, String q, {int limit = 6, String? order, bool ascending = false, Map<String, Object?> eq = const {}}) async {
    final like = '%$q%';
    var f = _match(table, _db.from(table).select(), eq).or(columns.map((c) => '$c.ilike.$like').join(','));
    PostgrestTransformBuilder<List<Map<String, dynamic>>> t = f;
    if (order != null) t = t.order(order, ascending: ascending);
    return await t.limit(limit);
  }

  @override
  Future<int> addMissing(String table, List<Map<String, dynamic>> rows, {String onConflict = 'id'}) async {
    final clean = [for (final r in rows) {...r, 'user_id': _uid}];
    final out = await _db.from(table).upsert(clean, onConflict: onConflict, ignoreDuplicates: true).select('user_id');
    return out.length;
  }

  @override
  Future<Map<String, dynamic>> insert(String table, Map<String, dynamic> row) async =>
      await _db.from(table).insert(_shared.contains(table) ? row : {...row, 'user_id': _uid}).select().single();

  @override
  Future<void> update(String table, Map<String, Object?> match, Map<String, dynamic> values) async {
    await _match(table, _db.from(table).update(values), match);
  }

  @override
  Future<void> delete(String table, Map<String, Object?> match) async {
    await _match(table, _db.from(table).delete(), match);
  }

  @override
  Future<dynamic> rpc(String fn, [Map<String, dynamic>? params]) => _db.rpc(fn, params: params);
}
