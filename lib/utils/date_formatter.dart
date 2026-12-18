import 'package:intl/intl.dart';

import '../models/member.dart';

/// Consistent date and lifespan formatting helpers for UI screens.
class DateFormatter {
  DateFormatter._();

  static final DateFormat _mediumDate = DateFormat.yMMMd();

  static String formatDate(DateTime? date, {String fallback = 'Unknown'}) {
    if (date == null) return fallback;
    return _mediumDate.format(date);
  }

  static String formatLifespan(Member member) {
    final dob = member.dateOfBirth;
    final dod = member.dateOfDeath;
    if (dob == null && dod == null) {
      return 'Dates not recorded';
    }
    if (dob != null && dod != null) {
      return '${dob.year} – ${dod.year}';
    }
    if (dob != null) {
      final age = member.calculateAge();
      if (age != null) {
        return 'Born ${_mediumDate.format(dob)} • $age yrs';
      }
      return 'Born ${_mediumDate.format(dob)}';
    }
    if (dod != null) {
      return 'Passed ${dod.year}';
    }
    return 'Dates not recorded';
  }
}
