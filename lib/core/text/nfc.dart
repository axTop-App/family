import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// [text] composed (NFC), as the server compares and counts it: an "é"
/// typed as one sign and one pasted as "e" with an accent are the same.
String nfc(String text) => unorm.nfc(text);

/// The fewest signs a password has.
const passwordMinLength = 8;

/// Whether [password] is shorter than the server takes. The server counts
/// the composed form, so the app does too.
bool passwordTooShort(String password) =>
    nfc(password).length < passwordMinLength;
