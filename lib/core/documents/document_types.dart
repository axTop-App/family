// The kinds of file the server knows, by the ending of the name.
const _typeByEnding = {
  'pdf': 'application/pdf',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'webp': 'image/webp',
  'txt': 'text/plain',
  'csv': 'text/csv',
  'doc': 'application/msword',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  // Since v2.104.0.
  'odt': 'application/vnd.oasis.opendocument.text',
  'ods': 'application/vnd.oasis.opendocument.spreadsheet',
  'odp': 'application/vnd.oasis.opendocument.presentation',
};

/// The kinds of file the server is known to take, for the chooser of the
/// system. What a server really takes is asked before the upload.
final documentUploadTypes = _typeByEnding.values.toSet().toList();

/// The MIME type to send a file under: what its ending says, since that is
/// what the server knows; otherwise what the device called it.
String uploadTypeOf(String fileName, String? mime) {
  final dot = fileName.lastIndexOf('.');
  final ending = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
  final named = mime == null || mime.isEmpty || mime == '*/*' ? null : mime;
  return _typeByEnding[ending] ?? named ?? 'application/octet-stream';
}
