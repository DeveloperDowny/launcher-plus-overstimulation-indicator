// The Dart rules must do exactly what the website's do, over about 2,000 recorded taps.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:overstimulation_launcher/engine.dart';
import 'package:overstimulation_launcher/js.dart';

import 'golden.dart';

const uid = 'tester09';
Future<void> settle() async {
  for (var i = 0; i < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class World implements Env {
  int t, nextId = 1, ids = 0;
  final store = {'deviceId': 'device-A'};
  final server = <Json>[];
  var rows = <Json>[], feedback = <Json>[], effects = <List<String>>[], randoms = <num>[];
  var timers = <void Function()>[];
  World(this.t);

  void clear() {
    rows = [];
    feedback = [];
    effects = [];
    randoms = [];
  }

  bool insert(Json row) {
    if (row['event'] == 'session_end' && server.any((r) => r['event'] == 'session_end' && r['session_key'] == row['session_key'])) return false;
    server.add({...row, 'id': nextId++});
    return true;
  }

  LauncherState derive(Engine e) {
    final all = [...server]..sort((a, b) {
        final c = parseTs(b['ts']).compareTo(parseTs(a['ts']));
        return c != 0 ? c : (b['id'] as int) - (a['id'] as int);
      });
    return e.deriveState(all.take(100).toList(), t, all.isEmpty ? null : parseTs(all.last['ts']));
  }

  Engine boot() {
    final e = Engine(this, uid)..setInventory(goldenInventory);
    return e..start(derive(e));
  }

  @override
  int now() => t;
  @override
  double random() => randoms.removeAt(0).toDouble();
  @override
  String newId() => 'id-${++ids}';
  @override
  String? get(String key) => store[key];
  @override
  void set(String key, String value) => store[key] = value;
  @override
  void del(String key) => store.remove(key);
  @override
  void post(String table, Json row) {
    final r = plain(row) as Json;
    if (table != 'events') {
      feedback.add(r);
    } else if (insert(r)) {
      rows.add(r);
    }
  }

  @override
  void openUrl(String url, [String? app, String? activity]) {
    if (url.isNotEmpty) effects.add(['open', url]);
  }

  @override
  Future<void> copy(String text) async => effects.add(['copy', text]);
  @override
  void later(void Function() fn, int ms) => timers.add(fn);
  @override
  void toast(String message) => effects.add(['toast', message]);
}

void act(Engine e, World w, List d) {
  final card = d[0] == 'prompt' ? FeelCard.prompt : FeelCard.self;
  switch (d[0]) {
    case 'launch': e.openApp(d[1], d[2]);
    case 'leave': e.leave();
    case 'return':
      e.comeBack();
      e.adopt(w.derive(e));
    case 'break': e.takeBreak();
    case 'feel' || 'prompt':
      e.cancelFeel();
      e.submitFeel(card, d[1]);
    case 'feelYes': e.confirmFeel();
    case 'feelNo': e.cancelFeel();
    case 'promptSkip': e.skipPrompt();
    case 'ctx': e.tapContext(d[1]);
    case 'morning': e.answerMorning(d[1], d[2]);
    case 'morningSkip': e.skipMorning();
    case 'sess': e.answerSession(d[1] == 'all' ? null : int.parse(d[1]));
    case 'sessDismiss': e.dismissSession();
    case 'extraGo': e.continueHeld();
    case 'extraOpen': e.extraStep('opens');
    case 'extraRoulette': e.extraStep('roulette');
    case 'extraDone': e.closeExtraCard();
    case 'roulette': e.tapRoulette();
    case 'acc': e.sendAccuracy(d[1]);
    case 'text': e.sendText(d[1]);
    case 'tick': e.render();
    case 'remote': for (final r in d[1] as List) {
        w.insert(r as Json);
      }
    default: fail('unknown step $d');
  }
}

Json? stepView(Step? s) => s == null ? null : {'label': s.label, 'primary': s.primary};
Json snapshot(Engine e, World w) {
  e.render();
  final v = e.view(), p = e.pendingSession, f = e.pendingFeel, l = e.lastFeel, x = v.extra;
  return {
    'S': e.s, 'pendingSession': p == null ? null : {'snap': p.snap, 'gap': p.gap}, 'extraCard': e.extraCard, 'promptQueued': e.promptQueued, 'promptShown': e.promptShown,
    'pendingFeel': f == null ? null : {'v': f.v, 'card': f.card.name}, 'lastFeel': l == null ? null : {'felt': l.felt, 'computed': l.computed}, 'morningAns': e.morningAns,
    'view': {'pct': v.pct, 'band': v.band.toUpperCase(), 'comment': v.comment, 'since': v.since, 'breakLabel': v.breakLabel, 'roulette': v.roulette,
      'sessionQuestion': v.sessionQuestion, 'morning': v.morning, 'prompt': v.prompt,
      'extra': x == null ? null : {'text': x.text, 'hold': x.hold, 'done': x.done, 'go': stepView(x.go), 'open': stepView(x.open), 'roulette': stepView(x.roulette)}},
    'stored': {for (final k in w.store.keys) if (RegExp('^(morningDone|lastOpenWD|promptCount|promptLastAt|promptShown|sessionStart|extraCard)_').hasMatch(k)) k: w.store[k]},
  };
}

void main() {
  for (final Json sc in golden['scenarios']) {
    test(sc['name'], () async {
      final w = World(sc['start']);
      var e = w.boot();
      var want = {...sc['first'] as Json};
      await settle();
      sameJson(snapshot(e, w), want, 'at the start');
      for (final (i, Json st) in (sc['steps'] as List).cast<Json>().indexed) {
        final Json out = st['out'];
        w.t += st['adv'] as int;
        w.clear();
        w.randoms = List<num>.from(out['randoms'] ?? const []);
        if (st['do'][0] == 'reload') {
          e = w.boot();
        } else {
          act(e, w, st['do']);
        }
        await settle();
        final due = w.timers;
        w.timers = [];
        for (final f in due) {
          f();
        }
        await settle();
        final at = 'step $i ${jsonEncode(st['do'])}';
        sameJson(w.rows, out['rows'] ?? [], 'rows, $at');
        sameJson(w.feedback, out['feedback'] ?? [], 'feedback, $at');
        sameJson(w.effects, out['effects'] ?? [], 'effects, $at');
        expect(w.randoms, isEmpty, reason: 'random numbers used, $at');
        want = {...want, for (final x in out.entries) if (!const ['rows', 'feedback', 'effects', 'randoms'].contains(x.key)) x.key: x.value};
        sameJson(snapshot(e, w), want, at);
        for (final r in w.rows) {
          expect(r.values.whereType<double>().where((x) => x == x.truncateToDouble()), isEmpty, reason: 'whole numbers must be sent as integers, $at');
        }
      }
    });
  }
}
