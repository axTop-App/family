import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/common.dart';

/// Puts [address] on the clipboard and says so.
Future<void> copyAddress(BuildContext context, String address) async {
  final messenger = ScaffoldMessenger.of(context);
  final l = context.l10n;
  await Clipboard.setData(ClipboardData(text: address));
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(l.addressCopied)));
}
