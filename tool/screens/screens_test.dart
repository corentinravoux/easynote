// Renders the main screens to PNG with the real fonts, for design review.
//   flutter test tool/screens --update-goldens   →  tool/screens/out/*.png
import 'dart:convert';
import 'dart:io';

import 'package:easynote/app/controller.dart';
import 'package:easynote/app/settings.dart';
import 'package:easynote/onyx/onyx_branch.dart';
import 'package:easynote/onyx/onyx_library.dart';
import 'package:easynote/store/local_store.dart';
import 'package:easynote/sync/fake_remote.dart';
import 'package:easynote/ui/editor/editor_page.dart';
import 'package:easynote/ui/home_page.dart';
import 'package:easynote/ui/onyx_page.dart';
import 'package:easynote/ui/settings_page.dart';
import 'package:easynote/ui/theme.dart';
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
  'inbox.md': '# Inbox\n- ask about the mock catalogue release\n- [ ] book the room for Thursday\n',
  'reading.md': '# Reading list\n- [x] Kaiser 1987\n- [ ] Hamilton 1998 review\n- [ ] Percival & White 2009\n',
  'lya/p1d.md': '# P1D systematics\n- resolution correction vs. redshift\n  - check the window at high k\n- [ ] continuum fitting bias\n- [x] noise power from pipeline\n- [ ] DLA masking threshold\n',
  'lya/metals.md': '# Metal contamination\n- SiIII cross-term near 2.3\n- [ ] fit with free amplitude\n',
  'lya/tomo/maps.md': '# Tomographic maps\n- Wiener filter, noise dependence\n- void finder on the reconstructed field\n- compare spherical and watershed voids\n',
  'lya/tomo/voids.md': '# Void profiles\n- stacked profile vs. radius\n- [ ] RSD around voids\n',
  'flip/growth.md': '# Growth rate ideas\n- growth from velocities at z < 0.1\n- [ ] joint density + velocity fit\n- [ ] non-linear damping prior\n- field-level likelihood speedups\n  - matrix-free solve\n  - stochastic trace\n',
  'flip/sn.md': '# Supernova velocities\n- host mass step and velocity bias\n- [x] Malmquist bias test\n',
  'teaching.md': '# Teaching\n- statistics course, chapter on MCMC\n- [ ] exercises on Fisher matrices\n',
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
  await load('Barlow', [for (final w in ['Regular', 'Medium', 'SemiBold']) 'assets/fonts/Barlow-$w.ttf']);
  await load('Atkinson', ['assets/fonts/AtkinsonHyperlegible-Regular.ttf', 'assets/fonts/AtkinsonHyperlegible-Bold.ttf']);
}

const desk = Size(1280, 820), phone = Size(412, 900);

void main() {
  late AppController c;
  late Directory tmp;
  late OnyxLibrary notebooks;

  setUpAll(() async {
    // The PDF reader asks for a temporary folder.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => Directory.systemTemp.path);
    await loadFonts();
  });

  Future<void> seed({bool withToday = false}) async {
    tmp = Directory.systemTemp.createTempSync('easynote_screens_');
    final remote = FakeRemote({
      for (final e in sample.entries) e.key: utf8.encode(e.value),
      if (withToday) 'today.md': utf8.encode(today),
      if (withToday)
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
    final branch = FakeOnyxBranch();
    for (final (i, name) in ['28_4_26', 'Ideas', 'Statistics', 'Garden', 'Travel/2025/Lisbon', 'Teaching/Exercises'].indexed) {
      await branch.put({
        '$name.pdf': (
          bytes: i < pdfs.length ? pdfs[i] : List.filled(300000 * (i + 1), i),
          modified: DateTime(2026, 4, 25 - 4 * i),
        ),
      });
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
      await t.pump();
    }
  }

  Future<void> shot(WidgetTester t, String name, Size size, Palette p, Brightness b, Widget Function() home,
      {bool withToday = false, Future<void> Function()? then}) async {
    // Tests draw shadows as black outlines otherwise.
    debugDisableShadows = false;
    await t.runAsync(() => seed(withToday: withToday));
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(p, b).copyWith(platform: size == desk ? TargetPlatform.linux : TargetPlatform.android),
      home: home(),
    ));
    await settle(t);
    await then?.call();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name.png'));
    debugDisableShadows = true;
    tmp.deleteSync(recursive: true);
  }

  for (final (name, p, b) in [
    ('light', Palette.light, Brightness.light),
    ('dark', Palette.dark, Brightness.dark),
    ('eink', Palette.eink, Brightness.light),
  ]) {
    testWidgets('desktop home $name', (t) async {
      await shot(t, 'desktop-home-$name', desk, p, b, () {
        c.folder = 'lya';
        return HomePage(controller: c, onSettings: () {});
      });
    });
  }

  for (final (name, p, b) in [
    ('light', Palette.light, Brightness.light),
    ('dark', Palette.dark, Brightness.dark),
    ('eink', Palette.eink, Brightness.light),
  ]) {
    testWidgets('move to folder $name', (t) async {
      await shot(t, 'move-to-folder-$name', phone, p, b,
          () => EditorPage(controller: c, path: 'lya/p1d.md', folder: 'lya', onSettings: () {}), then: () async {
        for (final press in [find.byIcon(Icons.more_vert), find.text('Move to folder…')]) {
          await t.tap(press);
          await t.pump();
          await t.pump(const Duration(seconds: 1));
        }
      });
    });
  }

  testWidgets('desktop editor', (t) async {
    await shot(t, 'desktop-editor-light', desk, Palette.light, Brightness.light,
        () => EditorPage(controller: c, path: 'flip/growth.md', folder: 'flip', onSettings: () {}));
  });

  testWidgets('desktop recent', (t) async {
    await shot(t, 'desktop-recent-light', desk, Palette.light, Brightness.light, () {
      for (final n in ['flip/growth.md', 'lya/p1d.md', 'inbox.md', 'lya/tomo/maps.md', 'reading.md', 'flip/sn.md']) {
        c.store.touch(n);
      }
      c.folder = recentFolder;
      return HomePage(controller: c, notebooks: notebooks, onSettings: () {});
    }, withToday: true);
  });

  testWidgets('desktop top level', (t) async {
    await shot(t, 'desktop-top-light', desk, Palette.light, Brightness.light,
        () => HomePage(controller: c, onSettings: () {}));
  });

  testWidgets('phone home', (t) async {
    await shot(t, 'phone-home-light', phone, Palette.light, Brightness.light,
        () => HomePage(controller: c, onSettings: () {}));
  });

  testWidgets('phone editor', (t) async {
    await shot(t, 'phone-editor-light', phone, Palette.light, Brightness.light,
        () => EditorPage(controller: c, path: 'lya/p1d.md', folder: 'lya', onSettings: () {}));
  });

  testWidgets('phone home eink', (t) async {
    await shot(t, 'phone-home-eink', phone, Palette.eink, Brightness.light,
        () => HomePage(controller: c, onSettings: () {}));
  });

  for (final (name, size, p, b) in [
    ('desktop-today-light', desk, Palette.light, Brightness.light),
    ('desktop-today-dark', desk, Palette.dark, Brightness.dark),
    ('phone-today-light', phone, Palette.light, Brightness.light),
    ('tablet-today-eink', const Size(620, 827), Palette.eink, Brightness.light),
  ]) {
    testWidgets(name, (t) async {
      await shot(t, name, size, p, b, () {
        c.folder = todayFolder;
        return HomePage(controller: c, notebooks: notebooks, onSettings: () {}, now: DateTime(2026, 5, 4));
      }, withToday: true);
    });
  }

  for (final (name, size, p, b) in [
    ('desktop-projects-light', desk, Palette.light, Brightness.light),
    ('phone-projects-dark', phone, Palette.dark, Brightness.dark),
    ('phone-projects-light', phone, Palette.light, Brightness.light),
    ('tablet-projects-eink', const Size(620, 827), Palette.eink, Brightness.light),
  ]) {
    testWidgets(name, (t) async {
      await shot(t, name, size, p, b, () {
        c.folder = projectsFolder;
        return HomePage(controller: c, notebooks: notebooks, onSettings: () {});
      }, withToday: true, then: () async {
        await t.tap(find.byIcon(Icons.expand_more).first);
        await settle(t);
      });
    });
  }

  for (final (name, size, p, b) in [
    ('desktop-notebooks-light', desk, Palette.light, Brightness.light),
    ('phone-notebooks-dark', phone, Palette.dark, Brightness.dark),
    ('tablet-notebooks-eink', const Size(620, 827), Palette.eink, Brightness.light),
  ]) {
    testWidgets(name, (t) async {
      await shot(t, name, size, p, b, () {
        c.folder = onyxFolder;
        return HomePage(controller: c, notebooks: notebooks, onSettings: () {});
      }, withToday: true);
    });
  }

  for (final (name, p, folder) in [
    ('phone-folder-light', Palette.light, 'lya'),
    ('phone-folder-eink', Palette.eink, 'lya'),
    ('phone-notebooks-light', Palette.light, onyxFolder),
    ('phone-notebooks-eink', Palette.eink, onyxFolder),
    ('phone-today-eink', Palette.eink, todayFolder),
  ]) {
    testWidgets(name, (t) async {
      await shot(t, name, phone, p, Brightness.light, () {
        c.folder = folder;
        return HomePage(controller: c, notebooks: notebooks, onSettings: () {}, now: DateTime(2026, 5, 4));
      }, withToday: true);
    });
  }

  testWidgets('phone editor eink', (t) async {
    await shot(t, 'phone-editor-eink', phone, Palette.eink, Brightness.light,
        () => EditorPage(controller: c, path: 'lya/p1d.md', folder: 'lya', onSettings: () {}));
  });

  for (final (name, size, p, b) in [
    ('desktop-settings-light', desk, Palette.light, Brightness.light),
    ('phone-settings-dark', phone, Palette.dark, Brightness.dark),
  ]) {
    testWidgets(name, (t) async {
      await shot(t, name, size, p, b, () => SettingsPage(
          settings: Settings(owner: 'someone', repo: 'notes', notebooksRepo: 'notebooks', device: 'laptop'),
          tokens: MemoryTokenStore('t'),
          notesPath: '~/.local/share/easynote/notes',
          onSave: (_, _) async {}));
    });
  }

  testWidgets('desktop notebook', (t) async {
    await shot(t, 'desktop-notebook-light', desk, Palette.light, Brightness.light,
        () => NotebookPage(library: notebooks, entry: notebooks.latestDated!, page: 5));
    // Let the reader's timers end.
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  }, skip: Platform.environment['EASYNOTE_SAMPLE_PDF'] == null);

  for (final (name, size, p) in [('desktop-pages-light', desk, Palette.light), ('phone-pages-eink', phone, Palette.eink)]) {
    testWidgets(name, (t) async {
      await shot(t, name, size, p, Brightness.light,
          () => NotebookPage(library: notebooks, entry: notebooks.latestDated!, page: 5), then: () async {
        await t.tap(find.textContaining(' of '));
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        await settle(t);
      });
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    }, skip: Platform.environment['EASYNOTE_SAMPLE_PDF'] == null);
  }
}
