import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/controller.dart';
import '../../format/note.dart';
import '../../look/look.dart';
import '../../store/paths.dart';
import '../dialogs.dart';
import '../sync_badge.dart';
import '../parts.dart';
import 'editor_model.dart';
import 'item_row.dart';

/// Edit one note. Typing is written to disk after a second of rest; closing
/// the editor, Ctrl+S, or the app going to background saves and syncs.
class EditorPage extends StatefulWidget {
  final AppController controller;

  /// Null for a note that has no file yet.
  final String? path;

  /// Folder a new note is created in.
  final String folder;
  final VoidCallback onSettings;

  const EditorPage({
    super.key,
    required this.controller,
    required this.path,
    required this.folder,
    required this.onSettings,
  });

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _Row {
  final TextEditingController text;
  final FocusNode focus;
  _Row(String t) : text = TextEditingController(text: t), focus = FocusNode();
  void dispose() {
    text.dispose();
    focus.dispose();
  }
}

class _EditorPageState extends State<EditorPage> {
  AppController get c => widget.controller;

  String? _path;
  Note? _original;

  /// File text this editor started from or last wrote; see
  /// [AppController.saveNote].
  String? _basedOn;
  bool _loading = true;
  final _title = TextEditingController();
  final _titleFocus = FocusNode();
  late EditorModel _model;
  List<_Row> _rows = [];
  int _current = 0;

  bool _dirty = false;
  bool _savedLocally = false;
  bool _closed = false;
  Timer? _debounce;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _path = widget.path;
    _lifecycle = AppLifecycleListener(onHide: _flush, onPause: _flush);
    c.flushEditor = _flush;
    c.addListener(_onControllerChange);
    _load();
  }

  /// After a sync, show the newer version of this note if the user has not
  /// typed anything since it was opened or saved.
  Future<void> _onControllerChange() async {
    final path = _path;
    if (_loading || _dirty || path == null || _closed || _saving != null) return;
    final text = await c.store.readNote(path);
    if (text == null || text == _basedOn || _dirty || !mounted) return;
    final note = parseNote(text);
    final hadFocus = _rows.any((r) => r.focus.hasFocus);
    final caret = _rows.isEmpty ? 0 : _caret(_current.clamp(0, _rows.length - 1));
    setState(() {
      _basedOn = text;
      _original = note;
      _title.text = note.title;
      _model = EditorModel(note.lines);
      _rebuildRows(
          focus: hadFocus ? (index: _current.clamp(0, _model.lines.length - 1), caret: caret) : null);
    });
  }

  Future<void> _load() async {
    final path = _path;
    Note note;
    if (path != null) {
      _basedOn = await c.store.readNote(path);
      note = await c.load(path) ?? Note(title: '');
      _original = note;
    } else {
      note = Note(title: '');
    }
    _title.text = note.title;
    _model = EditorModel(note.lines);
    _rebuildRows();
    setState(() => _loading = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (path == null) {
        _titleFocus.requestFocus();
      } else if (note.lines.isEmpty) {
        _rows.first.focus.requestFocus();
      }
    });
  }

  void _rebuildRows({Focus2? focus}) {
    for (final r in _rows) {
      r.dispose();
    }
    _rows = [for (final l in _model.lines) _Row(l.text)];
    for (var i = 0; i < _rows.length; i++) {
      final idx = i;
      _rows[i].focus.addListener(() {
        if (_rows.length > idx && _rows[idx].focus.hasFocus) _current = idx;
      });
    }
    if (focus != null) {
      _current = focus.index;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || focus.index >= _rows.length) return;
        final r = _rows[focus.index];
        r.focus.requestFocus();
        r.text.selection = TextSelection.collapsed(offset: focus.caret.clamp(0, r.text.text.length));
      });
    }
  }

  void _changed() {
    _dirty = true;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 1), () => _save(push: false));
  }

  void _structural(Focus2? f) {
    if (f == null) return;
    setState(() => _rebuildRows(focus: f));
    _changed();
  }

  int _caret(int i) => _rows[i].text.selection.baseOffset.clamp(0, _rows[i].text.text.length);

  Note _currentNote() {
    final o = _original;
    final title = _title.text.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    return Note(
      title: title,
      lines: _model.saved,
      hasTitleLine: (o?.hasTitleLine ?? true) || title.isNotEmpty,
      trailingNewline: o?.trailingNewline ?? true,
    );
  }

  Future<void>? _saving;

  /// Saves run one after another, never overlapping.
  Future<void> _save({required bool push}) {
    final prev = _saving ?? Future.value();
    final next = prev.then((_) => _saveNow(push: push));
    _saving = next;
    return next.whenComplete(() {
      if (identical(_saving, next)) _saving = null;
    });
  }

  Future<void> _saveNow({required bool push}) async {
    _debounce?.cancel();
    if (_dirty) {
      _dirty = false;
      final note = _currentNote();
      // Write locally first and record what was written, then sync: typing
      // during the network round trip is compared against this text.
      if (_path == null) {
        _path = await c.saveNewNote(widget.folder, note, push: false);
      } else {
        _path = await c.saveNote(_path!, note, push: false, basedOn: _basedOn);
      }
      _basedOn = serializeNote(note);
      _savedLocally = _path != null;
      final notice = c.notice;
      if (notice != null && mounted) {
        c.notice = null;
        say(context, notice);
      }
    }
    if (push && _savedLocally) {
      _savedLocally = false;
      await c.sync();
    }
  }

  Future<void> _flush() => _save(push: true);

  Future<void> _close() async {
    if (_closed) return;
    _closed = true;
    await _flush();
  }

  @override
  void dispose() {
    if (c.flushEditor == _flush) c.flushEditor = null;
    c.removeListener(_onControllerChange);
    _debounce?.cancel();
    _lifecycle.dispose();
    _title.dispose();
    _titleFocus.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  RowKeys _keys(int i) => RowKeys(
        onEnter: () => _structural(_model.enter(i, _caret(i))),
        onBackspaceAtStart: () {
          if (i == 0 && _rows[0].text.text.isEmpty) {
            _titleFocus.requestFocus();
            return;
          }
          _structural(_model.backspaceAtStart(i));
        },
        onIndent: () => _structural(_model.indent(i, _caret(i))),
        onOutdent: () => _structural(_model.outdent(i, _caret(i))),
        onToggleCheckbox: () => _structural(_model.toggleCheckbox(i, _caret(i))),
        onUp: () => i == 0 ? _titleFocus.requestFocus() : _focusRow(i - 1, end: true),
        onDown: () => _focusRow(i + 1, end: false),
      );

  void _focusRow(int i, {required bool end}) {
    if (i < 0 || i >= _rows.length) return;
    final r = _rows[i];
    r.focus.requestFocus();
    r.text.selection = TextSelection.collapsed(offset: end ? r.text.text.length : 0);
  }

  Future<void> _moveTo() async {
    final path = _path;
    if (path == null) return;
    final dest = await pickFolder(context, folders: c.allFolders, current: parentOf(path));
    if (dest == null) return;
    await _save(push: false);
    final to = await c.moveNote(path, dest);
    setState(() => _path = to);
  }

  Future<void> _renameFile() async {
    final path = _path;
    if (path == null) return;
    await _save(push: false);
    final to = await c.moveNote(path, parentOf(path));
    setState(() => _path = to);
  }

  Future<void> _delete() async {
    final path = _path;
    final ok = await confirmDelete(
      context,
      title: 'Delete this note?',
      body: 'It disappears from every device at the next sync. Its history stays in the GitHub repo.',
      action: 'Delete note',
    );
    if (!ok || !mounted) return;
    _closed = true;
    _debounce?.cancel();
    if (path != null) await c.deleteNote(path);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final narrow = context.narrow;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _close();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).maybePop(),
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): _flush,
        },
        child: Scaffold(
          appBar: _bar(narrow),
          body: _loading
              ? const SizedBox.shrink()
              : Column(children: [
                  Expanded(child: _note(narrow)),
                  if (narrow) _toolbar(),
                ]),
        ),
      ),
    );
  }

  String get _folder => _path != null ? parentOf(_path!) : widget.folder;

  PreferredSizeWidget _bar(bool narrow) => AppBar(
        titleSpacing: LookSpace.xs,
        leading: const Back(tooltip: 'Close and save'),
        title: Text(
          _folder.isEmpty || _folder == recentFolder ? 'Notes' : _folder.replaceAll('/', ' / '),
          style: context.quiet,
        ),
        actions: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: narrow ? 160 : 280),
            child: ListenableBuilder(
              listenable: c,
              builder: (_, _) => SyncBadge(status: c.status, onSync: _flush, onSettings: widget.onSettings),
            ),
          ),
          SizedBox(width: narrow ? LookSpace.s : LookSpace.xl),
          if (!narrow) ..._itemButtons(),
          PopupMenuButton<String>(
            tooltip: 'More',
            padding: EdgeInsets.zero,
            popUpAnimationStyle: context.motion,
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (v) => switch (v) {
              'move' => _moveTo(),
              'rename' => _renameFile(),
              'delete' => _delete(),
              _ => null,
            },
            itemBuilder: (_) => [
              if (_path != null) const PopupMenuItem(value: 'move', child: Text('Move to folder…')),
              if (_path != null) const PopupMenuItem(value: 'rename', child: Text('Rename file after title')),
              PopupMenuItem(value: 'delete', child: Text('Delete note', style: TextStyle(color: context.look.bad))),
            ],
          ),
          const SizedBox(width: LookSpace.s),
        ],
      );

  List<Widget> _itemButtons() => [
        IconButton(
          tooltip: 'Checkbox (Ctrl+Enter)',
          icon: const Icon(Icons.check_box_outlined),
          onPressed: () => _structural(_model.toggleCheckbox(_current, _caret(_current))),
        ),
        IconButton(
          tooltip: 'Outdent (Shift+Tab)',
          icon: const Icon(Icons.format_indent_decrease_rounded),
          onPressed: () => _structural(_model.outdent(_current, _caret(_current))),
        ),
        IconButton(
          tooltip: 'Indent (Tab)',
          icon: const Icon(Icons.format_indent_increase_rounded),
          onPressed: () => _structural(_model.indent(_current, _caret(_current))),
        ),
      ];

  Widget _toolbar() => Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: context.look.line))),
        child: SafeArea(
          top: false,
          child: Row(children: [
            ..._itemButtons(),
            IconButton(
              tooltip: 'Delete item',
              icon: const Icon(Icons.backspace_outlined),
              onPressed: () {
                final i = _current;
                if (_rows.length <= 1) {
                  _rows[0].text.clear();
                  _model.setText(0, '');
                  _changed();
                  return;
                }
                _model.lines.removeAt(i);
                _structural((index: i == 0 ? 0 : i - 1, caret: 1 << 20));
              },
            ),
            const Spacer(),
            IconButton(
              tooltip: 'New item',
              icon: const Icon(Icons.keyboard_return_rounded),
              onPressed: () => _structural(_model.enter(_current, _caret(_current))),
            ),
          ]),
        ),
      );

  Widget _note(bool narrow) {
    final title = context.words.headlineMedium!;
    return ListView(
      padding: EdgeInsets.fromLTRB(pageSide(narrow), narrow ? LookSpace.xs : 28, pageSide(narrow), 48),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(
                controller: _title,
                focusNode: _titleFocus,
                style: title,
                maxLines: null,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => _changed(),
                onEditingComplete: () => _focusRow(0, end: false),
                decoration: bareField(hint: 'Title', hintStyle: title.copyWith(color: context.look.muted)),
              ),
              SizedBox(height: narrow ? LookSpace.s : LookSpace.l),
              for (var i = 0; i < _rows.length; i++)
                ItemRow(
                  key: ObjectKey(_rows[i]),
                  line: _model.lines[i],
                  controller: _rows[i].text,
                  focusNode: _rows[i].focus,
                  keys: _keys(i),
                  onChanged: (t) {
                    final f = _model.setText(i, t);
                    if (f != null) {
                      _structural(f);
                    } else {
                      _changed();
                    }
                  },
                  onChecked: (v) {
                    setState(() => _model.setChecked(i, v));
                    _changed();
                  },
                ),
              // Below the last line, a tap goes to its end.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _focusRow(_rows.length - 1, end: true),
                child: const SizedBox(height: 130),
              ),
            ]),
          ),
        ),
      ],
    );
  }
}
