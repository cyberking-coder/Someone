/// Client-side checks for fast feedback. The server repeats every one of them (Edge Function and
/// database trigger); passing here never grants anything.
abstract final class RegistrationValidators {
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
  static final _control = RegExp(r'[\u0000-\u001f\u007f<>]');

  static String? email(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Enter your email address.';
    if (s.length > 254 || !_email.hasMatch(s)) return 'Enter a valid email address.';
    return null;
  }

  static String? password(String? v) {
    final s = v ?? '';
    if (s.length < 10) return 'Use at least 10 characters.';
    if (s.length > 72) return 'Use at most 72 characters.';
    if (!RegExp('[a-z]').hasMatch(s) || !RegExp('[A-Z]').hasMatch(s) || !RegExp('[0-9]').hasMatch(s)) {
      return 'Include upper-case and lower-case letters and a number.';
    }
    return null;
  }

  static String? signInPassword(String? v) => (v ?? '').isEmpty ? 'Enter your password.' : null;

  static String? displayName(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Enter the name you would like to be called.';
    if (s.length > 40) return 'Use at most 40 characters.';
    if (_control.hasMatch(s)) return 'Remove the < and > characters.';
    return null;
  }

  /// Today's calendar date in India (UTC+05:30, no daylight saving).
  static DateTime todayInIndia(DateTime nowUtc) {
    final ist = nowUtc.toUtc().add(const Duration(hours: 5, minutes: 30));
    return DateTime.utc(ist.year, ist.month, ist.day);
  }

  static int ageOn(DateTime dob, DateTime today) {
    var age = today.year - dob.year;
    if (today.month < dob.month || (today.month == dob.month && today.day < dob.day)) age--;
    return age;
  }

  static String? dateOfBirth(DateTime? dob, {required DateTime nowUtc, int minimumAge = 18}) {
    if (dob == null) return 'Enter your date of birth.';
    final today = todayInIndia(nowUtc);
    if (dob.isAfter(today) || dob.isBefore(DateTime.utc(1900))) return 'Enter a valid date of birth.';
    if (ageOn(dob, today) < minimumAge) return 'someone. is only for adults aged $minimumAge and over.';
    return null;
  }

  static String formatDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
