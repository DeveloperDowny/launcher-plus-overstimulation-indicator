// The website's API, as the phone uses it. Every row is written through POST /api/sync, whose ids make sending twice harmless.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'js.dart';
import 'store.dart';

const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'https://overstimulation-launcher.vercel.app');

class ApiError implements Exception {
  final int status;
  final String code, message;
  const ApiError(this.status, this.code, this.message);
  bool get signedOut => status == 401 && code == 'sign_in';
  @override
  String toString() => message;
}

String newUuid() { // version 4
  final r = Random.secure(), b = List.generate(16, (_) => r.nextInt(256));
  b[6] = b[6] & 0x0f | 0x40;
  b[8] = b[8] & 0x3f | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

class Backend {
  final Store store;
  final http.Client client;
  final String base;
  Backend(this.store, this.client, {this.base = apiBase});

  Future<Json> _call(String path, {Object? body, String? user}) async {
    final uri = Uri.parse('$base/api/$path'), token = user == null ? null : store.get('token_$user');
    final headers = {'Authorization': ?(token == null ? null : 'Bearer $token'), 'X-Tester': ?user, 'Content-Type': ?(body == null ? null : 'application/json')};
    final r = await (body == null ? client.get(uri, headers: headers) : client.post(uri, headers: headers, body: jsonEncode(body))).timeout(const Duration(seconds: 20));
    Json j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes)) as Json;
    } catch (_) { // not our server: a Wi-Fi sign-in page, for example
      throw ApiError(r.statusCode == 200 ? 502 : r.statusCode, 'not_json', 'The server gave an unexpected answer (HTTP ${r.statusCode}).');
    }
    if (r.statusCode == 200) return j;
    throw ApiError(r.statusCode, '${j['error']}', '${j['message'] ?? 'The server answered with an error (HTTP ${r.statusCode}).'}');
  }

  // ---------- signing in ----------
  Future<bool> hasPin(String user) async => (await _call('auth/status?user=$user'))['pinSet'] as bool;
  Future<void> signIn(String user, String pin, {required bool create}) async {
    final r = await _call('auth/login', body: {'user': user, 'pin': pin, 'create': create, 'client': 'android'});
    store.set('token_$user', r['token']);
  }

  Future<void> signOut(String user) async {
    try {
      await _call('auth/logout', body: const {}, user: user);
    } catch (_) {/* offline: the token is forgotten here anyway */}
    store.del('token_$user');
  }

  // ---------- sending ----------
  Future<String?>? _flushing;

  /// Sends the queue, oldest first. Returns a message if the server refused rows. Throws when offline: the queue stays as it is.
  Future<String?> flush(String user) => _flushing ??= _flush(user).whenComplete(() => _flushing = null);
  Future<String?> _flush(String user) async {
    String? problem;
    for (;;) {
      final items = await store.queued(user); // read again: rows may have been added while we waited
      if (items.isEmpty) return problem;
      final r = await _call('sync', user: user, body: {'items': [for (final x in items) {'id': x.id, 'table': x.table, 'row': x.row}]});
      final results = (r['results'] as List).cast<Json>();
      if (results.isEmpty) return problem;
      await store.confirmed([for (final x in results) x['id'] as String],
          notKept: {for (final x in results) if (x['status'] == 'conflict' || x['status'] == 'rejected') x['id'] as String});
      final bad = [for (final x in results) if (x['status'] == 'rejected') x];
      if (bad.isNotEmpty) problem = 'The server rejected ${bad.length} record${bad.length > 1 ? 's' : ''}; dropped. (${bad.first['message']})';
    }
  }

  // ---------- reading ----------
  static const historyDays = 60, _overlap = 50; // ids can appear slightly out of order, so the last few are read again

  /// Brings the phone's copy of the tester's events up to date.
  Future<void> pull(String user) async {
    final last = await store.lastServerId(user);
    var after = max(0, last - _overlap);
    final since = last > 0 ? '' : '&since=${iso(DateTime.now().millisecondsSinceEpoch - historyDays * dayMs)}';
    for (;;) {
      final r = await _call('events?after=$after$since', user: user), rows = (r['rows'] as List).cast<Json>();
      if (rows.isNotEmpty) await store.merge(user, rows);
      if (r['more'] != true) return;
      after = rows.last['id'];
    }
  }

  /// The newest app list, or null. Kept for the next offline start.
  Future<String?> fetchInventory() async {
    final r = await client.get(Uri.parse('$base/inventory.json')).timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) return null;
    final text = utf8.decode(r.bodyBytes), j = jsonDecode(text);
    return j is Map && j['apps'] is Map && j['activities'] is Map && j['android'] is Map ? text : null;
  }
}
