import 'dart:io';

import 'package:flutter/material.dart';

import '../app/settings.dart';
import '../format/today_list.dart' show dayMonth;
import '../onyx/onyx_uploader.dart';
import '../platform/onyx_job.dart';
import '../sync/github_remote.dart';
import '../sync/remote_repo.dart';
import 'theme.dart';

/// Where notes sync to, this device's name, and display options.
class SettingsPage extends StatefulWidget {
  final Settings settings;
  final TokenStore tokens;
  final String notesPath;
  final Future<void> Function(Settings settings, String? token) onSave;

  /// Result of the last upload of notebooks. Null where they are not sent
  /// from, that is anywhere but on Android.
  final File? onyxCache;
  final FileAccess access;

  const SettingsPage({
    super.key,
    required this.settings,
    required this.tokens,
    required this.notesPath,
    required this.onSave,
    this.onyxCache,
    this.access = const FileAccess(),
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final _owner = TextEditingController(text: widget.settings.owner);
  late final _repo = TextEditingController(text: widget.settings.repo);
  late final _books = TextEditingController(text: widget.settings.notebooksRepo);
  late final _branch = TextEditingController(text: widget.settings.branch);
  late final _device = TextEditingController(text: widget.settings.device);
  late final _notesDir = TextEditingController(text: widget.settings.notesDir ?? '');
  final _token = TextEditingController();
  late bool _eink = widget.settings.eink;
  late bool _sendOnyx = widget.settings.onyxDir != null;
  late final _onyxDir = TextEditingController(text: widget.settings.onyxDir ?? '/storage/emulated/0/note');
  late final AppLifecycleListener _back;
  String? _onyxState;
  OnyxResult? _onyxLast;
  bool _hasToken = false;
  bool _showToken = false;
  String? _test;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    widget.tokens.read().then((t) {
      if (mounted) setState(() => _hasToken = t != null && t.isNotEmpty);
    });
    // Back from the system page where access is given.
    _back = AppLifecycleListener(onResume: _checkOnyx);
    final cache = widget.onyxCache;
    if (cache != null) {
      _checkOnyx();
      OnyxUploader.last(cache).then((r) {
        if (mounted) setState(() => _onyxLast = r);
      });
    }
  }

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  /// Says whether the folder can be read and what is in it.
  Future<void> _checkOnyx() async {
    if (!_sendOnyx) return;
    String state;
    if (!await widget.access.granted()) {
      state = 'easynote may not read this folder yet. Allow access to all files in the page that opens.';
    } else {
      try {
        final n = (await OnyxUploader.pdfs(Directory(_onyxDir.text.trim()))).length;
        state = n == 0 ? 'No PDF in this folder yet.' : '$n PDF${n > 1 ? 's' : ''} in this folder.';
      } on FileSystemException {
        state = 'This folder does not exist.';
      }
    }
    if (mounted) setState(() => _onyxState = state);
  }

  Future<void> _toggleOnyx(bool on) async {
    setState(() => _sendOnyx = on);
    await _checkOnyx();
    if (on && !await widget.access.granted()) await widget.access.request();
  }

  Settings _collect() => Settings(
        owner: _owner.text.trim(),
        repo: _repo.text.trim(),
        notebooksRepo: _books.text.trim(),
        branch: _branch.text.trim().isEmpty ? 'main' : _branch.text.trim(),
        device: _device.text.trim(),
        eink: _eink,
        notesDir: _notesDir.text.trim().isEmpty ? null : _notesDir.text.trim(),
        onyxDir: widget.onyxCache == null
            ? widget.settings.onyxDir
            : _sendOnyx && _onyxDir.text.trim().isNotEmpty
                ? _onyxDir.text.trim()
                : null,
      );

  Future<void> _testConnection() async {
    setState(() {
      _testing = true;
      _test = null;
    });
    final s = _collect();
    final token = _token.text.trim().isNotEmpty ? _token.text.trim() : await widget.tokens.read();
    String result;
    if (!s.configured || token == null || token.isEmpty) {
      result = 'Fill in owner, repository and token first.';
    } else {
      try {
        await GithubRemote(owner: s.owner, repo: s.repo, branch: s.branch, token: token).headSha();
        result = 'Connected. ${s.owner}/${s.repo} on ${s.branch} is reachable.';
        final books = onyxBranch(s, token);
        if (books != null) {
          result += await books.head() == null
              ? ' ${s.owner}/${s.notebooksRepo} is not: check its name, and add it to the repositories of the token.'
              : ' So is ${s.owner}/${s.notebooksRepo}.';
        }
      } on AuthException {
        result = 'GitHub refused the token. Check that it has Contents read and write on this repository.';
      } on RemoteException catch (e) {
        result = e.offline ? 'No connection to GitHub.' : e.message;
      }
    }
    if (mounted) {
      setState(() {
        _testing = false;
        _test = result;
      });
    }
  }

  static String _describe(OnyxResult r) {
    String two(int n) => '$n'.padLeft(2, '0');
    final t = r.at.toLocal();
    return [
      'Last run: ${dayMonth(t)}, ${two(t.hour)}:${two(t.minute)}.',
      if (r.error != null) r.error!,
      if (r.sent.isNotEmpty || r.error == null) r.sent.isEmpty ? 'Nothing new to send.' : 'Sent: ${r.sent.join(', ')}.',
      if (r.waiting > 0) '${r.waiting} still being written, sent next time.',
      if (r.tooLarge.isNotEmpty) 'Too large to send (over 40 MB): ${r.tooLarge.join(', ')}.',
    ].join(' ');
  }

  Future<void> _save() async {
    final token = _token.text.trim();
    try {
      await widget.onSave(_collect(), token.isEmpty ? null : token);
      if (mounted) Navigator.of(context).pop();
    } on Exception catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Could not store the token in the system keyring: $e'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget field(String label, TextEditingController ctrl, {String? hint, String? help, bool obscure = false, Widget? suffix}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.ink)),
            const SizedBox(height: 6),
            TextField(
              controller: ctrl,
              obscureText: obscure,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(hintText: hint, suffixIcon: suffix),
            ),
            if (help != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(help, style: TextStyle(fontSize: 13, color: p.muted, height: 1.35)),
              ),
          ]),
        );

    Widget section(String title, List<Widget> children) => Padding(
          padding: const EdgeInsets.only(bottom: 28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: titleText(p, size: 20)),
            const SizedBox(height: 4),
            Container(height: 1.5, width: 48, color: p.accent),
            const SizedBox(height: 16),
            ...children,
          ]),
        );

    return Scaffold(
      appBar: AppBar(
        backgroundColor: p.desk,
        surfaceTintColor: Colors.transparent,
        foregroundColor: p.ink,
        title: Text('Settings', style: titleText(p, size: 20)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _save, child: const Text('Save settings')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                section('GitHub repository', [
                  Text(
                    'Notes sync to one private repository when the app opens and when you close a note. '
                    'Create the repository on github.com with a README, then a fine-grained token limited to it, '
                    'with the Contents permission set to read and write.',
                    style: TextStyle(fontSize: 14, color: p.muted, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  field('Owner', _owner, hint: 'your GitHub user name'),
                  field('Repository', _repo, hint: 'the private notes repository'),
                  field('Branch', _branch, hint: 'main'),
                  field('Notebooks repository', _books,
                      hint: 'optional',
                      help: 'A second private repository of the same owner, for handwritten notebooks sent by a tablet. '
                          'The token needs access to both.'),
                  field(
                    'Token',
                    _token,
                    obscure: !_showToken,
                    hint: _hasToken ? 'Stored in the keyring. Paste a new one to replace it.' : 'github_pat_…',
                    help: 'Kept in the system keyring, never in a file.',
                    suffix: IconButton(
                      tooltip: _showToken ? 'Hide token' : 'Show token',
                      icon: Icon(_showToken ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                      onPressed: () => setState(() => _showToken = !_showToken),
                    ),
                  ),
                  Row(children: [
                    OutlinedButton(
                      onPressed: _testing ? null : _testConnection,
                      child: Text(_testing ? 'Testing…' : 'Test connection'),
                    ),
                  ]),
                  if (_test != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(_test!, style: TextStyle(fontSize: 14, color: p.ink, height: 1.35)),
                    ),
                ]),
                section('This device', [
                  field('Device name', _device,
                      hint: Platform.isAndroid ? 'phone' : 'laptop',
                      help: 'Appears in commit messages and in the names of conflict copies.'),
                  if (!Platform.isAndroid)
                    field('Notes folder', _notesDir,
                        hint: widget.notesPath,
                        help: 'Where the note files live on this computer. Takes effect after a restart.'),
                ]),
                if (widget.onyxCache != null)
                  section('Handwritten notebooks', [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _sendOnyx,
                      onChanged: _toggleOnyx,
                      title: Text('Send notebooks', style: TextStyle(color: p.ink, fontWeight: FontWeight.w700)),
                      subtitle: Text(
                          'For a tablet whose note app exports PDFs. They go to the notebooks repository set above, '
                          'latest version only, and can be read on every device.',
                          style: TextStyle(color: p.muted)),
                    ),
                    if (_sendOnyx) ...[
                      const SizedBox(height: 12),
                      field('Folder of the PDFs', _onyxDir, help: _onyxState),
                      OutlinedButton(onPressed: _checkOnyx, child: const Text('Check folder')),
                      if (_onyxLast != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(_describe(_onyxLast!),
                              style: TextStyle(fontSize: 14, color: p.ink, height: 1.4)),
                        ),
                    ],
                  ]),
                section('Display', [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _eink,
                    onChanged: (v) => setState(() => _eink = v),
                    title: Text('E-ink mode', style: TextStyle(color: p.ink, fontWeight: FontWeight.w700)),
                    subtitle: Text('Black on white, no animations. For e-ink tablets.',
                        style: TextStyle(color: p.muted)),
                  ),
                ]),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}
