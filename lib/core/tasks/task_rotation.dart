import 'dart:convert';

/// The one way the server hands on a series: in a fixed order.
const roundRobin = 'round_robin';

/// The most people a series can go round; the server refuses more.
const maxTaskRotationPool = 10;

/// Who gets the next one of a series once one is ticked off. Only a series
/// goes round, and only between at least two people.
class TaskRotation {
  const TaskRotation({this.mode, this.pool = const []});

  /// As a task row keeps it: the mode and the JSON array of the pool.
  factory TaskRotation.of(String? mode, String pool) {
    if (mode == null) return none;
    final decoded = jsonDecode(pool);
    return TaskRotation(
      mode: mode,
      pool: decoded is List ? decoded.whereType<int>().toList() : const [],
    );
  }

  static const none = TaskRotation();

  /// [roundRobin], or `null` for none.
  final String? mode;

  /// The member ids in the order the series goes round; empty without
  /// [mode].
  final List<int> pool;

  bool get isOn => mode != null;

  @override
  bool operator ==(Object other) =>
      other is TaskRotation &&
      other.mode == mode &&
      other.pool.length == pool.length &&
      Iterable.generate(pool.length).every((i) => other.pool[i] == pool[i]);

  @override
  int get hashCode => Object.hash(mode, Object.hashAll(pool));

  @override
  String toString() => 'TaskRotation($mode, $pool)';
}
