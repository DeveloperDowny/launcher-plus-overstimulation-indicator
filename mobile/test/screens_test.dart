// Walks through the screens: signing in, a held launch, a check-in, the report and the help page.
// SCREENSHOTS=<folder> also saves pictures of them.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:overstimulation_launcher/app_model.dart';
import 'package:overstimulation_launcher/backend.dart';
import 'package:overstimulation_launcher/js.dart';
import 'package:overstimulation_launcher/main.dart';
import 'package:overstimulation_launcher/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'golden.dart';
import 'sync_test.dart' show FakeOpener, FakeServer;

final folder = Platform.environment['SCREENSHOTS'];

Future<void> loadFonts() async {
  final cache = '${Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter'}/bin/cache/artifacts/material_fonts';
  for (final (family, files) in [('Roboto', ['Roboto-Regular.ttf', 'Roboto-Bold.ttf', 'Roboto-Medium.ttf']), ('MaterialIcons', ['MaterialIcons-Regular.otf'])]) {
    final l = FontLoader(family);
    for (final f in files) {
      l.addFont(Future.value(ByteData.sublistView(File('$cache/$f').readAsBytesSync())));
    }
    await l.load();
  }
}

void main() {
  sqfliteFfiInit();
  final root = GlobalKey();
  Future<void> shot(WidgetTester t, String name) async {
    if (folder == null) return;
    await t.runAsync(() async {
      final image = await (root.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage();
      File('$folder/$name.png').writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    });
  }

  for (final (dark, scale) in [(false, 1.0), (true, 1.0), (false, 1.6)]) { // 1.6: a small phone set to large text
    testWidgets('the screens, ${dark ? 'dark' : 'light'}, text x$scale', (t) async {
      rootBundle.clear(); // its cache belongs to the previous test's zone
      await t.runAsync(loadFonts);
      t.platformDispatcher.textScaleFactorTestValue = scale;
      final width = scale > 1 ? 320.0 : 390.0;
      final suffix = dark ? '-dark' : scale > 1 ? '-large' : '';
      t.view
        ..physicalSize = Size(width, 1500)
        ..devicePixelRatio = 1;
      t.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);

      // a recorded history, moved so that its last day is today
      final rows = ((golden['scenarios'] as List)[2]['rows'] as List).cast<Json>();
      final last = parseTs(rows.last['ts']), server = FakeServer()..events.addAll(rows);
      final dir = Directory.systemTemp.createTempSync('osl');
      late AppModel model;
      final opener = FakeOpener();
      Future<void> idle([int ms = 150]) async {
        for (var i = 0; i < ms / 15; i++) { // the database works in real time, the widgets in the test's time
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 3)));
          await t.pump(const Duration(milliseconds: 15));
        }
      }

      await t.runAsync(() async {
        final store = await Store.open(databaseFactoryFfi, '${dir.path}/t.db');
        model = AppModel(store, Backend(store, MockClient((r) async => r.url.path == '/inventory.json' ? http.Response('', 404) : await server.handle(r)), base: 'http://server'), opener,
          clock: () => last + 10 * minMs);
        await model.boot();
      });
      await t.pumpWidget(RepaintBoundary(key: root, child: LauncherApp(model)));
      await t.enterText(find.byKey(const Key('uid')), 'Tester09 ');
      await t.tap(find.byKey(const Key('loginBtn')));
      await idle();
      expect(find.text('Set PIN and start'), findsOneWidget);
      await t.enterText(find.byKey(const Key('pin')), '123456');
      await t.enterText(find.byKey(const Key('pin2')), '123457');
      await t.tap(find.byKey(const Key('loginBtn')));
      await t.pump();
      expect(find.text('The two PINs are different.'), findsOneWidget);
      await shot(t, '1-login$suffix');
      await t.enterText(find.byKey(const Key('pin2')), '123456');
      await t.tap(find.byKey(const Key('loginBtn')));
      await idle(1200);
      expect(find.byKey(const Key('level')), findsOneWidget);
      for (final close in ['Skip', 'Cancel', 'Done']) { // cards the recording ended with
        if (find.text(close).evaluate().isNotEmpty) await t.tap(find.text(close).first);
        await t.pump(const Duration(seconds: 3));
      }

      await t.enterText(find.byKey(const Key('search')), 'reddit');
      await t.pump();
      await t.ensureVisible(find.text('Open reddit'));
      await t.tap(find.textContaining('doomscroll'));
      await idle();
      expect(find.byKey(const Key('extraCard')), findsOneWidget, reason: 'doomscroll is held');
      expect(opener.opened, isEmpty);
      await shot(t, '2-home$suffix');
      while (find.textContaining('Continue to').evaluate().isNotEmpty) {
        await t.ensureVisible(find.textContaining('Continue to'));
        await t.tap(find.textContaining('Continue to'));
        await idle();
      }
      expect(opener.opened, contains('com.reddit.frontpage https://www.reddit.com/'));

      // a check-in: the button wakes up once the slider moves; a big jump asks first
      final set = find.byKey(const Key('feelBtn'));
      await t.ensureVisible(set);
      expect(t.widget<FilledButton>(find.descendant(of: set, matching: find.byType(FilledButton))).onPressed, isNull);
      await t.tapAt(t.getTopLeft(find.byKey(const Key('feel'))) + const Offset(40, 24));
      await t.pump();
      await t.tap(set);
      await idle();
      if (find.textContaining('Yes, set').evaluate().isNotEmpty) await t.tap(find.textContaining('Yes, set'));
      await idle();
      expect(find.text('Close enough'), findsOneWidget);

      t.view.physicalSize = Size(width, scale > 1 ? 8000 : 4600);
      await t.pump();
      await t.tap(find.text('Day report'));
      await t.pump();
      await idle(400);
      await t.pump(const Duration(seconds: 1));
      expect(find.text('TAKEAWAYS'), findsOneWidget);
      await t.tapAt(t.getCenter(find.bySemanticsLabel('Overstimulation level over the day')));
      await t.tapAt(t.getTopLeft(find.bySemanticsLabel('Launch points by hour')) + const Offset(60, 60));
      await t.tap(find.text('Show every launch as a table'));
      await t.pump(const Duration(seconds: 4));
      await shot(t, '3-report$suffix');
      await t.pageBack();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('Help'));
      await t.pump();
      await idle();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('TL;DR'), findsOneWidget);
      expect(find.textContaining('<strong>', findRichText: true), findsNothing);
      await shot(t, '4-help$suffix');
      await t.pumpWidget(const SizedBox());
      model.dispose();
      await t.pump(const Duration(seconds: 5));
      dir.deleteSync(recursive: true);
    });
  }
}
