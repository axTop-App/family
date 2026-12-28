import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_providers.dart';
import '../areas/area_store.dart';

/// Where the photos of the contacts are kept, one row each: the contact,
/// the state of the contact the photo was read at, and the bytes.
const contactPhotosArea = 'contact_photos';

/// How many photos one run reads; the rest follows with the next ones.
const contactPhotosPerRun = 20;

bool _hasPhoto(Map<String, dynamic> contact) =>
    contact['has_photo'] == true || contact['has_photo'] == 1;

/// Brings the photos in line with the contacts the server [listed]: one
/// whose contact changed or that is new is read (`GET /contacts/:id/photo`),
/// one whose contact has none any more goes. A photo that cannot be read
/// just now stays as it was; a refusal of the account is passed on.
Future<void> pullContactPhotos(
  ApiClient api,
  AreaStore store,
  List<Map<String, dynamic>> listed,
) async {
  final held = {
    for (final row in await store.read(contactPhotosArea)) '${row['id']}': row,
  };
  final wanted = <String>{};
  var read = 0;
  for (final contact in listed) {
    final id = contact['id'];
    if (id is! int || !_hasPhoto(contact)) continue;
    wanted.add('$id');
    final state = '${contact['updated_at'] ?? ''}';
    if (held['$id']?['at'] == state || read >= contactPhotosPerRun) continue;
    read++;
    try {
      final bytes = await api.getBytes('/contacts/$id/photo');
      if (bytes.isEmpty) continue;
      await store.put(contactPhotosArea, '$id', {
        'id': id,
        'at': state,
        'data': base64Encode(bytes),
      });
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized ||
          e.kind == ApiErrorKind.forbidden) {
        rethrow;
      }
      // No photo after all, or one the server cannot read: none is shown.
      if (e.kind == ApiErrorKind.notFound || e.kind == ApiErrorKind.rejected) {
        await store.remove(contactPhotosArea, '$id');
      }
    }
  }
  for (final id in held.keys) {
    if (!wanted.contains(id)) await store.remove(contactPhotosArea, id);
  }
}

/// The photos of the contacts by their number, as last read. Made anew only
/// when the rows change, so the same photo stays the same bytes.
final contactPhotosProvider = Provider<Map<int, Uint8List>>((ref) {
  final rows = ref.watch(areaRowsProvider(contactPhotosArea)).value ?? const [];
  final photos = <int, Uint8List>{};
  for (final row in rows) {
    final id = row['id'];
    final data = row['data'];
    if (id is! int || data is! String) continue;
    try {
      photos[id] = base64Decode(data);
    } on FormatException {
      // Not shown.
    }
  }
  return photos;
});
