import 'dart:convert';
import 'dart:io';

import '../documents/document_draft.dart' show documentNameMax;
import '../documents/document_types.dart';
import '../share/shared_content.dart';

// An appointment's attachment is a document in the documents area. The
// server takes a new file only, as a data URL, and files it itself; an
// attachment it holds can be taken off, and the document stays.

/// The types the server takes as an attachment of an appointment
/// (`ATTACHMENT_MIME` of the calendar routes). They differ from those of
/// the documents area: GIF yes, CSV no.
const eventAttachmentTypes = {
  'image/png',
  'image/jpeg',
  'image/webp',
  'image/gif',
  'application/pdf',
  'text/plain',
  'application/msword',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.ms-excel',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
};

/// Those a server takes besides since v2.104.0. An older one refuses them
/// only when the appointment is saved.
const _openDocumentTypes = {
  'application/vnd.oasis.opendocument.text',
  'application/vnd.oasis.opendocument.spreadsheet',
  'application/vnd.oasis.opendocument.presentation',
};

/// The types to choose from; [openDocument] is whether the server takes
/// those of OpenDocument.
Set<String> attachmentTypes({required bool openDocument}) => {
  ...eventAttachmentTypes,
  if (openDocument) ..._openDocumentTypes,
};

/// What a save does with the attachment.
sealed class AttachmentChange {
  const AttachmentChange();
}

/// Leaves it as the server has it.
final class KeepAttachment extends AttachmentChange {
  const KeepAttachment();
}

/// Files [file] and hangs it on the appointment, in place of one it had.
final class NewAttachment extends AttachmentChange {
  const NewAttachment(this.file);

  final SharedFile file;

  /// What the file is called: its own name, or the one of its path.
  String get name {
    final own = file.name.trim();
    if (own.isNotEmpty) return own;
    return file.path.split(Platform.pathSeparator).last;
  }

  String get type => uploadTypeOf(name, file.mime);
}

/// Takes the attachment off; the document stays.
final class RemoveAttachment extends AttachmentChange {
  const RemoveAttachment();
}

/// Why a file is not taken as an attachment.
enum AttachmentFault { type, size }

/// What is wrong with [file] as an attachment to a server that takes
/// [types], where something is; the size only where [maxSize] is known.
AttachmentFault? attachmentFault(
  SharedFile file, {
  Set<String> types = eventAttachmentTypes,
  int? maxSize,
}) {
  if (!types.contains(NewAttachment(file).type)) {
    return AttachmentFault.type;
  }
  if (maxSize != null && file.size > maxSize) return AttachmentFault.size;
  return null;
}

/// The words the web app files an attachment with: the folder, the name of
/// the document from the title and the file, and its description.
typedef AttachmentWords = ({
  String folder,
  String Function(String title, String file) name,
  String Function(String title) description,
});

/// The fields a save sends for [change] of an appointment called [title].
/// Reads a new file; a file that cannot be read throws
/// [FileSystemException].
Future<Map<String, dynamic>> attachmentFields(
  AttachmentChange change, {
  required String title,
  required AttachmentWords words,
}) async {
  switch (change) {
    case KeepAttachment():
      return const {};
    case RemoveAttachment():
      return const {'remove_attachment': true};
    case NewAttachment(:final file, :final name, :final type):
      final bytes = await File(file.path).readAsBytes();
      if (bytes.isEmpty) {
        throw FileSystemException('the file is empty', file.path);
      }
      final document = words.name(title, name);
      return {
        'attachment_name': name,
        'attachment_data': 'data:$type;base64,${base64Encode(bytes)}',
        'document_folder_name': words.folder,
        'document_name': document.length > documentNameMax
            ? document.substring(0, documentNameMax)
            : document,
        'document_description': words.description(title),
      };
  }
}
