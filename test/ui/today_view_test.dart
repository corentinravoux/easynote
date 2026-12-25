import 'dart:convert';
import 'dart:io';

import 'package:easynote/app/controller.dart';
import 'package:easynote/onyx/onyx_branch.dart';
import 'package:easynote/onyx/onyx_library.dart';
import 'package:easynote/store/local_store.dart';
import 'package:easynote/sync/fake_remote.dart';
import 'package:easynote/sync/remote_repo.dart';
import 'package:easynote/ui/home_page.dart';
import 'package:easynote/ui/onyx_page.dart';
import 'package:easynote/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const list = '# Today\n'
    '- Friday 1 May 2026, list for Monday 4 May\n'
    '- Summary of 28 April\n'
    '- [ ] Renew the train card\n'
    '  - It expires tonight\n'
    '- [ ] Book the table\n'
    'a line typed by hand\n'
    '## Later\n'
    '- [ ] Sort the magazines\n'
    '## Waiting\n'
    '- Reply of the plumber\n';

void main() {
  late Directory tmp;
  late FakeRemote remote;
  late AppController c;

  Future<void> open(WidgetTester t, Map<String, String> notes, {DateTime? now, double width = 1200}) async {
    await t.runAsync(() async {
      tmp = Directory.systemTemp.createTempSync('easynote_today_');
      remote = FakeRemote({for (final e in notes.entries) e.key: utf8.encode(e.value)});
      final store = await LocalStore.open(Directory('${tmp.path}/n'), File('${tmp.path}/s.json'));
      c = AppController(store: store, remoteFactory: () => remote, device: 'laptop');
      await c.sync();
    });
    c.folder = c.homeFolder;
    addTearDown(() => tmp.deleteSync(recursive: true));
    t.view.physicalSize = Size(width, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Palette.light, Brightness.light),
      home: HomePage(controller: c, onSettings: () {}, now: now ?? DateTime(2026, 5, 4)),
    ));
  }

  Future<void> pushed(WidgetTester t, String text) async {
    for (var i = 0; i < 500; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await t.pump();
      if (utf8.decode(remote.files()['today.md']!) == text && c.status.phase == SyncPhase.synced) return;
    }
    fail('not pushed; the remote has:\n${utf8.decode(remote.files()['today.md']!)}');
  }

  testWidgets('shows every line; ticking changes only its own line', (t) async {
    await open(t, {'today.md': list});
    for (final s in [
      'Monday 4 May', 'Summary of 28 April', 'Renew the train card', 'It expires tonight', //
      'a line typed by hand', 'Sort the magazines', 'Reply of the plumber',
    ]) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.textContaining('No newer list'), findsNothing);
    await t.tap(find.text('Book the table'));
    await t.tap(find.text('Sort the magazines'));
    await pushed(t, list.replaceFirst('[ ] Book', '[x] Book').replaceFirst('[ ] Sort', '[x] Sort'));
    expect(find.text('1 of 2 done'), findsOneWidget);
  });

  testWidgets('lines are added and moved with what is under them, the rest is left alone', (t) async {
    await open(t, {'today.md': list});
    await t.enterText(find.widgetWithText(TextField, 'Add to today'), ' Water the plants ');
    await t.testTextInput.receiveAction(TextInputAction.done);
    final added = list.replaceFirst('typed by hand\n', 'typed by hand\n- [ ] Water the plants\n');
    await pushed(t, added);
    await t.tap(find.byTooltip('Move to Later').first);
    final moved = added
        .replaceFirst('- [ ] Renew the train card\n  - It expires tonight\n', '')
        .replaceFirst('magazines\n', 'magazines\n- [ ] Renew the train card\n  - It expires tonight\n');
    await pushed(t, moved);
    await t.tap(find.byTooltip('Move to today').first);
    await pushed(t, moved
        .replaceFirst('- [ ] Sort the magazines\n', '')
        .replaceFirst('plants\n', 'plants\n- [ ] Sort the magazines\n'));
  });

  testWidgets('a reason that names a page opens the notebook the list was made from', (t) async {
    await open(t, {'today.md': '# Today\n- Friday 1 May 2026\n- [ ] Call\n  - Summary p. 3\n'});
    final branch = FakeOnyxBranch();
    late OnyxLibrary library;
    await t.runAsync(() async {
      for (final n in ['28_4_26', '3_5_26']) {
        await branch.put({'$n.pdf': (bytes: utf8.encode(n), modified: DateTime(2026, 5, 3))});
      }
      library = OnyxLibrary(Directory('${tmp.path}/lib'), () => branch);
      await library.load();
      await library.refresh();
    });
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Palette.light, Brightness.light),
      home: HomePage(controller: c, notebooks: library, onSettings: () {}, now: DateTime(2026, 5, 4)),
    ));
    branch.fail = const RemoteException('offline', offline: true);
    await t.tap(find.textContaining('Summary p.'));
    await t.pump();
    await t.pump();
    final page = t.widget<NotebookPage>(find.byType(NotebookPage));
    expect((page.entry.path, page.page), ('28_4_26.pdf', 3));
    expect(c.today!.priorities.doneCount, 0);
  });

  testWidgets('a new list replaces the board, and an old one says so', (t) async {
    await open(t, {'today.md': list}, now: DateTime(2026, 5, 5));
    expect(find.text('Made on 1 May. No newer list yet.'), findsOneWidget);
    await t.runAsync(() async {
      remote.externalCommit({
        'today.md': utf8.encode('# Today\n- Tuesday 5 May 2026\n- [ ] Call the library\n'),
      });
      await c.sync();
    });
    await t.pump();
    expect(find.text('Tuesday 5 May'), findsOneWidget);
    expect(find.text('Call the library'), findsOneWidget);
    expect(find.text('Book the table'), findsNothing);
    expect(find.textContaining('No newer list'), findsNothing);
  });

  testWidgets('without a dated list, nothing changes', (t) async {
    await open(t, {'today.md': '# Today\n- call\n', 'inbox.md': '# Inbox\n- a\n'});
    expect(c.homeFolder, '');
    expect(find.text('Today'), findsOneWidget); // the ordinary card
    expect(find.text('Inbox'), findsOneWidget);
  });

  testWidgets('projects: a page of their own, with every line of the note', (t) async {
    await open(t, {
      'today.md': list,
      'projects.md': '# Projects\n- Friday 1 May 2026\n- a remark\n## House\nby hand\n### Garden\n- Gate\n'
          '  - waiting for the painter\n  - Next: choose the colour\n  - two quotes\n- Pond\n## Travel\n- Lisbon\n',
    });
    await t.tap(find.text('Projects'));
    await t.pump();
    for (final s in ['a remark', 'House', 'by hand', 'Garden', 'Gate', 'Next: choose the colour', 'Pond', 'Travel', 'Lisbon']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.textContaining('Waiting for the painter'), findsOneWidget);
    expect(find.text('two quotes'), findsNothing);
    await t.tap(find.text('Gate'));
    await t.pump();
    expect(find.text('two quotes'), findsOneWidget);
  });

  testWidgets('phone: Today and Notes are tabs', (t) async {
    await open(t, {'today.md': list, 'inbox.md': '# Inbox\n- a\n'}, width: 400);
    expect(find.text('Renew the train card'), findsOneWidget);
    await t.tap(find.text('Notes'));
    await t.pump();
    expect(find.text('Inbox'), findsOneWidget);
    expect(find.text('Renew the train card'), findsNothing);
  });
}
