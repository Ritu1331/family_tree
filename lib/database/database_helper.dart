import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../utils/app_constants.dart';
import 'database_constants.dart';

/// Manages the local SQLite database lifecycle, foreign key enforcement,
/// and schema creation for MyFamily.
class DatabaseHelper {
  DatabaseHelper({
    DatabaseFactory? databaseFactoryOverride,
    String? databasePathOverride,
  })  : _databaseFactoryOverride = databaseFactoryOverride,
        _databasePathOverride = databasePathOverride;

  static final DatabaseHelper instance = DatabaseHelper();

  final DatabaseFactory? _databaseFactoryOverride;
  final String? _databasePathOverride;

  Database? _database;

  Future<Database> get database async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }
    _database = await _openDatabase();
    return _database!;
  }

  Future<Database> _openDatabase() async {
    final factory = _databaseFactoryOverride ?? databaseFactory;
    final String dbPath;

    if (_databasePathOverride != null) {
      dbPath = _databasePathOverride!;
    } else {
      final basePath = await factory.getDatabasesPath();
      dbPath = p.join(basePath, AppConstants.databaseName);
    }

    return factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: AppConstants.databaseVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON;');
        },
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE ${DatabaseConstants.tableMembers} (
        ${DatabaseConstants.colId} TEXT PRIMARY KEY,
        ${DatabaseConstants.colFullName} TEXT NOT NULL,
        ${DatabaseConstants.colGender} TEXT NOT NULL DEFAULT 'unknown',
        ${DatabaseConstants.colDateOfBirth} TEXT,
        ${DatabaseConstants.colDateOfDeath} TEXT,
        ${DatabaseConstants.colBirthplace} TEXT,
        ${DatabaseConstants.colCurrentLocation} TEXT,
        ${DatabaseConstants.colBiography} TEXT,
        ${DatabaseConstants.colPhotoPath} TEXT,
        ${DatabaseConstants.colFatherId} TEXT REFERENCES ${DatabaseConstants.tableMembers}(${DatabaseConstants.colId}) ON DELETE SET NULL,
        ${DatabaseConstants.colMotherId} TEXT REFERENCES ${DatabaseConstants.tableMembers}(${DatabaseConstants.colId}) ON DELETE SET NULL,
        ${DatabaseConstants.colCreatedAt} TEXT NOT NULL,
        ${DatabaseConstants.colUpdatedAt} TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE ${DatabaseConstants.tableSpouseLinks} (
        ${DatabaseConstants.colMemberId} TEXT NOT NULL REFERENCES ${DatabaseConstants.tableMembers}(${DatabaseConstants.colId}) ON DELETE CASCADE,
        ${DatabaseConstants.colSpouseId} TEXT NOT NULL REFERENCES ${DatabaseConstants.tableMembers}(${DatabaseConstants.colId}) ON DELETE CASCADE,
        ${DatabaseConstants.colCreatedAt} TEXT NOT NULL,
        PRIMARY KEY (${DatabaseConstants.colMemberId}, ${DatabaseConstants.colSpouseId}),
        CHECK (${DatabaseConstants.colMemberId} != ${DatabaseConstants.colSpouseId})
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_members_father ON ${DatabaseConstants.tableMembers}(${DatabaseConstants.colFatherId})',
    );
    await db.execute(
      'CREATE INDEX idx_members_mother ON ${DatabaseConstants.tableMembers}(${DatabaseConstants.colMotherId})',
    );
    await db.execute(
      'CREATE INDEX idx_members_name ON ${DatabaseConstants.tableMembers}(${DatabaseConstants.colFullName})',
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Reserved for future additive migrations without dropping user data.
  }

  Future<void> close() async {
    final db = _database;
    if (db != null && db.isOpen) {
      await db.close();
    }
    _database = null;
  }
}
