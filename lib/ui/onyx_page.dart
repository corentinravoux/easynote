import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../format/today_list.dart';
import '../onyx/onyx_branch.dart';
import '../onyx/onyx_library.dart';
import '../store/paths.dart';
import '../sync/remote_repo.dart';
import 'note_grid.dart';
import 'theme.dart';

String notebookName(OnyxEntry e) {
  final base = e.path.split('/').last;
  return base.substring(0, base.length - 4);
}

String _day(DateTime d) => '${dayMonth(d)} ${d.year}';

String _size(int bytes) => '${(bytes / (1024 * 1024)).clamp(0.1, double.infinity).toStringAsFixed(1)} MB';

void openNotebook(BuildContext context, OnyxLibrary library, OnyxEntry e) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => NotebookPage(library: library, entry: e)));

/// One folder of handwritten notebooks, as on the tablet: its subfolders, then
/// its notebooks as covers, latest first.
class OnyxView extends StatelessWidget {
  final OnyxLibrary library;

  /// Empty for the top level.
  final String folder;
  final void Function(String folder) onOpenFolder;
  final double pad;
  const OnyxView(
      {super.key, required this.library, required this.folder, required this.onOpenFolder, required this.pad});

  @override
  Widget build(BuildContext context) {
    final folders = library.foldersIn(folder);
    final entries = library.entriesIn(folder);
    return CustomScrollView(key: ValueKey(folder), slivers: [
      if (folders.isNotEmpty)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, 14, pad, 6),
          sliver: SliverToBoxAdapter(
            child: Wrap(spacing: 10, runSpacing: 10, children: [
              for (final f in folders)
                FolderTab(name: basenameOf(f), count: library.countUnder(f), onTap: () => onOpenFolder(f)),
            ]),
          ),
        ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(pad, 14, pad, 96),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 210,
            mainAxisSpacing: 20,
            crossAxisSpacing: 16,
            childAspectRatio: 0.62,
          ),
          itemCount: entries.length,
          itemBuilder: (context, i) => _Cover(library, entries[i]),
        ),
      ),
    ]);
  }
}

class _Cover extends StatelessWidget {
  final OnyxLibrary library;
  final OnyxEntry entry;
  const _Cover(this.library, this.entry);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final file = library.local(entry);
    final date = dateInName(entry.path);
    final about = date != null
        ? _day(date)
        : entry.modified.year > 1970
            ? 'Changed ${_day(entry.modified.toLocal())}'
            : '';
    return Semantics(
      button: true,
      label: notebookName(entry),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openNotebook(context, library, entry),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Material(
              color: p.card,
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(2), right: Radius.circular(8)),
                side: BorderSide(color: p.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => openNotebook(context, library, entry),
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(width: 7, color: p.accent),
                  Expanded(child: file != null ? _FirstPage(file) : _blank(p)),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(notebookName(entry), style: titleText(p, size: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(about, style: TextStyle(fontSize: 13, color: p.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      ),
    );
  }

  /// Not on this device yet.
  Widget _blank(Palette p) => CustomPaint(
        painter: RuledPaper(p.rule, top: 14),
        child: Align(
          alignment: Alignment.bottomRight,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.cloud_download_outlined, size: 16, color: p.muted),
              const SizedBox(width: 5),
              Flexible(
                child: Text(_size(entry.size),
                    maxLines: 1, style: TextStyle(fontSize: 12.5, color: p.muted)),
              ),
            ]),
          ),
        ),
      );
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
            : ColoredBox(
                color: Colors.white,
                child: PdfPageView(document: doc, pageNumber: 1, decoration: const BoxDecoration(color: Colors.white)),
              ),
      );
}

/// One notebook, downloaded the first time it is opened.
class NotebookPage extends StatefulWidget {
  final OnyxLibrary library;
  final OnyxEntry entry;
  const NotebookPage({super.key, required this.library, required this.entry});

  @override
  State<NotebookPage> createState() => _NotebookPageState();
}

class _NotebookPageState extends State<NotebookPage> {
  File? _file;
  String? _error;
  int? _page, _pages;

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
    } on AuthException {
      error = 'GitHub refused the token. Check it in the settings.';
    } on RemoteException catch (e) {
      error = e.offline
          ? 'This notebook is not on this device yet. Connect once to download it.'
          : 'The notebook could not be downloaded: ${e.message}';
    } on FileSystemException catch (e) {
      error = 'The notebook could not be saved: ${e.message}';
    }
    if (mounted) {
      setState(() {
        _file = file;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: p.desk,
        surfaceTintColor: Colors.transparent,
        foregroundColor: p.ink,
        title: Text(notebookName(widget.entry), style: titleText(p, size: 20)),
        actions: [
          if (_pages != null)
            Padding(
              padding: const EdgeInsets.only(right: 20),
              child: Text('${_page ?? 1} of $_pages', style: TextStyle(fontSize: 14.5, color: p.muted)),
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
                  params: PdfViewerParams(
                    backgroundColor: p.desk,
                    pageDropShadow: null,
                    // The default, 0.2, is 11 pixels per notch of the wheel on Linux.
                    scrollByMouseWheel: 2,
                    interactionDelegateProvider: const PdfViewerScrollInteractionDelegateProviderPhysics(),
                    onViewerReady: (doc, _) => setState(() => _pages = doc.pages.length),
                    onPageChanged: (n) => setState(() => _page = n),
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
