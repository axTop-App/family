import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/health/prevention_types.dart';

/// The icon of a type of prevention.
void main() {
  test('read from the server; an empty one is none', () {
    expect(
      PreventionType.of({
        'id': 1,
        'name': 'Tetanus',
        'kind': 'vaccination',
        'icon': 'shield-check',
      })!.icon,
      'shield-check',
    );
    expect(
      PreventionType.of({'id': 1, 'name': 'Tetanus', 'icon': ''})!.icon,
      isNull,
    );
  });

  test('sent only where one was chosen', () {
    const plain = PreventionTypeDraft(name: 'Tetanus', kind: 'vaccination');
    expect(plain.body(existing: true).containsKey('icon'), isFalse);
    const chosen = PreventionTypeDraft(
      name: 'Zahnarzt',
      kind: 'checkup',
      intervalMonths: 6,
      icon: 'stethoscope',
    );
    expect(chosen.body(existing: false), {
      'name': 'Zahnarzt',
      'kind': 'checkup',
      'default_interval_months': 6,
      'icon': 'stethoscope',
    });
  });
}
