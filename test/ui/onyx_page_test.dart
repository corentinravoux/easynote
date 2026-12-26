import 'dart:convert';
import 'dart:io';

import 'package:easynote/app/controller.dart';
import 'package:easynote/app/settings.dart';
import 'package:easynote/onyx/onyx_branch.dart';
import 'package:easynote/onyx/onyx_library.dart';
import 'package:easynote/store/local_store.dart';
import 'package:easynote/sync/fake_remote.dart';
import 'package:easynote/sync/remote_repo.dart';
import 'package:easynote/ui/home_page.dart';
import 'package:easynote/ui/settings_page.dart';
import 'package:easynote/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('easynote_onyx_ui_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  testWidgets('notebooks: a tab on the phone, folders as on the tablet, and a clear message offline', (t) async {
    final branch = FakeOnyxBranch();
    late AppController c;
    late OnyxLibrary library;
    await t.runAsync(() async {
      await branch.put({
        '01_05_26.pdf': (bytes: utf8.encode('a'), modified: DateTime(2026, 4, 2)),
        'Work/2026/Ideas.pdf': (bytes: utf8.encode('b'), modified: DateTime(2026, 4, 2)),
      });
      final store = await LocalStore.open(Directory('${tmp.path}/n'), File('${tmp.path}/s.json'));
      final remote = FakeRemote({'inbox.md': utf8.encode('# Inbox\n- a\n')});
      c = AppController(store: store, remoteFactory: () => remote, device: 'phone');
      await c.sync();
      library = OnyxLibrary(Directory('${tmp.path}/lib'), () => branch);
      await library.load();
      await library.refresh();
    });
    t.view.physicalSize = const Size(400, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Palette.eink, Brightness.light),
      home: HomePage(controller: c, notebooks: library, onSettings: () {}),
    ));
    await t.tap(find.text('Notebooks'));
    await t.pump();
    expect(find.text('1 May 2026'), findsOneWidget);
    expect(find.text('Ideas'), findsNothing);
    await t.tap(find.text('Work'), warnIfMissed: false);
    await t.pump();
    expect(find.text('01_05_26'), findsNothing);
    await t.tap(find.text('2026'), warnIfMissed: false);
    await t.pump();
    expect(find.text('2 April 2026'), findsOneWidget);
    // The system's back button goes up one folder at a time.
    await t.binding.handlePopRoute();
    await t.pump();
    expect(find.text('2026'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pump();
    expect(find.text('01_05_26'), findsOneWidget);
    await t.tap(find.text('Work'), warnIfMissed: false);
    await t.pump();
    await t.tap(find.text('2026'), warnIfMissed: false);
    await t.pump();

    branch.fail = const RemoteException('offline', offline: true);
    await t.tap(find.text('Ideas'), warnIfMissed: false);
    await t.pump();
    await t.pump();
    expect(find.textContaining('not on this device yet'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('download all: says why it stopped, goes on, and ends when every notebook is here', (t) async {
    final branch = FakeOnyxBranch();
    late AppController c;
    late OnyxLibrary library;
    await t.runAsync(() async {
      await branch.put({
        // In a folder, so that no first page is drawn.
        for (final n in ['a', 'b', 'c']) 'Work/$n.pdf': (bytes: utf8.encode(n), modified: DateTime(2026, 4, 2)),
      });
      final store = await LocalStore.open(Directory('${tmp.path}/n'), File('${tmp.path}/s.json'));
      c = AppController(store: store, remoteFactory: () => null, device: 'phone')..folder = onyxFolder;
      library = OnyxLibrary(Directory('${tmp.path}/lib'), () => branch);
      await library.load();
      await library.refresh();
    });
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Palette.eink, Brightness.light),
      home: HomePage(controller: c, notebooks: library, onSettings: () {}),
    ));
    Future<void> press() async {
      await t.tap(find.textContaining('Download all'));
      for (var i = 0; i < 100 && library.progress != null; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        await t.pump();
      }
      await t.pump();
    }

    expect(find.text('0 of 3 notebooks on this device.'), findsOneWidget);
    branch.fail = const RemoteException('offline', offline: true);
    await press();
    expect(find.textContaining('No connection. 3 of 3'), findsOneWidget);
    branch.fail = null;
    await press();
    expect(library.missing, isEmpty);
    expect(find.textContaining('All 3 notebooks are on this device.'), findsOneWidget);
    expect(find.textContaining('Download all'), findsNothing);
  });

  testWidgets('settings: saving elsewhere keeps sending the notebooks', (t) async {
    Settings? saved;
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Palette.light, Brightness.light),
      home: SettingsPage(
        settings: Settings(owner: 'o', repo: 'r', sendNotebooks: true),
        tokens: MemoryTokenStore('t'),
        notesPath: '',
        onSave: (s, _) async => saved = s,
      ),
    ));
    await t.tap(find.text('Save settings'));
    await t.pump();
    expect(saved!.sendNotebooks, isTrue);
    expect(Settings.fromJson({'onyxDir': '/x/note'}).sendNotebooks, isTrue);
  });
}
