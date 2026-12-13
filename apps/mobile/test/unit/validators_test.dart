import 'package:flutter_test/flutter_test.dart';
import 'package:someone/features/auth/domain/validators.dart';

void main() {
  group('age on the Indian calendar day', () {
    test('19:00 UTC on 13 Dec is already 14 Dec in India', () {
      expect(RegistrationValidators.todayInIndia(DateTime.utc(2026, 12, 13, 19)), DateTime.utc(2026, 12, 14));
      expect(RegistrationValidators.todayInIndia(DateTime.utc(2026, 12, 13, 18, 29)), DateTime.utc(2026, 12, 13));
    });

    test('exactly 18 today passes; one day short fails', () {
      final now = DateTime.utc(2026, 12, 14, 6);
      expect(RegistrationValidators.dateOfBirth(DateTime.utc(2008, 12, 14), nowUtc: now), isNull);
      expect(RegistrationValidators.dateOfBirth(DateTime.utc(2008, 12, 15), nowUtc: now), contains('18'));
    });

    test('leap-day birthdays become 18 on 1 March in non-leap years', () {
      expect(RegistrationValidators.ageOn(DateTime.utc(2008, 2, 29), DateTime.utc(2026, 2, 28)), 17);
      expect(RegistrationValidators.ageOn(DateTime.utc(2008, 2, 29), DateTime.utc(2026, 3, 1)), 18);
    });

    test('missing, future and implausible dates are refused', () {
      final now = DateTime.utc(2026, 12, 14);
      expect(RegistrationValidators.dateOfBirth(null, nowUtc: now), isNotNull);
      expect(RegistrationValidators.dateOfBirth(DateTime.utc(2027, 1, 1), nowUtc: now), isNotNull);
      expect(RegistrationValidators.dateOfBirth(DateTime.utc(1899, 12, 31), nowUtc: now), isNotNull);
    });
  });

  test('password rules match the server', () {
    expect(RegistrationValidators.password('Short1a'), isNotNull);
    expect(RegistrationValidators.password('alllowercase1'), isNotNull);
    expect(RegistrationValidators.password('ALLUPPERCASE1'), isNotNull);
    expect(RegistrationValidators.password('NoDigitsHere'), isNotNull);
    expect(RegistrationValidators.password('Correct-horse-9'), isNull);
    expect(RegistrationValidators.password('A1a${'x' * 70}'), isNotNull);
  });

  test('email and display name', () {
    expect(RegistrationValidators.email('person@example.test'), isNull);
    expect(RegistrationValidators.email('person@'), isNotNull);
    expect(RegistrationValidators.email(''), isNotNull);
    expect(RegistrationValidators.displayName('Asha'), isNull);
    expect(RegistrationValidators.displayName('   '), isNotNull);
    expect(RegistrationValidators.displayName('<b>Asha</b>'), isNotNull);
    expect(RegistrationValidators.displayName('x' * 41), isNotNull);
  });

  test('dates are formatted for the API', () {
    expect(RegistrationValidators.formatDate(DateTime.utc(1994, 3, 7)), '1994-03-07');
  });
}
