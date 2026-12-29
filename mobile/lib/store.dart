// Everything the phone keeps: the tester's events (sent or not), the queue of rows the server hasn't confirmed, and small settings.
import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'js.dart';

typedef QueueItem = ({String id, String table, Json row});

class Store {
  final Database db;
  final Map<String, String> _kv;
  Store._(this.db, this._kv);

  static Future<Store> open(DatabaseFactory factory, String path) async {
    final db = await factory.openDatabase(path, options: OpenDatabaseOptions(version: 1, onCreate: (db, _) async {
      await db.execute('create table kv (k text primary key, v text not null)');
      await db.execute('create table queue (seq integer primary key autoincrement, id text not null unique, user text not null, tbl text not null, body text not null)');
      // id is the server's row id, null until the row has come back from the server
      await db.execute('create table events (seq integer primary key autoincrement, id integer unique, client_id text unique, user text not null, ts integer not null, body text not null)');
      await db.execute('create index events_user_ts on events (user, ts)');
    }));
    return Store._(db, {for (final r in await db.query('kv')) r['k'] as String: r['v'] as String});
  }

  // ---------- settings: read from memory, written through ----------
  String? get(String key) => _kv[key];
  void set(String key, String value) {
    _kv[key] = value;
    db.insert('kv', {'k': key, 'v': value}, conflictAlgorithm: ConflictAlgorithm.replace).ignore();
  }

  void del(String key) {
    if (_kv.remove(key) != null) db.delete('kv', where: 'k = ?', whereArgs: [key]).ignore();
  }

  // ---------- the queue ----------
  /// One transaction: a row is never shown without being queued, or queued without being kept.
  Future<void> add(String user, String table, String id, Json row) => db.transaction((tx) async {
        final body = jsonEncode(row);
        await tx.insert('queue', {'id': id, 'user': user, 'tbl': table, 'body': body});
        if (table == 'events') await tx.insert('events', {'client_id': id, 'user': user, 'ts': parseTs(row['ts']), 'body': body});
      });

  Future<List<QueueItem>> queued(String user, {int limit = 50}) async => [
        for (final r in await db.query('queue', where: 'user = ?', whereArgs: [user], orderBy: 'seq', limit: limit))
          (id: r['id'] as String, table: r['tbl'] as String, row: jsonDecode(r['body'] as String) as Json)
      ];
  Future<int> queueLength(String user) async => (await db.rawQuery('select count(*) n from queue where user = ?', [user])).first['n'] as int;

  /// The server answered for these. A row it didn't keep (another device had closed that session, or bad data) goes here too.
  Future<void> confirmed(Iterable<String> ids, {required Set<String> notKept}) => db.transaction((tx) async {
        for (final id in ids) {
          await tx.delete('queue', where: 'id = ?', whereArgs: [id]);
          if (notKept.contains(id)) await tx.delete('events', where: 'client_id = ? and id is null', whereArgs: [id]);
        }
      });

  // ---------- events ----------
  /// Rows from the server replace the phone's own copies of them.
  Future<void> merge(String user, List<Json> rows) => db.transaction((tx) async {
        final batch = tx.batch();
        for (final r in rows) {
          batch.delete('events', where: 'id = ? or client_id = ?', whereArgs: [r['id'], r['client_id'] ?? '']);
          batch.insert('events', {'id': r['id'], 'client_id': r['client_id'], 'user': user, 'ts': parseTs(r['ts']), 'body': jsonEncode(r)});
        }
        await batch.commit(noResult: true);
      });

  Future<int> lastServerId(String user) async => (await db.rawQuery('select max(id) n from events where user = ?', [user])).first['n'] as int? ?? 0;
  Future<int?> firstTs(String user) async => (await db.rawQuery('select min(ts) n from events where user = ?', [user])).first['n'] as int?;

  /// Newest first. Rows still waiting are newer than sent ones with the same time.
  Future<List<Json>> newest(String user, {int limit = 100}) =>
      _bodies(db.query('events', columns: ['body'], where: 'user = ?', whereArgs: [user], orderBy: 'ts desc, id is null desc, id desc, seq desc', limit: limit));

  /// Oldest first, for the day report.
  Future<List<Json>> since(String user, int ts) =>
      _bodies(db.query('events', columns: ['body'], where: 'user = ? and ts >= ?', whereArgs: [user, ts], orderBy: 'ts, id is null, id, seq'));
  Future<List<Json>> _bodies(Future<List<Map<String, Object?>>> rows) async => [for (final r in await rows) jsonDecode(r['body'] as String) as Json];

  /// Signing out: the history leaves the phone; rows not sent yet stay and are sent when this ID signs in again.
  Future<void> forget(String user) => db.delete('events', where: 'user = ? and (client_id is null or client_id not in (select id from queue))', whereArgs: [user]);
}
