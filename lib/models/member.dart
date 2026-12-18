/// Supported gender options for a family member.
enum Gender {
  male,
  female,
  other,
  unknown;

  String get storageValue => name;

  String get label {
    switch (this) {
      case Gender.male:
        return 'Male';
      case Gender.female:
        return 'Female';
      case Gender.other:
        return 'Other';
      case Gender.unknown:
        return 'Unknown';
    }
  }

  static Gender fromStorage(String? value) {
    if (value == null) return Gender.unknown;
    for (final gender in Gender.values) {
      if (gender.name == value.toLowerCase().trim()) {
        return gender;
      }
    }
    return Gender.unknown;
  }
}

/// Core domain entity representing a single family member stored in SQLite.
class Member {
  const Member({
    required this.id,
    required this.fullName,
    this.gender = Gender.unknown,
    this.dateOfBirth,
    this.dateOfDeath,
    this.birthplace,
    this.currentLocation,
    this.biography,
    this.photoPath,
    this.fatherId,
    this.motherId,
    this.spouseIds = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String fullName;
  final Gender gender;
  final DateTime? dateOfBirth;
  final DateTime? dateOfDeath;
  final String? birthplace;
  final String? currentLocation;
  final String? biography;

  /// App-managed local path (or relative photo filename) for the profile photo.
  /// Large binary image blobs are never stored in SQLite.
  final String? photoPath;

  final String? fatherId;
  final String? motherId;
  final List<String> spouseIds;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isLiving => dateOfDeath == null;

  bool get hasPhoto => photoPath != null && photoPath!.trim().isNotEmpty;

  String get initials {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  /// Calculates age in full years using [dateOfDeath] when deceased or [referenceDate] otherwise.
  int? calculateAge({DateTime? referenceDate}) {
    final dob = dateOfBirth;
    if (dob == null) return null;
    final end = dateOfDeath ?? referenceDate ?? DateTime.now();
    if (end.isBefore(dob)) return null;

    var years = end.year - dob.year;
    final hadBirthdayThisYear = (end.month > dob.month) ||
        (end.month == dob.month && end.day >= dob.day);
    if (!hadBirthdayThisYear) {
      years -= 1;
    }
    return years < 0 ? null : years;
  }

  Member copyWith({
    String? id,
    String? fullName,
    Gender? gender,
    DateTime? dateOfBirth,
    bool clearDateOfBirth = false,
    DateTime? dateOfDeath,
    bool clearDateOfDeath = false,
    String? birthplace,
    bool clearBirthplace = false,
    String? currentLocation,
    bool clearCurrentLocation = false,
    String? biography,
    bool clearBiography = false,
    String? photoPath,
    bool clearPhotoPath = false,
    String? fatherId,
    bool clearFatherId = false,
    String? motherId,
    bool clearMotherId = false,
    List<String>? spouseIds,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Member(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      gender: gender ?? this.gender,
      dateOfBirth: clearDateOfBirth ? null : (dateOfBirth ?? this.dateOfBirth),
      dateOfDeath: clearDateOfDeath ? null : (dateOfDeath ?? this.dateOfDeath),
      birthplace: clearBirthplace ? null : (birthplace ?? this.birthplace),
      currentLocation: clearCurrentLocation
          ? null
          : (currentLocation ?? this.currentLocation),
      biography: clearBiography ? null : (biography ?? this.biography),
      photoPath: clearPhotoPath ? null : (photoPath ?? this.photoPath),
      fatherId: clearFatherId ? null : (fatherId ?? this.fatherId),
      motherId: clearMotherId ? null : (motherId ?? this.motherId),
      spouseIds: spouseIds ?? this.spouseIds,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Serializes core columns for the SQLite `members` table.
  /// Spouses are persisted separately in `spouse_links`.
  Map<String, Object?> toDbMap() {
    return {
      'id': id,
      'full_name': fullName.trim(),
      'gender': gender.storageValue,
      'date_of_birth': _formatIsoDate(dateOfBirth),
      'date_of_death': _formatIsoDate(dateOfDeath),
      'birthplace': _normalizeOptionalText(birthplace),
      'current_location': _normalizeOptionalText(currentLocation),
      'biography': _normalizeOptionalText(biography),
      'photo_path': _normalizeOptionalText(photoPath),
      'father_id': _normalizeOptionalText(fatherId),
      'mother_id': _normalizeOptionalText(motherId),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  /// Reconstructs a [Member] from a SQLite row plus its hydrated [spouseIds].
  factory Member.fromDbMap(
    Map<String, Object?> map, {
    List<String> spouseIds = const [],
  }) {
    return Member(
      id: map['id'] as String,
      fullName: (map['full_name'] as String?) ?? '',
      gender: Gender.fromStorage(map['gender'] as String?),
      dateOfBirth: _parseDate(map['date_of_birth'] as String?),
      dateOfDeath: _parseDate(map['date_of_death'] as String?),
      birthplace: _normalizeOptionalText(map['birthplace'] as String?),
      currentLocation:
          _normalizeOptionalText(map['current_location'] as String?),
      biography: _normalizeOptionalText(map['biography'] as String?),
      photoPath: _normalizeOptionalText(map['photo_path'] as String?),
      fatherId: _normalizeOptionalText(map['father_id'] as String?),
      motherId: _normalizeOptionalText(map['mother_id'] as String?),
      spouseIds: List<String>.unmodifiable(spouseIds),
      createdAt: _parseTimestamp(map['created_at'] as String?),
      updatedAt: _parseTimestamp(map['updated_at'] as String?),
    );
  }

  /// Full JSON serialization used for offline ZIP backups.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'fullName': fullName.trim(),
      'gender': gender.storageValue,
      'dateOfBirth': _formatIsoDate(dateOfBirth),
      'dateOfDeath': _formatIsoDate(dateOfDeath),
      'birthplace': _normalizeOptionalText(birthplace),
      'currentLocation': _normalizeOptionalText(currentLocation),
      'biography': _normalizeOptionalText(biography),
      'photoPath': _normalizeOptionalText(photoPath),
      'fatherId': _normalizeOptionalText(fatherId),
      'motherId': _normalizeOptionalText(motherId),
      'spouseIds': spouseIds,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory Member.fromJson(Map<String, dynamic> json) {
    final rawSpouses = json['spouseIds'];
    final parsedSpouses = rawSpouses is List
        ? rawSpouses.whereType<String>().where((s) => s.isNotEmpty).toList()
        : <String>[];

    return Member(
      id: json['id'] as String,
      fullName: (json['fullName'] as String?)?.trim() ?? '',
      gender: Gender.fromStorage(json['gender'] as String?),
      dateOfBirth: _parseDate(json['dateOfBirth'] as String?),
      dateOfDeath: _parseDate(json['dateOfDeath'] as String?),
      birthplace: _normalizeOptionalText(json['birthplace'] as String?),
      currentLocation: _normalizeOptionalText(json['currentLocation'] as String?),
      biography: _normalizeOptionalText(json['biography'] as String?),
      photoPath: _normalizeOptionalText(json['photoPath'] as String?),
      fatherId: _normalizeOptionalText(json['fatherId'] as String?),
      motherId: _normalizeOptionalText(json['motherId'] as String?),
      spouseIds: List<String>.unmodifiable(parsedSpouses),
      createdAt: _parseTimestamp(json['createdAt'] as String?),
      updatedAt: _parseTimestamp(json['updatedAt'] as String?),
    );
  }

  static String? _formatIsoDate(DateTime? date) {
    if (date == null) return null;
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? _parseDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim());
  }

  static DateTime _parseTimestamp(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return DateTime.now().toUtc();
    }
    return DateTime.tryParse(raw.trim())?.toUtc() ?? DateTime.now().toUtc();
  }

  static String? _normalizeOptionalText(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Member &&
        other.id == id &&
        other.fullName == fullName &&
        other.gender == gender &&
        other.dateOfBirth == dateOfBirth &&
        other.dateOfDeath == dateOfDeath &&
        other.birthplace == birthplace &&
        other.currentLocation == currentLocation &&
        other.biography == biography &&
        other.photoPath == photoPath &&
        other.fatherId == fatherId &&
        other.motherId == motherId &&
        _listEquals(other.spouseIds, spouseIds) &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        fullName,
        gender,
        dateOfBirth,
        dateOfDeath,
        birthplace,
        currentLocation,
        biography,
        photoPath,
        fatherId,
        motherId,
        Object.hashAll(spouseIds),
        createdAt,
        updatedAt,
      );

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
