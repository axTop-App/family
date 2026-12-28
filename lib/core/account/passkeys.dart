import '../api/api_client.dart';
import '../api/api_exception.dart';

// Passkeys are set up and removed in the browser: the server wants a browser
// session and its own address as the origin. The app only has to know that
// they exist, because three things it does remove them (since v2.97.0): the
// own change of password, a new password set by an admin, and "sign out on
// all devices". A server before that answers 404, and then nothing is said.

/// How many passkeys the account of [administration] has: the sign-in of
/// the administration, a device credential is refused. 0 where the server
/// does not know passkeys or does not answer; what is asked here only adds
/// a sentence and must not hold anything up.
Future<int> ownPasskeyCount(ApiClient administration) async {
  try {
    final answer = await administration.get('/auth/passkeys');
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final list = data is Map<String, dynamic> ? data['passkeys'] : null;
    return list is List ? list.length : 0;
  } on ApiException {
    return 0;
  }
}

/// Whether passkeys are set up on the server, so that a member may have
/// some. Whether a certain member has, an admin is not told.
Future<bool> passkeysEnabled(ApiClient api) async {
  try {
    final answer = await api.get('/auth/passkeys/config');
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return data is Map<String, dynamic> && data['enabled'] == true;
  } on ApiException {
    return false;
  }
}
