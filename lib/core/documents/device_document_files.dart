import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'document_files.dart';

/// The files of documents in the private storage of the app.
DocumentFiles deviceDocumentFiles() => DocumentFiles(
  () async => Directory(
    p.join((await getApplicationSupportDirectory()).path, 'documents'),
  ),
);
