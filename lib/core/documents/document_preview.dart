// What of a document the app shows without handing its file to another
// app, by the rules of the web app.

import 'documents.dart';

/// How a file is shown.
enum PreviewKind { pdf, image, text }

/// The types the server hands out for looking at (`/preview`); everything
/// else it answers with 415.
const _kinds = {
  'application/pdf': PreviewKind.pdf,
  'image/png': PreviewKind.image,
  'image/jpeg': PreviewKind.image,
  'image/webp': PreviewKind.image,
  'text/plain': PreviewKind.text,
  'text/csv': PreviewKind.text,
};

/// How a file of the type [mime] is shown, or `null` for one the app only
/// hands on. Parameters do not count: `text/plain; charset=utf-8` is text.
PreviewKind? previewKindOf(String? mime) =>
    _kinds[(mime ?? '').split(';').first.trim().toLowerCase()];

/// Up to which size a file is loaded for looking at it without being asked:
/// the web app's bound for its thumbnails.
const previewMaxBytes = 10 * 1024 * 1024;

/// How much of a text the preview shows.
const previewTextChars = 20000;

/// Whether the preview of [document] loads by itself: its file lies on the
/// device ([held]), or its size is known and within [previewMaxBytes].
bool previewLoadsItself(HouseholdDocument document, {required bool held}) {
  final size = document.fileSize;
  return held || (size != null && size > 0 && size <= previewMaxBytes);
}

/// What the thumbnail of [document] is made of: its picture or the first
/// page of its PDF, made by the app, or `null` for none. Only for files the
/// server keeps itself (a third party's storage would be asked for the whole
/// file, for every card) and only with a known size within
/// [previewMaxBytes].
PreviewKind? thumbKindOf(HouseholdDocument document) {
  if (document.backend != 'local') return null;
  final kind = previewKindOf(document.mimeType);
  if (kind != PreviewKind.image && kind != PreviewKind.pdf) return null;
  final size = document.fileSize;
  if (size == null || size <= 0 || size > previewMaxBytes) return null;
  return kind;
}

/// Whether the DMS of [document] has a thumbnail the server passes on:
/// only Paperless does.
bool hasDmsThumb(HouseholdDocument document) =>
    document.dms == DmsLink.linked && document.dmsProvider == 'paperless';

/// Whether the server passes a thumbnail of [document] on, which its storage
/// has: a Paperless, or a Google Drive for pictures and PDFs (since
/// v2.104.0; an older server answers that there is none).
bool hasServerThumb(HouseholdDocument document) =>
    hasDmsThumb(document) ||
    (document.backend == 'google_drive' &&
        switch (previewKindOf(document.mimeType)) {
          PreviewKind.image || PreviewKind.pdf => true,
          _ => false,
        });

/// Whether [document] gets a thumbnail at all.
bool hasThumb(HouseholdDocument document) =>
    hasServerThumb(document) || thumbKindOf(document) != null;

/// Tells one state of a file from the next: a replaced file carries a new
/// `updated_at`, and with it a new thumbnail.
String thumbKeyOf(HouseholdDocument document) =>
    '${document.id}:${document.updatedAt?.toIso8601String() ?? ''}';
