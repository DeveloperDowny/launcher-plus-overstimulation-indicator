// Offline behaviour: what is tapped is kept, sent once and in order, and the app starts without a connection.
// With API_BASE set (web/tests/local-db.sh + next start) the same steps run against the real backend.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:overstimulation_launcher/app_model.dart';
import 'package:overstimulation_launcher/backend.dart';
import 'package:overstimulation_launcher/js.dart';
import 'package:overstimulation_launcher/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final realBase = Platform.environment['API_BASE'];

/// The backend's behaviour in memory.
class FakeServer {
  final events = <Json>[], feedback = <Json>[], analyses = <Json>[];
  final tokens = <String>{};
  String? pin;
  Future<http.Response> handle(http.Request r) async {
    http.Response json(Object? b, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(b)), status);
    final path = r.url.path, q = r.url.queryParameters;
    if (path == '/inventory.json') return http.Response('', 404);
    if (path == '/api/auth/status') return json({'pinSet': pin != null});
    if (path == '/api/auth/login') {
      final b = jsonDecode(r.body);
      if (b['create'] == true) pin = b['pin'];
      if (b['pin'] != pin) return json({'error': 'wrong_pin', 'message': 'Wrong PIN.'}, 401);
      final token = 'token-${tokens.length}';
      tokens.add(token);
      return json({'user': b['user'], 'token': token});
    }
    if (!tokens.contains(r.headers['Authorization']?.replaceFirst('Bearer ', ''))) return json({'error': 'sign_in', 'message': 'Sign in.'}, 401);
    if (path == '/api/events') {
      final after = int.parse(q['after']!);
      return json({'rows': [for (final e in events) if (e['id'] > after) e], 'more': false});
    }
    if (path == '/api/sync') {
      return json({'results': [
        for (final x in jsonDecode(r.body)['items'] as List)
          () {
            final row = {...x['row'] as Json, 'client_id': x['id']}, table = x['table'] == 'events' ? events : x['table'] == 'feedback' ? feedback : analyses;
            if (table.any((e) => e['client_id'] == x['id'])) return {'id': x['id'], 'status': 'duplicate'};
            if (row['session_key'] != null && events.any((e) => e['session_key'] == row['session_key'])) return {'id': x['id'], 'status': 'conflict'};
            table.add({...row, 'id': events.length + 1});
            return {'id': x['id'], 'status': 'ok'};
          }()
      ]});
    }
    return json({'ok': true});
  }
}

class FakeOpener implements Opener {
  final opened = <String>[];
  @override
  Future<bool> open({required String url, required List<String> packages, String? intent, required bool useLink}) async {
    opened.add('${packages.firstOrNull ?? intent ?? '-'} $url${useLink ? ' (link)' : ''}');
    return true;
  }
}

/// The network of one phone: can be off, or lose the answers.
class Network extends http.BaseClient {
  final http.Client inner;
  bool off = false, loseReplies = false;
  int calls = 0;
  Network(this.inner);
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    calls++;
    if (off) throw const SocketException('no network');
    final r = await inner.send(request);
    if (loseReplies) throw const SocketException('reply lost');
    return r;
  }
}

class Phone {
  final Network net;
  final Store store;
  final opener = FakeOpener();
  late AppModel model;
  Phone(this.net, this.store) {
    start();
  }
  void start() => model = AppModel(store, Backend(store, net, base: realBase ?? 'http://server'), opener, clock: () => DateTime.now().millisecondsSinceEpoch + skew);
  int skew = 0;
  Future<void> idle() async { // until everything started by the last tap is done
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await model.refresh(pull: false);
    }
  }

  Future<List<Json>> local() => store.since(user, 0);
}

final user = realBase == null ? 'tester09' : 'tester${'${Random().nextInt(6) + 1}'.padLeft(2, '0')}';
String pin = '24681012';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null; // flutter test blocks the network otherwise
  sqfliteFfiInit();
  late FakeServer server;
  Future<Phone> phone() async {
    final dir = Directory.systemTemp.createTempSync('osl');
    addTearDown(() => dir.deleteSync(recursive: true));
    return Phone(Network(realBase == null ? MockClient(server.handle) : http.Client()), await Store.open(databaseFactoryFfi, '${dir.path}/t.db'));
  }

  Future<void> signIn(Phone p) async {
    await p.model.boot();
    expect(p.model.phase, Phase.signedOut);
    await p.model.backend.signIn(user, pin, create: !await p.model.backend.hasPin(user));
    await p.model.signedIn(user);
    await p.idle();
    expect(p.model.phase, Phase.ready);
  }

  Future<List<Json>> stored(Phone p) async { // what the server has, read by a new sign-in's eyes
    final r = await http.Client().get(Uri.parse('$realBase/api/events?after=0'), headers: {'Authorization': 'Bearer ${p.store.get('token_$user')}'});
    return (jsonDecode(r.body)['rows'] as List).cast<Json>();
  }

  Future<List<Json>> onServer(Phone p) async => realBase == null ? server.events : await stored(p);
  setUp(() => server = FakeServer());

  test('offline taps are kept, sent in order, once', () async {
    final p = await phone();
    await signIn(p);
    final before = (await onServer(p)).length;
    p.net.off = true;
    final e = p.model.engine!;
    e.tapContext('caffeine');
    e.tapContext('alone');
    e.takeBreak();
    e.sendText('written offline');
    p.model.saveAnalysis({'day': '2020-01-01', 'version': '4'});
    await p.idle();
    expect(p.model.offline, true);
    expect(p.model.waiting, 5);
    expect((await onServer(p)).length, before);
    expect((await p.local()).length, before + 3, reason: 'the day report sees them while offline');

    // the app is closed and opened again, still offline
    p.model.dispose();
    p.start();
    await p.model.boot();
    expect(p.model.phase, Phase.ready);
    expect(p.model.engine!.view().onBreak, true, reason: 'the level is rebuilt from the phone');
    await p.idle();
    expect(p.model.waiting, 5);

    // the first answers get lost: the rows are stored, but the phone doesn't know
    p.net
      ..off = false
      ..loseReplies = true;
    await p.model.refresh();
    expect(await p.store.queueLength(user), 5);
    p.net.loseReplies = false;
    p.model.connectionBack();
    await p.idle();
    expect(await p.store.queueLength(user), 0);
    expect(p.model.waiting, 0);
    final rows = (await onServer(p)).sublist(before);
    expect([for (final r in rows) r['tag'] ?? r['event']], ['caffeine', 'alone', 'break']);
    expect((await p.local()).map((r) => r['id']), everyElement(isNotNull), reason: "the server's copy replaced the phone's");
    p.model.dispose();
  });

  test('a launch opens the app, and coming back closes it, also after the system closed the launcher', () async {
    final p = await phone();
    await signIn(p);
    final e = p.model.engine!;
    p.model.engine!.skipMorning();
    e.openApp('spotify', 'nature_sounds');
    if (e.extraCard != null) e.continueHeld(); // the first launch of the day is held
    expect(p.opener.opened.last, 'com.spotify.music https://open.spotify.com/search/nature%20sounds (link)');
    p.model.leave();
    await p.idle();
    p.net.off = true;
    p.model.dispose(); // killed in the background
    p.skew = 6 * minMs;
    p.start();
    await p.model.boot();
    await p.idle();
    final last = (await p.local()).last;
    expect([last['event'], last['ended_by'], last['session_minutes']], ['session_end', 'return', 6]);
    p.model.engine!.openApp('walk', p.model.inventory.apps['walk']!.defaultMode);
    expect(p.opener.opened.length, greaterThan(0));
    expect(p.opener.opened.last, contains('spotify'), reason: 'a log-only launch opens nothing');
    p.net.off = false;
    await p.model.refresh();
    p.model.dispose();
  });

  test('two phones: the newer state wins, and a session is closed once', () async {
    final a = await phone(), b = await phone();
    await signIn(a);
    await signIn(b);
    if (a.model.engine!.view().onBreak) a.model.engine!.takeBreak();
    a.skew = b.skew = 10 * minMs;
    a.model.engine!.openApp('gym', a.model.inventory.apps['gym']!.defaultMode, seen: ['morning_roulette']);
    await a.idle();
    await b.model.refresh();
    expect(b.model.engine!.s.session?.app, 'gym');
    a.net.off = b.net.off = true; // both act while offline: each closes the same session
    a.skew = b.skew = 12 * minMs;
    a.model.engine!.takeBreak();
    b.skew += 1000;
    b.model.engine!.takeBreak();
    await a.idle();
    await b.idle();
    a.net.off = b.net.off = false;
    await a.model.refresh();
    await b.model.refresh();
    await a.model.refresh();
    final key = a.model.engine!.s.lastClosedSessionKey;
    for (final p in [a, b]) {
      expect((await p.local()).where((r) => r['session_key'] == key).length, 1);
      expect(await p.store.queueLength(user), 0);
    }
    expect((await a.local()).map((r) => r['id']), (await b.local()).map((r) => r['id']));
    a.model.dispose();
    b.model.dispose();
  });

  test('signed out by a PIN reset: nothing is lost', () async {
    final p = await phone();
    await signIn(p);
    p.model.engine!.tapContext('stress');
    p.store.set('token_$user', 'no longer valid');
    await p.idle();
    expect(p.model.phase, Phase.signedOut);
    expect(p.model.user, user);
    await p.model.backend.signIn(user, pin, create: false);
    await p.model.signedIn(user);
    await p.idle();
    expect((await onServer(p)).last['tag'], 'stress');

    // switching the ID removes the history from the phone, but not what wasn't sent
    p.net.off = true;
    p.model.engine!.tapContext('outside');
    await p.idle();
    await p.model.switchId();
    expect((await p.local()).map((r) => r['tag']), ['outside']);
    p.net.off = false;
    await p.model.backend.signIn(user, pin, create: false);
    await p.model.signedIn(user);
    await p.idle();
    expect((await onServer(p)).last['tag'], 'outside');
    p.model.dispose();
  });

  test('a Wi-Fi sign-in page is treated as offline', () async {
    final p = Phone(Network(MockClient((_) async => http.Response('<html>Please sign in</html>', 200))), (await phone()).store);
    p.store
      ..set('user', user)
      ..set('token_$user', 't')
      ..set('loaded_$user', '1');
    await p.model.boot();
    p.model.engine!.tapContext('meal');
    await p.idle();
    expect([p.model.phase, p.model.waiting, p.model.offline], [Phase.ready, 1, true]);
    p.model.dispose();
  });
}
