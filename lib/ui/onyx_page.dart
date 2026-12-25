import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../format/today_list.dart';
import '../onyx/onyx_branch.dart';
import '../onyx/onyx_library.dart';
import '../store/paths.dart';
import '../sync/remote_repo.dart';
import 'cover.dart';
import 'theme.dart';

String notebookName(OnyxEntry e) {
  final base = e.path.split('/').last;
  return base.substring(0, base.length - 4);
}

String _day(DateTime d) => '${dayMonth(d)} ${d.year}';

String _size(int bytes) {
  final mb = bytes / (1024 * 1024);
  return mb < 10 ? '${mb.clamp(0.1, 10).toStringAsFixed(1)} MB' : '${mb.round()} MB';
}

/// What to tell when a download failed.
String _problem(Exception e, {required String offline, required String what}) => switch (e) {
      AuthException() => 'GitHub refused the token. Check it in the settings.',
      RemoteException(offline: true) => offline,
      RemoteException(:final message) => '$what could not be downloaded: $message',
      FileSystemException(:final message) => '$what could not be saved: $message',
      _ => '$what could not be downloaded.',
    };

void openNotebook(BuildContext context, OnyxLibrary library, OnyxEntry e, Covers covers, {int? page}) =>
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => NotebookPage(library: library, entry: e, cover: covers[parentOf(e.path)], page: page)));

/// One folder of handwritten notebooks, as on the tablet: its subfolders, then
/// its notebooks as covers, latest first.
class OnyxView extends StatelessWidget {
  final OnyxLibrary library;

  /// Empty for the top level.
  final String folder;
  final void Function(String folder) onOpenFolder;
  final double pad;
  final Covers covers;
  const OnyxView(
      {super.key,
      required this.library,
      required this.folder,
      required this.onOpenFolder,
      required this.pad,
      required this.covers});

  @override
  Widget build(BuildContext context) {
    final folders = library.foldersIn(folder);
    final entries = library.entriesIn(folder);
    return CustomScrollView(key: ValueKey(folder), slivers: [
      if (folder.isEmpty)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, 14, pad, 0),
          sliver: SliverToBoxAdapter(child: _Downloads(library)),
        ),
      if (folders.isNotEmpty)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, 16, pad, 4),
          sliver: SliverToBoxAdapter(
            child: FolderTiles([
              for (final f in folders)
                (
                  name: basenameOf(f),
                  about: switch (library.countUnder(f)) { 1 => '1 notebook', final n => '$n notebooks' },
                  cover: covers[f],
                  onTap: () => onOpenFolder(f),
                  onMenu: null,
                ),
            ]),
          ),
        ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(pad, 16, pad, 96),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 215,
            mainAxisSpacing: 14,
            crossAxisSpacing: 12,
            childAspectRatio: 0.72,
          ),
          itemCount: entries.length,
          itemBuilder: (context, i) => _Notebook(library, entries[i], covers),
        ),
      ),
    ]);
  }
}

/// How many notebooks are on this device, and the button that brings the rest.
class _Downloads extends StatelessWidget {
  final OnyxLibrary library;
  const _Downloads(this.library);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final total = library.entries.length;
    final left = library.missing;
    final running = library.progress;
    final error = library.downloadError;

    final String text;
    if (library.stopping) {
      text = 'Stopping after this notebook…';
    } else if (running != null) {
      text = 'Downloading ${running.done + 1} of ${running.total}…';
    } else if (error != null && left.isNotEmpty) {
      text = _problem(error,
          offline: 'No connection. ${left.length} of $total notebooks are not on this device yet.',
          what: 'The next notebook');
    } else if (left.isEmpty) {
      text = total == 1 ? 'The notebook is on this device.' : 'All $total notebooks are on this device.';
    } else {
      text = '${total - left.length} of $total notebooks on this device.';
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 10,
        children: [
          Semantics(
            liveRegion: running == null,
            child: Text.rich(
              TextSpan(children: [
                if (left.isEmpty)
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(Icons.offline_pin_outlined, size: 20, color: p.muted),
                    ),
                  ),
                TextSpan(text: text),
              ]),
              style: TextStyle(
                  fontSize: 15, height: 1.35, color: error != null && running == null ? p.accent : p.muted),
            ),
          ),
          if (running != null)
            OutlinedButton(onPressed: library.stopping ? null : library.stopDownload, child: const Text('Stop'))
          else if (left.isNotEmpty)
            FilledButton.icon(
              onPressed: library.downloadAll,
              icon: const Icon(Icons.download, size: 19),
              label: Text('Download all, ${_size(left.fold(0, (n, e) => n + e.size))}'),
            ),
        ],
      ),
      if (running != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: LinearProgressIndicator(
            value: running.done / running.total,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
    ]);
  }
}

/// A notebook: closed under its cover until it is on this device, then open on
/// its first page.
class _Notebook extends StatelessWidget {
  final OnyxLibrary library;
  final OnyxEntry entry;
  final Covers covers;
  const _Notebook(this.library, this.entry, this.covers);

  Cover get cover => covers[parentOf(entry.path)];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final file = library.local(entry);
    final name = notebookName(entry);
    final date = dateInName(entry.path);
    final about = date != null
        ? _day(date)
        : entry.modified.year > 1970
            ? _day(entry.modified.toLocal())
            : '';
    return CoverButton(
      cover: cover,
      label: file == null ? '$name, not on this device' : name,
      onTap: () => openNotebook(context, library, entry, covers),
      child: file == null ? _closed(p, name, about) : _open(p, file, name, about),
    );
  }

  Widget _closed(Palette p, String name, String about) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 26, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CoverLabel(name, about: about),
          const Spacer(),
          Align(
            // Away from the floating button.
            alignment: Alignment.bottomLeft,
            child: Container(
              decoration: BoxDecoration(
                color: p.label,
                borderRadius: BorderRadius.circular(20),
                border: p.flat ? Border.all(color: p.ink) : null,
              ),
              padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.download, size: 16, color: p.onLabel),
                const SizedBox(width: 4),
                Flexible(
                    child: Text(_size(entry.size),
                        maxLines: 1, style: TextStyle(fontSize: 13, height: 1.2, color: p.onLabel))),
              ]),
            ),
          ),
        ]),
      );

  Widget _open(Palette p, File file, String name, String about) {
    final on = cover.onBand(p);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: ColoredBox(color: Colors.white, child: _FirstPage(file))),
      CardBand(
        cover: cover,
        below: true,
        padding: const EdgeInsets.fromLTRB(12, 7, 12, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name, style: titleText(p, size: 16, color: on), maxLines: 1, overflow: TextOverflow.ellipsis),
          if (about.isNotEmpty)
            Text(about,
                style: TextStyle(fontSize: 13, height: 1.3, color: on), maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      ),
    ]);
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
                          document: doc, pageNumber: 1, decoration: const BoxDecoration(color: Colors.white)),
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
  final Cover cover;
  final int? page;
  const NotebookPage({super.key, required this.library, required this.entry, this.cover = Cover.loose, this.page});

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
        builder: (_) => _Pages(_viewer.document, current: _page ?? _start, cover: widget.cover)));
    if (page != null && mounted) {
      await _viewer.goToPage(
          pageNumber: page, anchor: PdfPageAnchor.top, duration: Duration.zero);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ground = widget.cover.band(p);
    final on = widget.cover.onBand(p);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: ground,
        foregroundColor: on,
        systemOverlayStyle: overlay(ground),
        title: Text(notebookName(widget.entry), style: titleText(p, size: 20, color: on)),
        bottom: p.flat
            ? PreferredSize(
                preferredSize: const Size.fromHeight(16),
                child: Container(
                  height: 16,
                  foregroundDecoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: p.ink))),
                  child: CustomPaint(painter: CoverPaint(widget.cover, p, scale: 0.7), size: Size.infinite),
                ),
              )
            : null,
        actions: [
          if (_pages != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton.icon(
                onPressed: _pages == 1 ? null : _overview,
                style: TextButton.styleFrom(foregroundColor: on, disabledForegroundColor: on),
                icon: _pages == 1 ? null : const Icon(Icons.grid_view_outlined, size: 18, semanticLabel: 'All pages,'),
                label: Text('${_page ?? _start} of $_pages', style: TextStyle(fontSize: 15, color: on)),
              ),
            ),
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
                    backgroundColor: p.desk,
                    pageDropShadow: null,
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
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error ?? 'Downloading ${_size(widget.entry.size)}…',
                      textAlign: TextAlign.center, style: noteText(p)),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    OutlinedButton(onPressed: _load, child: const Text('Try again')),
                  ],
                ]),
              ),
            ),
    );
  }
}

/// Every page of a notebook, small; returns the one that is chosen.
class _Pages extends StatelessWidget {
  final PdfDocument document;
  final int current;
  final Cover cover;
  const _Pages(this.document, {required this.current, required this.cover});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ground = cover.band(p), on = cover.onBand(p);
    final first = document.pages.first;
    return Scaffold(
      backgroundColor: p.desk,
      appBar: AppBar(
        backgroundColor: ground,
        foregroundColor: on,
        systemOverlayStyle: overlay(ground),
        title: Text('Pages', style: titleText(p, size: 20, color: on)),
      ),
      body: LayoutBuilder(builder: (context, box) {
        const gap = 14.0, label = 30.0;
        final columns = ((box.maxWidth - gap) / (190 + gap)).floor().clamp(2, 7);
        final width = (box.maxWidth - gap * (columns + 1)) / columns;
        final height = width * first.height / first.width + label;
        // The page being read is in view.
        final row = (current - 1) ~/ columns;
        return GridView.builder(
          controller: ScrollController(initialScrollOffset: row * (height + gap)),
          padding: const EdgeInsets.all(gap),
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
              child: RingInkWell(
                ring: p.ink,
                radius: BorderRadius.circular(corner),
                onTap: () => Navigator.of(context).pop(i + 1),
                child: Column(children: [
                  Expanded(
                    child: Container(
                      foregroundDecoration:
                          BoxDecoration(border: Border.all(color: here ? p.ink : p.border, width: here ? 3 : 1)),
                      color: Colors.white,
                      child: PdfPageView(
                        document: document,
                        pageNumber: i + 1,
                        maximumDpi: 100,
                        decoration: const BoxDecoration(color: Colors.white),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: label,
                    child: Center(
                      child: Text('${i + 1}',
                          style: TextStyle(
                              fontSize: 14, color: p.ink, fontWeight: here ? FontWeight.w700 : FontWeight.w400)),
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
