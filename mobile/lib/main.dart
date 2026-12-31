import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'app_model.dart';
import 'backend.dart';
import 'home.dart';
import 'login.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await Store.open(databaseFactory, p.join(await getDatabasesPath(), 'launcher.db'));
  final model = AppModel(store, Backend(store, http.Client()), AndroidOpener());
  Connectivity().onConnectivityChanged.listen((now) {
    if (!now.contains(ConnectivityResult.none)) model.connectionBack();
  });
  unawaited(model.boot());
  runApp(LauncherApp(model));
}

class LauncherApp extends StatefulWidget {
  final AppModel model;
  const LauncherApp(this.model, {super.key});
  @override
  State<LauncherApp> createState() => _LauncherAppState();
}

class _LauncherAppState extends State<LauncherApp> {
  late final AppLifecycleListener _lifecycle;
  AppModel get model => widget.model;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: model.leave, onShow: model.comeBack); // out of sight and back, not just a notification pulled down
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Overstimulation Launcher',
        debugShowCheckedModeBanner: false,
        theme: themeOf(Brightness.light),
        darkTheme: themeOf(Brightness.dark),
        builder: (context, child) => Stack(children: [child!, _Toast(model.toastText)]),
        home: ListenableBuilder(
          listenable: model,
          builder: (context, _) => switch (model.phase) {
            Phase.starting => const Scaffold(),
            Phase.signedOut => LoginPage(model, key: ValueKey(model.user)),
            Phase.loading => _Loading(model),
            Phase.ready => HomePage(model, key: ValueKey(model.user)),
          },
        ),
      );
}

class _Loading extends StatelessWidget {
  final AppModel model;
  const _Loading(this.model);
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
              if (model.diag == null) const CircularProgressIndicator(),
              Text(model.diag ?? 'Loading ${model.user}…', textAlign: TextAlign.center),
              if (model.diag != null) Pill('Try again', main: true, onTap: model.retry),
              if (model.diag != null) Pill('Switch ID', onTap: model.switchId),
            ]),
          ),
        ),
      );
}

class _Toast extends StatelessWidget {
  final ValueNotifier<String?> text;
  const _Toast(this.text);
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: text,
        builder: (context, value, _) => value == null
            ? const SizedBox.shrink()
            : Positioned(
                left: 16, right: 16, bottom: 16 + MediaQuery.viewPaddingOf(context).bottom + MediaQuery.viewInsetsOf(context).bottom,
                child: IgnorePointer(
                  child: Semantics(
                    liveRegion: true,
                    child: Material(color: const Color(0xff111827), borderRadius: BorderRadius.circular(12), child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: Text(value, style: const TextStyle(color: Colors.white, fontSize: 15)))),
                  ),
                ),
              ),
      );
}
