// What a run of many requests does when the server says it gets too many.

/// Waits [delay] unless [cancelled] says so first; `false` when it did.
typedef ThrottleWait = Future<bool> Function(
  Duration delay,
  bool Function() cancelled,
);

/// Waits in short steps, so that giving up is noticed soon.
Future<bool> waitUnlessCancelled(
  Duration delay,
  bool Function() cancelled,
) async {
  final until = DateTime.now().add(delay);
  while (DateTime.now().isBefore(until)) {
    if (cancelled()) return false;
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  return !cancelled();
}

/// For a run nobody can give up.
bool neverCancelled() => false;

/// How long to wait before the try after [retries] throttled ones: what
/// the server said, a minute at most, or a little longer each time.
Duration throttleDelay(Duration? said, int retries) {
  if (said != null) {
    return said > const Duration(minutes: 1)
        ? const Duration(minutes: 1)
        : said;
  }
  final seconds = 1 << retries;
  return Duration(seconds: seconds > 10 ? 10 : seconds);
}

/// How often one request is sent again after the server throttled it.
const throttleRetryMax = 3;
