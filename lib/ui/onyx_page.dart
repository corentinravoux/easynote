import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../format/today_list.dart';
import '../onyx/onyx_branch.dart';
import '../onyx/onyx_library.dart';
import '../look/look.dart';
import '../store/paths.dart';
import '../sync/remote_repo.dart';
import 'parts.dart';
import 'tiles.dart';

String notebookName(OnyxEntry e) {
  final base = e.path.split('/').last;
  return base.substring(0, base.length - 4);
}

String _day(DateTime d) => '${dayMonth(d)} ${d.year}';

/// A page of a notebook is white in every theme.
const _paper = Colors.white; // onelook: ok, white paper

String _size(int bytes) {
  final mb = bytes / (1024 * 1024);
  return '${mb < 10 ? mb.clamp(0.1, 10).toStringAsFixed(1) : mb.round()}\u00a0MB';
}

/// What to tell when a download failed.
String _problem(Exception e, {required String offline, required String what}) => switch (e) {
      AuthException() => 'GitHub refused the token. Check it in the settings.',
      RemoteException(offline: true) => offline,
      RemoteException(:final message) => '$what could not be downloaded: $message',
      FileSystemException(:final message) => '$what could not be saved: $message',
      _ => '$what could not be downloaded.',
    };

void openNotebook(BuildContext context, OnyxLibrary library, OnyxEntry e, {int? page}) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => NotebookPage(library: library, entry: e, page: page)));

/// One folder of handwritten notebooks, as on the tablet: its subfolders, then
/// its notebooks on their desk, latest first.
class OnyxView extends StatelessWidget {
  final OnyxLibrary library;

  /// Empty for the top level.
  final String folder;

  /// The way that leads to this folder.
  final Widget? above;
  final void Function(String folder) onOpenFolder;
  const OnyxView(
      {super.key, required this.library, required this.folder, this.above, required this.onOpenFolder});

  @override
  Widget build(BuildContext context) {
    final look = context.look, narrow = context.narrow, pad = pageSide(narrow);
    final folders = library.foldersIn(folder), entries = library.entriesIn(folder);
    final gap = narrow ? LookSpace.l : 28.0;
    return ColoredBox(
      color: look.desk,
      child: CustomScrollView(key: ValueKey(folder), slivers: [
        SliverToBoxAdapter(
          child: ColoredBox(
            color: look.ground,
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, 0, pad, narrow ? LookSpace.m : LookSpace.xl),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ?above,
                folder.isEmpty ? _Downloads(library) : Head(basenameOf(folder)),
                if (folders.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: narrow ? LookSpace.xs : 18),
                    child: FolderTiles([
                      for (final f in folders)
                        (
                          name: basenameOf(f),
                          about: switch (library.countUnder(f)) { 1 => '1 notebook', final n => '$n notebooks' },
                          onTap: () => onOpenFolder(f),
                          onMenu: null,
                        ),
                    ]),
                  ),
              ]),
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, narrow ? LookSpace.l : 28, pad, 96),
          sliver: SliverLayoutBuilder(builder: (context, box) {
            final columns = max(2, ((box.crossAxisExtent + gap) / (230 + gap)).ceil());
            final width = (box.crossAxisExtent - gap * (columns - 1)) / columns;
            final words = MediaQuery.textScalerOf(context).scale(LookText.body + LookText.small) * 1.4;
            return SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: gap,
                crossAxisSpacing: gap,
                mainAxisExtent: width * 1.2 + 10 + words.ceil(),
              ),
              itemCount: entries.length,
              itemBuilder: (context, i) => _Notebook(library, entries[i]),
            );
          }),
        ),
      ]),
    );
  }
}

/// How many notebooks are on this device, and the button that brings the rest.
class _Downloads extends StatelessWidget {
  final OnyxLibrary library;
  const _Downloads(this.library);

  @override
  Widget build(BuildContext context) {
    final narrow = context.narrow, total = library.entries.length, left = library.missing;
    final running = library.progress, error = running == null && left.isNotEmpty ? library.downloadError : null;
    final here = narrow && left.isNotEmpty ? 'here' : context.lookTouch ? 'on this device' : 'on this computer';

    final text = library.stopping
        ? 'Stopping after this notebook'
        : running != null
            ? 'Downloading ${running.done + 1} of ${running.total}'
            : left.isEmpty
                ? (total == 1 ? 'The notebook is $here' : 'All $total $here')
                : '${total - left.length} of $total $here';
    final button = running != null
        ? ElevatedButton(onPressed: library.stopping ? null : library.stopDownload, child: const Text('Stop'))
        : left.isNotEmpty
            ? ElevatedButton(
                onPressed: library.downloadAll,
                child: Text('Download ${left.length == total ? 'all' : 'the others'}, '
                    '${_size(left.fold(0, (n, e) => n + e.size))}'),
              )
            : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (narrow)
        // The tab already says where we are.
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(children: [
            Expanded(child: Text(text, style: context.quiet)),
            const SizedBox(width: LookSpace.m),
            ?button,
          ]),
        )
      else
        Head('Notebooks', note: text, actions: [?button]),
      if (running != null)
        Padding(
          padding: const EdgeInsets.only(top: LookSpace.m),
          child: LinearProgressIndicator(value: running.done / running.total),
        ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(top: LookSpace.s),
          child: Said(
            _problem(error,
                offline: 'No connection. ${left.length} of $total notebooks are not on this device yet.',
                what: 'The next notebook'),
            bad: true,
          ),
        ),
    ]);
  }
}

/// A notebook: its first page once it is on this device, an empty outline before.
class _Notebook extends StatelessWidget {
  final OnyxLibrary library;
  final OnyxEntry entry;
  const _Notebook(this.library, this.entry);

  @override
  Widget build(BuildContext context) {
    final look = context.look, words = context.words;
    final file = library.local(entry);
    final name = notebookName(entry);
    final date = dateInName(entry.path);
    final about = date != null
        ? _day(date)
        : entry.modified.year > 1970
            ? _day(entry.modified.toLocal())
            : '';
    // On white, a page needs an edge.
    final edge = file == null
        ? look.disabled
        : look.isFlat
            ? look.outline
            : null;
    return Semantics(
      button: true,
      label: file == null ? '$name, not on this device' : name,
      child: Press(
        grow: LookSpace.s,
        onTap: () => openNotebook(context, library, entry),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Container(
              width: double.infinity,
              alignment: Alignment.bottomLeft,
              color: file == null ? null : _paper,
              foregroundDecoration:
                  edge == null ? null : BoxDecoration(border: Border.all(color: edge, width: LookSize.outline)),
              child: file != null
                  ? _FirstPage(file)
                  : Padding(
                      padding: const EdgeInsets.all(LookSpace.l),
                      child: Text('${look.isFlat ? 'Not downloaded' : 'On the tablet only'}, ${_size(entry.size)}',
                          style: words.bodySmall),
                    ),
            ),
          ),
          const SizedBox(height: LookSpace.s),
          Text(name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: words.bodyMedium!.copyWith(fontWeight: LookWeight.strong)),
          if (about.isNotEmpty) Text(about, maxLines: 1, overflow: TextOverflow.ellipsis, style: words.bodySmall),
        ]),
      ),
    );
  }
}

class _FirstPage extends StatelessWidget {
  final File file;
  const _FirstPage(this.file);

  @override
  Widget build(BuildContext context) => PdfDocumentViewBuilder.file(
        file.path,
        key: ValueKey(file.path),
        loadingBuilder: (_) => const SizedBox.expand(),
        errorBuilder: (_, _, _) => const SizedBox.expand(),
        builder: (_, doc) => doc == null
            ? const SizedBox.expand()
            // As wide as the tile, and cut at the bottom.
            : LayoutBuilder(builder: (context, box) {
                final page = doc.pages.first;
                return ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: 0,
                    maxHeight: double.infinity,
                    child: SizedBox(
                      width: box.maxWidth,
                      height: box.maxWidth * page.height / page.width,
                      child: PdfPageView(
                          document: doc, pageNumber: 1, decoration: const BoxDecoration(color: _paper)),
                    ),
                  ),
                );
              }),
      );
}

/// One notebook, downloaded the first time it is opened. It opens where the
/// reading stopped, or on [page].
class NotebookPage extends StatefulWidget {
  final OnyxLibrary library;
  final OnyxEntry entry;
  final int? page;
  const NotebookPage({super.key, required this.library, required this.entry, this.page});

  @override
  State<NotebookPage> createState() => _NotebookPageState();
}

class _NotebookPageState extends State<NotebookPage> {
  File? _file;
  String? _error;
  int? _page, _pages;
  final _viewer = PdfViewerController();
  late final _start = widget.page ?? widget.library.pageOf(widget.entry);

  @override
  void initState() {
    super.initState();
    _file = widget.library.local(widget.entry);
    if (_file == null) _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    String? error;
    File? file;
    try {
      file = await widget.library.open(widget.entry);
    } on Exception catch (e) {
      error = _problem(e,
          offline: 'This notebook is not on this device yet. Connect once to download it.', what: 'The notebook');
    }
    if (mounted) {
      setState(() {
        _file = file;
        _error = error;
      });
    }
  }

  Future<void> _overview() async {
    final page = await Navigator.of(context).push<int>(MaterialPageRoute(
        builder: (_) => _Pages(_viewer.document, current: _page ?? _start)));
    if (page != null && mounted) {
      await _viewer.goToPage(
          pageNumber: page, anchor: PdfPageAnchor.top, duration: Duration.zero);
    }
  }

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    return Scaffold(
      backgroundColor: _file == null ? null : look.desk,
      appBar: AppBar(
        leading: const Back(),
        titleSpacing: LookSpace.xs,
        title: Text(notebookName(widget.entry)),
        actions: [
          if (_pages == 1)
            Text('1 page', style: context.quiet)
          else if (_pages != null)
            Tooltip(
              message: 'All pages',
              child: ElevatedButton(onPressed: _overview, child: Text('${_page ?? _start} of $_pages')),
            ),
          SizedBox(width: context.narrow ? LookSpace.m : LookSpace.xl),
        ],
      ),
      body: _file != null
          ? Center(
              // A page as wide as a large window would show three lines at a time.
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: PdfViewer.file(
                  _file!.path,
                  controller: _viewer,
                  initialPageNumber: _start,
                  params: PdfViewerParams(
                    backgroundColor: look.desk,
                    pageDropShadow: null,
                    pagePaintCallbacks: look.isFlat ? const [_edge] : null,
                    // The default, 0.2, is 11 pixels per notch of the wheel on Linux.
                    scrollByMouseWheel: 2,
                    interactionDelegateProvider: const PdfViewerScrollInteractionDelegateProviderPhysics(),
                    onViewerReady: (doc, _) => setState(() => _pages = doc.pages.length),
                    onPageChanged: (n) {
                      if (n == null || !mounted) return;
                      setState(() => _page = n);
                      widget.library.setPage(widget.entry, n);
                    },
                  ),
                ),
              ),
            )
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(LookSpace.xl),
                child: _error == null
                    ? Text('Downloading ${_size(widget.entry.size)}', style: context.quiet)
                    : LookEmpty('The notebook did not open',
                        text: _error!,
                        action: ElevatedButton(onPressed: _load, child: const Text('Try again'))),
              ),
            ),
    );
  }
}

/// On white, a page needs an edge.
void _edge(Canvas canvas, Rect page, PdfPage _) => canvas.drawRect(
    page,
    Paint()
      ..color = Look.eink.outline
      ..style = PaintingStyle.stroke);

/// Every page of a notebook, small; returns the one that is chosen.
class _Pages extends StatelessWidget {
  final PdfDocument document;
  final int current;
  const _Pages(this.document, {required this.current});

  @override
  Widget build(BuildContext context) {
    final look = context.look, first = document.pages.first;
    return Scaffold(
      backgroundColor: look.desk,
      appBar: AppBar(leading: const Back(), titleSpacing: LookSpace.xs, title: const Text('Pages')),
      body: LayoutBuilder(builder: (context, box) {
        final gap = context.narrow ? LookSpace.l : 28.0, side = pageSide(context.narrow);
        final label = MediaQuery.textScalerOf(context).scale(LookText.small) * 1.4 + 14;
        final room = box.maxWidth - 2 * side;
        final columns = ((room + gap) / (180 + gap)).floor().clamp(2, 7);
        final width = (room - gap * (columns - 1)) / columns;
        final height = width * first.height / first.width + label;
        // The page being read is in view.
        final row = (current - 1) ~/ columns;
        return GridView.builder(
          controller: ScrollController(initialScrollOffset: row * (height + gap)),
          padding: EdgeInsets.fromLTRB(side, LookSpace.xl, side, LookSpace.xxl),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns, mainAxisSpacing: gap, crossAxisSpacing: gap, mainAxisExtent: height),
          itemCount: document.pages.length,
          itemBuilder: (context, i) {
            final here = i + 1 == current;
            return Semantics(
              button: true,
              selected: here,
              label: 'Page ${i + 1}',
              onTap: () => Navigator.of(context).pop(i + 1),
              excludeSemantics: true,
              child: Press(
                grow: LookSpace.s,
                onTap: () => Navigator.of(context).pop(i + 1),
                child: Column(children: [
                  Expanded(
                    child: Container(
                      color: _paper,
                      foregroundDecoration: look.isFlat ? BoxDecoration(border: Border.all(color: look.outline)) : null,
                      child: PdfPageView(
                        document: document,
                        pageNumber: i + 1,
                        maximumDpi: 100,
                        decoration: const BoxDecoration(color: _paper),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: label,
                    child: Center(
                      // The page being read, on the grey of what is chosen; a page hides a frame drawn on it.
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: LookSpace.m, vertical: 2),
                        decoration: BoxDecoration(
                            color: here ? look.action : null, borderRadius: BorderRadius.circular(LookCorner.control)),
                        child: Text('${i + 1}',
                            style: context.words.bodySmall!.copyWith(
                                color: here ? look.onAction : null, fontWeight: here ? LookWeight.strong : null)),
                      ),
                    ),
                  ),
                ]),
              ),
            );
          },
        );
      }),
    );
  }
}
