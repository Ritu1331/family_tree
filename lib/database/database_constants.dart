/// SQLite table and column names for MyFamily.
class DatabaseConstants {
  DatabaseConstants._();

  static const String tableMembers = 'members';
  static const String tableSpouseLinks = 'spouse_links';

  // Members columns
  static const String colId = 'id';
  static const String colFullName = 'full_name';
  static const String colGender = 'gender';
  static const String colDateOfBirth = 'date_of_birth';
  static const String colDateOfDeath = 'date_of_death';
  static const String colBirthplace = 'birthplace';
  static const String colCurrentLocation = 'current_location';
  static const String colBiography = 'biography';
  static const String colPhotoPath = 'photo_path';
  static const String colFatherId = 'father_id';
  static const String colMotherId = 'mother_id';
  static const String colCreatedAt = 'created_at';
  static const String colUpdatedAt = 'updated_at';

  // Spouse links columns
  static const String colMemberId = 'member_id';
  static const String colSpouseId = 'spouse_id';
}
