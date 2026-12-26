// Renders the main screens to PNG with the real fonts, for design review.
//   flutter test tool/screens --update-goldens   →  tool/screens/out/<size>-<page>-<theme>.png
//   add --name today                             →  the pages whose name has this word
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:easynote/app/controller.dart';
import 'package:easynote/app/settings.dart';
import 'package:easynote/look/look.dart';
import 'package:easynote/onyx/onyx_branch.dart';
import 'package:easynote/onyx/onyx_library.dart';
import 'package:easynote/store/local_store.dart';
import 'package:easynote/sync/fake_remote.dart';
import 'package:easynote/sync/remote_repo.dart';
import 'package:easynote/ui/editor/editor_page.dart';
import 'package:easynote/ui/home_page.dart';
import 'package:easynote/ui/onyx_page.dart';
import 'package:easynote/ui/parts.dart';
import 'package:easynote/ui/settings_page.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const today = '# Today\n'
    '- Friday 1 May 2026, list for Monday 4 May\n'
    '- Notebook of 28 April, unchanged\n'
    '- [x] Renew the train card\n'
    '  - It expires tonight\n'
    '- [ ] Compare the two quotes for the roof before calling back\n'
    '  - The second one arrived on Tuesday (notebook p. 3 ★)\n'
    '- [ ] Answer the letter from the library\n'
    '  - The books are ready; only the date is missing\n'
    '- [ ] Plan the menu for the birthday\n'
    '  - Three weeks left, and two guests have replied (notebook p. 1 ★)\n'
    '- [ ] Book the table for Friday\n'
    '  - Tables fill up from Monday on\n'
    '## Later\n'
    '- [ ] ★ Repaint the garden gate before the summer\n'
    '- [ ] ★ Choose the photos for the album\n'
    '- [ ] Sort the old magazines\n'
    '## Waiting\n'
    '- Reply of the plumber, mid-May\n'
    '- Parcel from the bookshop\n';

const projects = '# Projects\n'
    '- Friday 1 May 2026\n'
    '## House\n'
    '### Garden\n'
    '- Gate\n'
    '  - waiting for the painter\n'
    '  - Next: choose the colour (notebook p. 2 ★)\n'
    '  - Two quotes received\n'
    '- Vegetable patch\n'
    '  - moving, 28 April\n'
    '  - Next: plant the tomatoes after the last frost\n'
    '  - Seeds are in the shed\n'
    '- Pond\n'
    '  - asleep since October\n'
    '### Roof\n'
    '- Insulation\n'
    '  - moving, 30 April\n'
    '  - Next: compare the two quotes (notebook p. 3 ★)\n'
    '### Kitchen\n'
    '- New table\n'
    '  - Next: measure the space by the window\n'
    '- Shelves\n'
    '## Travel\n'
    '- Lisbon in the autumn\n'
    '  - waiting for the dates of the others\n'
    '- Walk in the Vosges\n'
    '  - Next: book the hut\n'
    '## To sort\n'
    '- Photo album\n';

const sample = {
  'shopping.md': '# Shopping\n- [x] flour\n- [ ] apples, the red ones\n- [ ] candles\n',
  'ideas.md': '# Ideas for the holidays\n- a week by the lake\n- the night train, if it still runs\n',
  'reading.md': '# Books to read\n- [x] The one about the lighthouse\n- [ ] The atlas of small islands\n- [ ] A history of bread\n',
  'Garden/gate.md': '# The gate\n- blue or green\n- [ ] sand it first\n- [x] buy the brushes\n',
  'Garden/beds.md': '# Vegetable beds\n- tomatoes along the wall\n  - not before the last frost\n- [ ] order the seeds\n- [ ] mend the hose\n- beans where the peas were\n',
  'Teaching/course.md': '# Course on maps\n- [x] first lesson, the scale\n- [ ] second lesson, the contour lines\n- projections, with an orange\n',
  'Teaching/marks.md': '# Marks\n- two are missing\n',
  'Teaching/Exercises/contours.md': '# Contour lines\n- draw the hill from its lines\n- [ ] find a simpler hill\n',
  'Teaching/Exercises/scale.md': '# Scale\n- from the door to the bridge\n',
  'Travel/lisbon.md': '# Lisbon in the autumn\n- [ ] dates of the others\n- [ ] a room near the river\n- tram 28, early\n',
  'Travel/hut.md': '# The hut\n- open until October\n- [ ] book two beds\n',
  'Travel/list.md': '# What to take\n- [x] map\n- [x] lamp\n- [ ] rope\n',
};

/// What the owner of long names and of trouble sees.
const awkward = {
  'Garden/gate.conflict-phone-20260503.md': '# The gate\n- blue\n- [ ] sand it first\n',
  'Garden/empty.md': '# To write\n',
  'Garden/long.md': '# Everything the neighbour said about the hedge between the two gardens, and what we answered\n'
      '- [ ] a line much too long to be read in a card without being cut somewhere near its end\nplain words\n',
  'Garden/Plants that came from the garden of the grandparents/roses.md': '# Roses\n- a\n',
};

Future<void> loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(File(f).readAsBytes().then((b) => ByteData.view(b.buffer)));
    }
    await loader.load();
  }

  var root = File(Platform.resolvedExecutable).parent;
  while (!Directory('${root.path}/artifacts/material_fonts').existsSync()) {
    root = root.parent;
  }
  await load('MaterialIcons', ['${root.path}/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  await load(lookFont, [for (final w in ['Regular', 'Medium', 'SemiBold']) 'lib/look/fonts/Barlow-$w.ttf']);
}

/// A download that does not end.
class _Branch extends FakeOnyxBranch {
  bool slow = false;

  @override
  Future<List<int>> fetch(String sha) => slow ? Completer<List<int>>().future : super.fetch(sha);
}

const sizes = {'computer': Size(1240, 800), 'phone': Size(390, 800), 'tablet': Size(620, 827)};
const themes = {'dark': Look.dark, 'light': Look.light, 'eink': Look.eink};
final hasPdf = Platform.environment['EASYNOTE_SAMPLE_PDF'] != null;

void main() {
  late AppController c;
  late Directory tmp;
  late FakeRemote remote;
  late _Branch branch;
  late OnyxLibrary notebooks;

  setUpAll(() async {
    // The PDF reader asks for a temporary folder.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => Directory.systemTemp.path);
    await loadFonts();
  });

  Future<void> seed({required bool plain, required bool odd}) async {
    tmp = Directory.systemTemp.createTempSync('easynote_screens_');
    remote = FakeRemote({
      for (final e in {...sample, if (odd) ...awkward}.entries) e.key: utf8.encode(e.value),
      if (!plain) 'today.md': utf8.encode(today),
      if (!plain)
        'projects.md': utf8.encode(switch (Platform.environment['EASYNOTE_SAMPLE_PROJECTS']) {
          final f? => File(f).readAsStringSync(),
          null => projects,
        }),
    });
    final store = await LocalStore.open(Directory('${tmp.path}/n'), File('${tmp.path}/s.json'));
    c = AppController(store: store, remoteFactory: () => remote, device: 'laptop');
    await c.sync();
    // Real PDFs, separated by commas, show how downloaded notebooks look.
    final pdfs = [
      for (final f in (Platform.environment['EASYNOTE_SAMPLE_PDF'] ?? '').split(','))
        if (f.isNotEmpty) File(f).readAsBytesSync(),
    ];
    branch = _Branch();
    if (!plain) {
      for (final (i, name) in [
        '28_4_26', 'Ideas', 'Garden', 'Travel/2025/Lisbon', 'Teaching/Exercises', 'Teaching/Course on maps', //
        if (odd) 'Everything the neighbour said about the hedge',
      ].indexed) {
        await branch.put({
          '$name.pdf': (
            bytes: i < pdfs.length ? pdfs[i] : List.filled(300000 * (i + 1), i),
            modified: DateTime(2026, 4, 25 - 4 * i),
          ),
        });
      }
    }
    notebooks = OnyxLibrary(Directory('${tmp.path}/notebooks'), () => branch);
    await notebooks.load();
    await notebooks.refresh();
    for (final e in notebooks.entries.take(pdfs.length)) {
      await notebooks.open(e);
    }
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 40; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  /// Draws [home] on every size and in every theme, or those named.
  void draw(
    String page,
    Widget Function() home, {
    Iterable<String> on = const ['computer', 'phone', 'tablet'],
    Iterable<String> as = const ['dark', 'light', 'eink'],
    Size? size,
    double text = 1,
    bool plain = false,
    bool odd = false,
    Future<void> Function(WidgetTester t)? then,
  }) {
    for (final device in on) {
      for (final theme in as) {
        final name = '$device-$page-$theme';
        testWidgets(name, (t) async {
          // Tests draw shadows as black outlines otherwise.
          debugDisableShadows = false;
          await t.runAsync(() => seed(plain: plain, odd: odd));
          t.view.physicalSize = (size ?? sizes[device]!) * 2;
          t.view.devicePixelRatio = 2;
          t.platformDispatcher.textScaleFactorTestValue = text;
          addTearDown(t.view.reset);
          addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
          // A finger on the phone and the tablet, a mouse on the computer.
          await t.pumpWidget(MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: appTheme(themes[theme]!, touch: device != 'computer'),
            home: home(),
          ));
          await settle(t);
          if (then != null) {
            await then(t);
            await settle(t);
          }
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name.png'));
          // Let the timers of the reader end.
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(seconds: 10));
          debugDisableShadows = true;
          tmp.deleteSync(recursive: true);
        });
      }
    }
  }

  Widget at(String folder, {DateTime? now}) {
    c.folder = folder;
    return HomePage(controller: c, notebooks: notebooks, onSettings: () {}, now: now ?? DateTime(2026, 5, 4));
  }

  Widget editor(String path) =>
      EditorPage(controller: c, path: path, folder: path.split('/').first, onSettings: () {});
  Widget settings() => SettingsPage(
      settings: Settings(owner: 'someone', repo: 'notes', notebooksRepo: 'notebooks', device: 'laptop'),
      tokens: MemoryTokenStore('t'),
      notesPath: '~/.local/share/easynote/notes',
      onSave: (_, _) async {});
  Widget reader() => NotebookPage(library: notebooks, entry: notebooks.latestDated!, page: 3);

  Future<void> tap(WidgetTester t, Finder f) => t.tap(f.first);
  Future<void> syncWith(WidgetTester t, Exception e) async {
    remote.failNext = e;
    await t.runAsync(() async {
      await c.store.writeNote('ideas.md', '# Ideas\n- changed\n');
      await c.sync();
    });
  }

  // Every page.
  draw('today', () => at(todayFolder));
  draw('projects', () => at(projectsFolder), then: (t) => tap(t, find.byIcon(Icons.expand_more_rounded)));
  draw('notes', () => at(''));
  draw('folder', () => at('Teaching'));
  draw('recent', () {
    for (final n in ['Travel/hut.md', 'Garden/beds.md', 'reading.md', 'Teaching/course.md', 'ideas.md']) {
      c.store.touch(n);
    }
    return at(recentFolder);
  });
  draw('notebooks', () => at(onyxFolder));
  draw('notebooks-folder', () => at('$onyxFolder/Travel/2025'), as: ['light', 'eink']);
  draw('editor', () => editor('Garden/beds.md'));
  draw('settings', settings);
  if (hasPdf) {
    draw('reader', reader);
    draw('pages', reader, then: (t) => tap(t, find.textContaining(' of ')));
  }

  // What is less common.
  draw('search', () => at(''), then: (t) async {
    if (find.byType(TextField).evaluate().isEmpty) await tap(t, find.byTooltip('Search'));
    await t.pump();
    await t.enterText(find.byType(TextField).first, 'hill');
  });
  draw('search-none', () => at(''), on: ['computer', 'phone'], as: ['light'], then: (t) async {
    if (find.byType(TextField).evaluate().isEmpty) await tap(t, find.byTooltip('Search'));
    await t.pump();
    await t.enterText(find.byType(TextField).first, 'whale');
  });
  draw('plain', () => at(''), plain: true, on: ['computer', 'phone'], as: ['light']);
  draw('empty', () => at(recentFolder), as: ['dark', 'eink']);
  draw('odd', () => at('Garden'), odd: true);
  draw('odd-notebooks', () => at(onyxFolder), odd: true, as: ['light', 'eink']);
  draw('large-text', () => at(todayFolder), text: 1.4, as: ['light']);
  draw('large-text-notebooks', () => at(onyxFolder), text: 1.4, on: ['phone'], as: ['light']);
  draw('small-today', () => at(todayFolder), size: const Size(760, 560), on: ['computer'], as: ['dark']);
  draw('small-notebooks', () => at(onyxFolder), size: const Size(760, 560), on: ['computer'], as: ['light']);
  draw('small-today', () => at(todayFolder), size: const Size(340, 640), on: ['phone'], as: ['light']);
  draw('large-today', () => at(todayFolder), size: const Size(1920, 1080), on: ['computer'], as: ['light']);
  draw('large-notes', () => at(''), size: const Size(1920, 1080), on: ['computer'], as: ['dark']);
  for (final (page, folder) in [('today', todayFolder), ('projects', projectsFolder), ('notebooks', onyxFolder)]) {
    draw('wide-$page', () => at(folder), size: const Size(1103, 827), on: ['tablet'], as: ['eink']);
  }
  draw('menu', () => at(todayFolder), on: ['phone', 'tablet'], then: (t) => tap(t, find.byTooltip('More')));
  draw('delete', () => editor('Garden/gate.md'), as: ['dark', 'light', 'eink'], then: (t) async {
    await tap(t, find.byTooltip('More'));
    await settle(t);
    await tap(t, find.text('Delete note'));
  });
  draw('move', () => editor('Garden/gate.md'), then: (t) async {
    await tap(t, find.byTooltip('More'));
    await settle(t);
    await tap(t, find.text('Move to folder…'));
  });
  draw('folder-menu', () => at(''), on: ['computer'], then: (t) async {
    await t.tap(find.text('Garden').first, buttons: kSecondaryButton);
  });
  draw('new-folder', () => at('Teaching'), on: ['computer', 'phone'], as: ['light'], then: (t) async {
    if (find.byTooltip('More').evaluate().isNotEmpty) {
      await tap(t, find.byTooltip('More'));
      await settle(t);
      await tap(t, find.text('New folder…'));
    } else {
      await tap(t, find.byTooltip('New folder'));
    }
  });

  // The keyboard: its ring.
  for (final (page, folder, tabs) in [('today', todayFolder, 15), ('projects', projectsFolder, 13), ('notebooks', onyxFolder, 16)]) {
    draw('keyboard-$page', () => at(folder), on: ['computer'], as: ['light'], then: (t) async {
      for (var i = 0; i < tabs; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pump();
      }
    });
  }

  // What is wrong.
  draw('old', () => at(todayFolder, now: DateTime(2026, 5, 6)), as: ['dark', 'eink']);
  draw('offline', () => at(todayFolder),
      then: (t) => syncWith(t, const RemoteException('offline', offline: true)), as: ['light', 'eink']);
  draw('refused', () => at(''), then: (t) => syncWith(t, const AuthException(401)));
  draw('failed', () => at(''),
      then: (t) => syncWith(t, const RemoteException('the repository someone/notes was not found')), as: ['light']);
  draw('download-failed', () => at(onyxFolder), then: (t) async {
    branch.fail = const RemoteException('offline', offline: true);
    await t.runAsync(notebooks.downloadAll);
  });
  draw('downloading', () => at(onyxFolder), then: (t) async {
    branch.slow = true;
    notebooks.downloadAll();
    await t.pump();
  });
  draw('reader-failed', () {
    branch.fail = const RemoteException('offline', offline: true);
    return NotebookPage(library: notebooks, entry: notebooks.entries.last);
  }, on: ['phone', 'computer'], as: ['light', 'eink']);
}
