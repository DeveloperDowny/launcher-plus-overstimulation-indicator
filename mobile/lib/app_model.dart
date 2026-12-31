// Connects the rules (engine.dart) to the phone: storage, the backend, opening apps, coming and going.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'engine.dart';
import 'inventory.dart';
import 'js.dart';
import 'store.dart';

const userIds = ['tester01', 'tester02', 'tester03', 'tester04', 'tester05', 'tester06', 'tester07', 'tester08', 'tester09', 'tester10'];

/// Opens an installed app or a link (MainActivity.kt). Returns false when nothing could open it.
abstract class Opener {
  Future<bool> open({required String url, required List<String> packages, String? intent, required bool useLink});
}

class AndroidOpener implements Opener {
  static const _channel = MethodChannel('overstimulation/open');
  @override
  Future<bool> open({required String url, required List<String> packages, String? intent, required bool useLink}) async =>
      await _channel.invokeMethod<bool>('open', {'url': url, 'packages': packages, 'intent': intent, 'useLink': useLink}) ?? false;
}

enum Phase { starting, signedOut, loading, ready }

class AppModel extends ChangeNotifier implements Env {
  final Store store;
  final Backend backend;
  final Opener opener;
  final int Function() clock;
  AppModel(this.store, this.backend, this.opener, {int Function()? clock}) : clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch);

  Phase phase = Phase.starting;
  String? user, diag, signInNote;
  Engine? engine;
  int waiting = 0; // rows not confirmed by the server yet
  bool offline = false;
  late Inventory inventory;
  final toastText = ValueNotifier<String?>(null);
  Timer? _toastTimer, _tick;
  Future<void> _writes = Future.value();
  final _random = Random();
  bool _disposed = false;

  Future<void> boot() async {
    inventory = Inventory(jsonDecode(store.get('inventory') ?? await rootBundle.loadString('assets/inventory.json')));
    final saved = store.get('user');
    if (saved != null && store.get('token_$saved') != null) return _enter(saved);
    user = saved;
    _set(Phase.signedOut);
  }

  void _set(Phase p) {
    if (_disposed) return;
    phase = p;
    notifyListeners();
  }

  // ---------- signing in and out ----------
  Future<void> signedIn(String id) {
    store.set('user', id);
    signInNote = null;
    return _enter(id);
  }

  /// The first time an ID is used on this phone its history is loaded before anything can be tapped: the level depends on it.
  /// After that the app starts from the phone's own copy, with or without a connection.
  Future<void> _enter(String id) async {
    user = id;
    diag = null;
    if (store.get('loaded_$id') == null) {
      _set(Phase.loading);
      try {
        await backend.flush(id);
        await backend.pull(id);
        store.set('loaded_$id', '1');
      } on ApiError catch (e) {
        if (e.signedOut) return _signedOut();
        diag = e.message;
        return _set(Phase.loading);
      } catch (_) {
        diag = "Can't reach the server. The first start needs a connection.";
        return _set(Phase.loading);
      }
    }
    final e = Engine(this, id)..setInventory(inventory);
    engine = e;
    e.start(await _stateFromPhone(e));
    // the system may have closed the app while you were in another one: this start is the return from it
    e.leftAt = int.tryParse(store.get('leftAt') ?? '');
    e.comeBack();
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      e.render();
      if (waiting > 0) unawaited(refresh(pull: offline));
    });
    _set(Phase.ready);
    unawaited(refresh());
  }

  Future<void> retry() => _enter(user!);

  Future<LauncherState> _stateFromPhone(Engine e) async => e.deriveState(await store.newest(e.userId), now(), await store.firstTs(e.userId));

  void _signedOut() { // the PIN was reset, or this sign-in was ended: rows that wait here are kept
    store.del('token_$user');
    signInNote = 'Enter your PIN to continue. Anything you tapped is kept and will be sent.';
    _close();
  }

  void _close() {
    _tick?.cancel();
    engine?.dispose();
    engine = null;
    _set(Phase.signedOut);
  }

  Future<void> switchId() async {
    final id = user!;
    await _writes;
    try {
      await backend.flush(id);
    } catch (_) {/* offline: they stay queued for this ID */}
    await backend.signOut(id);
    await store.forget(id);
    for (final k in ['loaded_$id', 'extraCard_$id', 'promptShown_$id', 'user']) {
      store.del(k);
    }
    user = null;
    _close();
  }

  // ---------- syncing ----------
  Future<void>? _refreshing;
  bool _again = false, _wantPull = false;
  int _inventoryAt = 0;

  /// Sends what waits and, with pull, reads what other devices logged and shows the newer state if there is one.
  Future<void> refresh({bool pull = true}) {
    _wantPull |= pull;
    if (_refreshing != null) {
      _again = true;
      return _refreshing!;
    }
    return _refreshing = _refresh().whenComplete(() {
      _refreshing = null;
      if (_again && !offline) unawaited(refresh(pull: false)); // something was tapped meanwhile
    });
  }

  Future<void> _refresh() async {
    final e = engine;
    if (e == null) return;
    _again = false;
    try {
      await _writes;
      final problem = await backend.flush(e.userId);
      if (problem != null) diag = problem;
      if (_wantPull) {
        await backend.pull(e.userId);
        _wantPull = false;
        if (engine != e) return;
        e.adopt(await _stateFromPhone(e));
        if (now() - _inventoryAt > hourMs) await _refreshInventory(e);
      }
      offline = false;
    } on ApiError catch (err) {
      if (engine != e) return;
      if (err.signedOut) return _signedOut();
      offline = true; // the server has a problem: like no connection, it is tried again
    } catch (_) {
      offline = true;
    }
    if (engine != e) return;
    waiting = await store.queueLength(e.userId);
    if (!_disposed) notifyListeners();
  }

  Future<void> _refreshInventory(Engine e) async {
    final text = await backend.fetchInventory();
    _inventoryAt = now();
    if (engine != e || text == null || text == store.get('inventory')) return;
    inventory = Inventory(jsonDecode(text));
    store.set('inventory', text);
    e.setInventory(inventory);
  }

  void connectionBack() {
    if (engine != null) unawaited(refresh());
  }

  // ---------- coming and going ----------
  void leave() {
    final e = engine;
    if (e == null) return;
    e.leave();
    store.set('leftAt', '${e.leftAt}');
  }

  void comeBack() {
    engine?.comeBack();
    if (engine != null) unawaited(refresh());
  }

  void clearDiag() {
    diag = null;
    notifyListeners();
  }

  /// Keeps the day's analysis on the server, where the website shows it as saved.
  void saveAnalysis(Json analysis) => post('daily_analysis', {'user_id': user, 'wake_day': analysis['day'], 'created_at': iso(now()),
        'analysis_version': analysis['version'], 'analysis': analysis});

  // ---------- Env: what the rules need from the phone ----------
  @override
  int now() => clock();
  @override
  double random() => _random.nextDouble();
  @override
  String newId() => newUuid();
  @override
  String? get(String key) => store.get(key);
  @override
  void set(String key, String value) => store.set(key, value);
  @override
  void del(String key) => store.del(key);
  @override
  void post(String table, Json row) {
    final id = user!;
    waiting++;
    _writes = _writes.then((_) => store.add(id, table, newId(), table == 'feedback' ? {...row, 'ts': iso(now())} : row)).catchError((Object e) {
      diag = "Couldn't save on this phone: $e";
      if (!_disposed) notifyListeners();
    });
    unawaited(refresh(pull: false));
  }

  @override
  void openUrl(String url, [String? app, String? activity]) {
    final a = inventory.android, packages = List<String>.from((a['packages'] as Map?)?[app] ?? const []), intent = (a['intents'] as Map?)?[app] as String?;
    if (url.isEmpty && packages.isEmpty && intent == null) return; // log only: a walk, a meal
    final useLink = (a['useLink'] as List? ?? const []).contains(app) || inventory.urlOverrides.containsKey('$app|$activity');
    unawaited(opener.open(url: url, packages: packages, intent: intent, useLink: useLink).then((ok) {
      if (!ok) toast("Couldn't open ${app ?? 'the link'} on this phone. The launch is counted.");
    }, onError: (_) => toast("Couldn't open ${app ?? 'the link'} on this phone.")));
  }

  @override
  Future<void> copy(String text) => Clipboard.setData(ClipboardData(text: text));
  @override
  void later(void Function() fn, int ms) => Timer(Duration(milliseconds: ms), fn);
  @override
  void toast(String message) {
    if (_disposed) return;
    toastText.value = message;
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 3500), () => toastText.value = null);
  }

  @override
  void dispose() {
    _disposed = true;
    _tick?.cancel();
    _toastTimer?.cancel();
    engine?.dispose();
    super.dispose();
  }
}
