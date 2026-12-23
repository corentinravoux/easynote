import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app/controller.dart';
import 'app/settings.dart';
import 'onyx/onyx_branch.dart';
import 'onyx/onyx_library.dart';
import 'platform/onyx_job.dart';
import 'platform/widget_bridge.dart';
import 'store/local_store.dart';
import 'sync/github_remote.dart';
import 'ui/home_page.dart';
import 'ui/settings_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dataDir = await getApplicationSupportDirectory();
  final settingsFile = File('${dataDir.path}/settings.json');
  final settings = await Settings.load(settingsFile);
  if (settings.device.isEmpty) {
    settings.device = Platform.isAndroid ? 'android' : Platform.localHostname;
  }
  final defaultNotes = '${dataDir.path}/notes';
  final store = await LocalStore.open(
    Directory(settings.notesDir ?? defaultNotes),
    File('${dataDir.path}/sync_state.json'),
  );
  final tokens = SecureTokenStore();
  String? token;
  try {
    token = await tokens.read();
  } on Exception {
    token = null;
  }
  runApp(EasyNoteApp(
    dataDir: dataDir,
    store: store,
    settings: settings,
    settingsFile: settingsFile,
    tokens: tokens,
    initialToken: token,
    defaultNotesPath: defaultNotes,
  ));
}

class EasyNoteApp extends StatefulWidget {
  final Directory dataDir;
  final LocalStore store;
  final Settings settings;
  final File settingsFile;
  final TokenStore tokens;
  final String? initialToken;
  final String defaultNotesPath;

  const EasyNoteApp({
    super.key,
    required this.dataDir,
    required this.store,
    required this.settings,
    required this.settingsFile,
    required this.tokens,
    required this.initialToken,
    required this.defaultNotesPath,
  });

  @override
  State<EasyNoteApp> createState() => _EasyNoteAppState();
}

class _EasyNoteAppState extends State<EasyNoteApp> {
  final _nav = GlobalKey<NavigatorState>();
  final _home = GlobalKey<HomePageState>();
  final _bridge = WidgetBridge();
  late Settings _settings = widget.settings;
  late String? _token = widget.initialToken;
  late final AppController _c;
  late final OnyxLibrary _notebooks;
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<Uri>? _launches;
  late final Timer _refresh;
  DateTime _seen = DateTime.now();

  @override
  void initState() {
    super.initState();
    _c = AppController(
      store: widget.store,
      remoteFactory: _remote,
      device: _settings.device,
      remoteId: () => _settings.configured
          ? '${_settings.owner}/${_settings.repo}@${_settings.branch}'
          : null,
    );
    _notebooks = OnyxLibrary(Directory('${widget.dataDir.path}/notebooks'), () {
      final r = _remote(timeout: const Duration(minutes: 5));
      return r == null ? null : GithubOnyxBranch(r);
    });
    _c.onSynced = _notebooks.refresh;
    _c.addListener(() => _bridge.update(_c.recent()));
    _lifecycle = AppLifecycleListener(
      onResume: _onResume,
      onExitRequested: _beforeExit,
    );
    // A window left open still gets the list and notes of other devices.
    _refresh = Timer.periodic(const Duration(minutes: 30), (_) {
      if (_c.flushEditor == null) _c.sync();
    });
    scheduleOnyxJob(_settings.onyxDir != null);
    _sendNotebooks();
    Future.wait([_c.reload(), _notebooks.load()]).then((_) {
      _c.folder = _c.homeFolder;
      // Widget taps are handled once the notes are loaded, so a cold start
      // from the widget can open the note it names.
      _launches = _bridge.launches().listen(_onLaunch);
      _c.sync();
      if (!_settings.configured) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _openSettings());
      }
    });
  }

  /// The first time the app is looked at on a new day, it shows Today.
  void _onResume() {
    final now = DateTime.now();
    final newDay = !DateUtils.isSameDay(now, _seen);
    if (newDay && _c.flushEditor == null && _c.query.isEmpty) _c.folder = _c.homeFolder;
    _seen = now;
    if (Platform.isAndroid || (newDay && _c.flushEditor == null)) _c.sync();
    _sendNotebooks();
  }

  int _sendRun = 0;
  Future<void> _sending = Future.value();
  Timer? _sendAgain;
  final _toldTooLarge = <String>{};

  /// Send what the tablet's note app has exported since the last time. A new
  /// call stops the run under way after its current file and takes over, so
  /// changed settings apply at once.
  Future<void> _sendNotebooks({int retries = 3}) {
    if (!Platform.isAndroid) return Future.value();
    _sendAgain?.cancel();
    final id = ++_sendRun;
    final before = _sending;
    return _sending = () async {
      await before;
      if (id != _sendRun) return;
      final r = await onyxUploader(widget.dataDir, _settings, _token, cancelled: () => id != _sendRun)?.run();
      if (r == null || !mounted) return;
      if (r.sent.isNotEmpty) await _notebooks.refresh();
      // A notebook closed a moment ago is still being exported.
      if (r.waiting > 0 && retries > 0 && id == _sendRun) {
        _sendAgain = Timer(const Duration(seconds: 65), () => _sendNotebooks(retries: retries - 1));
      }
      final tooLarge = r.tooLarge.where(_toldTooLarge.add).toList();
      final context = _nav.currentContext;
      if (tooLarge.isNotEmpty && context != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Too large to send (over 40 MB): ${tooLarge.join(', ')}')));
      }
    }()
        .catchError((Object _) {});
  }

  GithubRemote? _remote({Duration timeout = const Duration(seconds: 20)}) {
    final t = _token;
    if (!_settings.configured || t == null || t.isEmpty) return null;
    return GithubRemote(owner: _settings.owner, repo: _settings.repo, branch: _settings.branch, token: t, timeout: timeout);
  }

  Future<AppExitResponse> _beforeExit() async {
    try {
      final flush = _c.flushEditor;
      await (flush != null ? flush() : _c.sync()).timeout(const Duration(seconds: 10));
    } on TimeoutException {
      // Unsynced edits are on disk and go out at the next start.
    }
    return AppExitResponse.exit;
  }

  void _onLaunch(Uri uri) {
    final home = _home.currentState;
    if (home == null) return;
    _nav.currentState?.popUntil((r) => r.isFirst);
    if (uri.host == 'open') {
      final path = uri.queryParameters['path'];
      if (path != null && _c.summary(path) != null) home.openNote(path);
    } else if (uri.host == 'new') {
      home.openNote(null, folder: '');
    }
  }

  Future<void> _openSettings() async {
    await _nav.currentState?.push(MaterialPageRoute(
      builder: (_) => SettingsPage(
        settings: _settings,
        tokens: widget.tokens,
        notesPath: widget.defaultNotesPath,
        onSave: _saveSettings,
        onyxCache: Platform.isAndroid ? onyxCache(widget.dataDir) : null,
      ),
    ));
  }

  Future<void> _saveSettings(Settings s, String? token) async {
    if (token != null) {
      await widget.tokens.write(token);
      _token = token;
    }
    if (s.device.isEmpty) s.device = _settings.device;
    await s.save(widget.settingsFile);
    setState(() => _settings = s);
    _c.device = s.device;
    await scheduleOnyxJob(s.onyxDir != null);
    _sendNotebooks();
    await _c.sync();
  }

  @override
  void dispose() {
    _launches?.cancel();
    _lifecycle.dispose();
    _refresh.cancel();
    _sendAgain?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _nav,
      title: 'easynote',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(_settings.eink ? Palette.eink : Palette.light, Brightness.light),
      darkTheme: buildTheme(_settings.eink ? Palette.eink : Palette.dark, _settings.eink ? Brightness.light : Brightness.dark),
      home: HomePage(key: _home, controller: _c, notebooks: _notebooks, onSettings: _openSettings),
    );
  }
}
