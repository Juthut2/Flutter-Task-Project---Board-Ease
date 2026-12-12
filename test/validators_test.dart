import 'package:flutter_test/flutter_test.dart';
import 'package:rosalada_project_board_ease/core/constants.dart';
import 'package:rosalada_project_board_ease/core/validators.dart';

void main() {
  group('birthday validation', () {
    test('requires a birthday', () {
      expect(Validators.birthday(null), 'Birthday is required');
    });

    test('rejects a future birthday', () {
      final future = DateTime.now().add(const Duration(days: 1));
      expect(Validators.birthday(future), 'Birthday cannot be in the future');
    });

    test('rejects someone younger than the minimum age', () {
      final now = DateTime.now();
      final tooYoung = DateTime(
        now.year - AppConstants.minimumAge + 1,
        now.month,
        now.day,
      );

      expect(
        Validators.birthday(tooYoung),
        'You must be at least ${AppConstants.minimumAge} years old',
      );
    });

    test('accepts exactly the minimum age', () {
      final now = DateTime.now();
      final exactlyMinimum = DateTime(
        now.year - AppConstants.minimumAge,
        now.month,
        now.day,
      );

      expect(Validators.birthday(exactlyMinimum), isNull);
    });
  });
}
