import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/documents/document_opener.dart';
import '../../core/documents/document_preview.dart';
import '../../core/documents/documents.dart';
import '../../core/documents/pdf_pages.dart';
import '../../core/widgets/common.dart';
import 'documents_providers.dart';

/// What the page of a document needs to show its file.
class DocumentPreviewSource {
  const DocumentPreviewSource({
    required this.load,
    required this.pdf,
    required this.files,
  });

  /// The content, from the device or the server, kept nowhere.
  final Future<FetchedBytes> Function() load;
  final PdfPages pdf;
  final PreviewFiles files;
}

/// How wide a page of a PDF is drawn for a screen [context] stands on: its
/// pixels, within what still reads and what the device still draws fast.
int pdfPixelWidth(BuildContext context) {
  final media = MediaQuery.of(context);
  return (media.size.width * media.devicePixelRatio).round().clamp(600, 1600);
}

enum _Stage { idle, loading, shown, failed }

/// The preview of a document on its page: the picture, the first page of
/// the PDF or the beginning of the text. A tap on picture or page opens
/// it full screen.
class DocumentPreviewBox extends StatefulWidget {
  const DocumentPreviewBox({
    super.key,
    required this.document,
    required this.held,
    required this.source,
    this.onShare,
  });

  final HouseholdDocument document;

  /// Whether the device holds the file.
  final bool held;
  final DocumentPreviewSource source;

  /// Hands the file on, from the full screen; `null` where that is not
  /// offered.
  final VoidCallback? onShare;

  @override
  State<DocumentPreviewBox> createState() => _DocumentPreviewBoxState();
}

class _DocumentPreviewBoxState extends State<DocumentPreviewBox> {
  var _stage = _Stage.idle;

  /// Why there is no preview; `null` with [_Stage.failed] for a file that
  /// came but cannot be shown.
  DocumentFailure? _failure;
  Uint8List? _picture;
  String? _text;
  var _textCut = false;
  PdfPage? _page;

  /// The PDF as a file, and whether it was laid down for the preview only.
  File? _file;
  var _parked = false;

  /// Counts the loads: an answer to an earlier one is dropped.
  var _round = 0;

  PreviewKind? get _kind => previewKindOf(widget.document.mimeType);

  @override
  void initState() {
    super.initState();
    if (previewLoadsItself(widget.document, held: widget.held)) {
      // The width of the screen is known only after the first frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _stage == _Stage.idle) unawaited(_load());
      });
    }
  }

  @override
  void didUpdateWidget(DocumentPreviewBox old) {
    super.didUpdateWidget(old);
    // Another file under the same document: what stands there is stale.
    if (thumbKeyOf(old.document) == thumbKeyOf(widget.document)) return;
    _round++;
    _forget();
    _stage = _Stage.idle;
    if (previewLoadsItself(widget.document, held: widget.held)) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _round++;
    _forget();
    super.dispose();
  }

  void _forget() {
    final file = _file;
    if (file != null && _parked) unawaited(widget.source.files.drop(file));
    _file = null;
    _parked = false;
    _picture = null;
    _text = null;
    _page = null;
    _failure = null;
  }

  Future<void> _load() async {
    final kind = _kind;
    if (kind == null || _stage == _Stage.loading) return;
    final round = ++_round;
    final source = widget.source;
    final width = pdfPixelWidth(context);
    setState(() => _stage = _Stage.loading);
    final got = await source.load();
    if (!mounted || round != _round) return;
    final bytes = got.bytes;
    if (bytes == null) {
      setState(() {
        _failure = got.failure ?? DocumentFailure.refused;
        _stage = _Stage.failed;
      });
      return;
    }
    switch (kind) {
      case PreviewKind.image:
        setState(() {
          _picture = bytes;
          _stage = _Stage.shown;
        });
      case PreviewKind.text:
        final text = utf8.decode(bytes, allowMalformed: true);
        setState(() {
          _textCut = text.length > previewTextChars;
          _text = _textCut ? text.substring(0, previewTextChars) : text;
          _stage = _Stage.shown;
        });
      case PreviewKind.pdf:
        File? file = got.file;
        final parked = file == null;
        PdfPage? page;
        try {
          file ??= await source.files.park(bytes);
          page = await source.pdf.render(file.path, 0, width);
        } on FileSystemException {
          page = null;
        }
        if (!mounted || round != _round || page == null) {
          if (parked && file != null) unawaited(source.files.drop(file));
          if (mounted && round == _round) {
            setState(() => _stage = _Stage.failed);
          }
          return;
        }
        setState(() {
          _file = file;
          _parked = parked;
          _page = page;
          _stage = _Stage.shown;
        });
    }
  }

  void _enlarge() {
    final picture = _picture;
    final file = _file;
    final page = _page;
    if (picture == null && (file == null || page == null)) return;
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (context) => DocumentViewerScreen(
            title: widget.document.name,
            picture: picture,
            pdfPath: file?.path,
            firstPage: page,
            pdf: widget.source.pdf,
            onShare: widget.onShare,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final ground = theme.colorScheme.surfaceContainerHighest;

    Widget framed(Widget child) => Semantics(
      button: true,
      label: l.documentPreviewEnlarge,
      child: Material(
        color: ground,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('preview picture'),
          onTap: _enlarge,
          // As tall as the picture, up to a bound: a box that fills the
          // bound leaves bars over and under a wide picture.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 420),
            child: child,
          ),
        ),
      ),
    );

    // Until the picture is read the box keeps a height: it would jump
    // open otherwise.
    Widget decoded(BuildContext context, Widget child, int? frame, bool sync) =>
        sync || frame != null ? child : const SizedBox(height: 160);

    Widget unreadable() => Padding(
      padding: const EdgeInsets.all(24),
      child: Text(l.documentPreviewFailed, style: TextStyle(color: muted)),
    );

    final Widget body;
    switch (_stage) {
      case _Stage.idle:
        body = Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            key: const ValueKey('preview load'),
            onPressed: () => unawaited(_load()),
            icon: const Icon(Icons.visibility_outlined),
            label: Text(l.documentPreviewLoad),
          ),
        );
      case _Stage.loading:
        body = Container(
          key: const ValueKey('preview loading'),
          height: 160,
          decoration: BoxDecoration(
            color: ground,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: const CircularProgressIndicator(),
        );
      case _Stage.failed:
        final failure = _failure;
        body = Row(
          key: const ValueKey('preview failed'),
          children: [
            Icon(Icons.visibility_off_outlined, color: muted),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                failure == null
                    ? l.documentPreviewFailed
                    : documentFailureText(l, failure),
                style: TextStyle(color: muted),
              ),
            ),
          ],
        );
      case _Stage.shown:
        final picture = _picture;
        final page = _page;
        final text = _text;
        if (picture != null) {
          body = framed(
            Image.memory(
              picture,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              semanticLabel: widget.document.name,
              frameBuilder: decoded,
              errorBuilder: (context, error, stack) => unreadable(),
            ),
          );
        } else if (page != null) {
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              framed(
                Image.memory(
                  page.png,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  frameBuilder: decoded,
                  errorBuilder: (context, error, stack) => unreadable(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  l.documentPdfPageLabel(1, page.pages),
                  key: const ValueKey('preview pages'),
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ),
            ],
          );
        } else {
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                constraints: const BoxConstraints(maxHeight: 260),
                decoration: BoxDecoration(
                  color: ground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(
                    text ?? '',
                    key: const ValueKey('preview text'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ),
              if (_textCut)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    l.documentPreviewTextCut,
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ),
            ],
          );
        }
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: body,
    );
  }
}

/// A picture or a PDF over the whole screen: the picture to zoom into, the
/// PDF with all its pages.
class DocumentViewerScreen extends StatelessWidget {
  const DocumentViewerScreen({
    super.key,
    required this.title,
    required this.pdf,
    this.picture,
    this.pdfPath,
    this.firstPage,
    this.onShare,
  });

  final String title;
  final PdfPages pdf;

  /// The picture; `null` for a PDF.
  final Uint8List? picture;

  /// Where the PDF lies, and its first page, drawn already.
  final String? pdfPath;
  final PdfPage? firstPage;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final picture = this.picture;
    final path = pdfPath;
    final first = firstPage;
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (onShare != null)
            IconButton(
              tooltip: l.documentShare,
              icon: const Icon(Icons.share_outlined),
              onPressed: onShare,
            ),
        ],
      ),
      body: picture != null
          ? InteractiveViewer(
              maxScale: 6,
              child: Center(
                child: Image.memory(
                  picture,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  semanticLabel: title,
                  errorBuilder: (context, error, stack) =>
                      Text(l.documentPreviewFailed),
                ),
              ),
            )
          : path == null || first == null
          ? Center(child: Text(l.documentPreviewFailed))
          : InteractiveViewer(
              maxScale: 5,
              child: ListView.builder(
                padding: const EdgeInsets.all(8),
                itemCount: first.pages,
                itemBuilder: (context, index) => _PdfSheet(
                  key: ValueKey('pdf page $index'),
                  path: path,
                  index: index,
                  total: first.pages,
                  drawn: index == 0 ? first : null,
                  // Not yet drawn: taken to be shaped like the first.
                  shape: first.width / first.height,
                  pdf: pdf,
                ),
              ),
            ),
    );
  }
}

/// One page of a PDF, drawn when it comes into view.
class _PdfSheet extends StatefulWidget {
  const _PdfSheet({
    super.key,
    required this.path,
    required this.index,
    required this.total,
    required this.shape,
    required this.pdf,
    this.drawn,
  });

  final String path;
  final int index;
  final int total;
  final double shape;
  final PdfPages pdf;
  final PdfPage? drawn;

  @override
  State<_PdfSheet> createState() => _PdfSheetState();
}

class _PdfSheetState extends State<_PdfSheet> {
  late PdfPage? _page = widget.drawn;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    if (_page != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_draw());
    });
  }

  Future<void> _draw() async {
    final page = await widget.pdf.render(
      widget.path,
      widget.index,
      pdfPixelWidth(context),
    );
    if (!mounted) return;
    setState(() {
      _page = page;
      _failed = page == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final page = _page;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AspectRatio(
        aspectRatio: page == null ? widget.shape : page.width / page.height,
        child: ColoredBox(
          color: Colors.white,
          child: page != null
              ? Image.memory(
                  page.png,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  semanticLabel: l.documentPdfPageLabel(
                    widget.index + 1,
                    widget.total,
                  ),
                )
              : Center(
                  child: _failed
                      ? Text(
                          l.documentPdfPageError,
                          style: const TextStyle(color: Colors.black87),
                        )
                      : const CircularProgressIndicator(),
                ),
        ),
      ),
    );
  }
}
