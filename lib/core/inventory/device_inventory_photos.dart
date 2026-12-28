import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'inventory_photos.dart';

/// The photos of the inventory in the private storage of the app.
InventoryPhotos deviceInventoryPhotos() => InventoryPhotos(
  () async => Directory(
    p.join((await getApplicationSupportDirectory()).path, 'inventory-photos'),
  ),
);
