import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'models.dart';

class SQLiteDB {
  static final SQLiteDB _instance = SQLiteDB._internal();
  factory SQLiteDB() => _instance;
  SQLiteDB._internal();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDB();
    return _db!;
  }

  Future<Database> _initDB() async {
    final path = join(await getDatabasesPath(), 'assistant.db');
    return openDatabase(
      path,
      version: 4,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await _createUserSelectionTable(db);
        await _createCoursesTable(db);
        await _createLecturesTable(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createCoursesTable(db);
          await _createLecturesTable(db);
        }
        if (oldVersion < 3) {
          await _ensureUserSelectionHasLastLecture(db);
        }
        if (oldVersion < 4) {
          await _addTimestampToLectures(db);
        }
      },
    );
  }

  Future<void> _createUserSelectionTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS user_selection(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        specialization TEXT,
        level TEXT,
        semester TEXT,
        lastLecture TEXT
      )
    ''');
  }

  Future<void> _createCoursesTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS courses(
        courseId TEXT,
        specialization TEXT,
        level INTEGER,
        semester TEXT,
        name TEXT,
        description TEXT,
        PRIMARY KEY(courseId, specialization, level, semester)
      )
    ''');
  }

  Future<void> _createLecturesTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS lectures(
        lectureId TEXT,
        courseId TEXT,
        specialization TEXT,
        level INTEGER,
        semester TEXT,
        title TEXT,
        transcript TEXT,
        audioUrl TEXT,
        pdfUrl TEXT,
        PRIMARY KEY(lectureId, courseId, specialization, level, semester),
        FOREIGN KEY(courseId, specialization, level, semester)
          REFERENCES courses(courseId, specialization, level, semester)
          ON DELETE CASCADE
      )
    ''');
  }

  Future<void> _ensureUserSelectionHasLastLecture(DatabaseExecutor db) async {
    final pragmaResult = await db.rawQuery('PRAGMA table_info(user_selection)');
    final hasLastLecture = pragmaResult.any((column) => column['name'] == 'lastLecture');
    if (!hasLastLecture) {
      await db.execute(
        "ALTER TABLE user_selection ADD COLUMN lastLecture TEXT DEFAULT ''",
      );
    }
  }

  Future<void> _addTimestampToLectures(DatabaseExecutor db) async {
    final pragmaResult = await db.rawQuery('PRAGMA table_info(lectures)');
    final hasTimestamp = pragmaResult.any((column) => column['name'] == 'timestamp');
    if (!hasTimestamp) {
      await db.execute(
        "ALTER TABLE lectures ADD COLUMN timestamp INTEGER",
      );
    }
  }

  Future<void> _clearSemesterContent(
    DatabaseExecutor db, {
    required String specialization,
    required int level,
    required String semester,
  }) async {
    await db.delete(
      'lectures',
      where: 'specialization = ? AND level = ? AND semester = ?',
      whereArgs: [specialization, level, semester],
    );
    await db.delete(
      'courses',
      where: 'specialization = ? AND level = ? AND semester = ?',
      whereArgs: [specialization, level, semester],
    );
  }

  Future<void> replaceSemesterContent({
    required String specialization,
    required int level,
    required String semester,
    required List<CourseData> courses,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      await _clearSemesterContent(
        txn,
        specialization: specialization,
        level: level,
        semester: semester,
      );

      for (final course in courses) {
        await txn.insert(
          'courses',
          course.toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        for (final lecture in course.lectures) {
          await txn.insert(
            'lectures',
            lecture.toDbMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
  }

  Future<List<CourseData>> fetchCourses({
    required String specialization,
    required int level,
    required String semester,
  }) async {
    final db = await database;
    final courseRows = await db.query(
      'courses',
      where: 'specialization = ? AND level = ? AND semester = ?',
      whereArgs: [specialization, level, semester],
      orderBy: 'name COLLATE NOCASE',
    );

    final courses = <CourseData>[];
    for (final courseRow in courseRows) {
      final courseId = courseRow['courseId']?.toString() ?? '';
      final lectureRows = await db.query(
        'lectures',
        where: 'courseId = ? AND specialization = ? AND level = ? AND semester = ?',
        whereArgs: [courseId, specialization, level, semester],
        orderBy: 'title COLLATE NOCASE',
      );

      final lectures = lectureRows.map(LectureData.fromDbMap).toList();

      courses.add(
        CourseData.fromDbMap(courseRow, lectures: lectures),
      );
    }

    return courses;
  }

  Future<List<LectureData>> fetchLectures({
    required String specialization,
    required int level,
    required String semester,
    required String courseId,
  }) async {
    final db = await database;
    final lectureRows = await db.query(
      'lectures',
      where: 'courseId = ? AND specialization = ? AND level = ? AND semester = ?',
      whereArgs: [courseId, specialization, level, semester],
      orderBy: 'title COLLATE NOCASE',
    );
    return lectureRows.map(LectureData.fromDbMap).toList();
  }

  Future<LectureData?> fetchLectureDetails({
    required String specialization,
    required int level,
    required String semester,
    required String courseId,
    required String lectureId,
  }) async {
    final db = await database;
    final lectureRows = await db.query(
      'lectures',
      where: 'lectureId = ? AND courseId = ? AND specialization = ? AND level = ? AND semester = ?',
      whereArgs: [lectureId, courseId, specialization, level, semester],
      limit: 1,
    );
    if (lectureRows.isEmpty) return null;
    return LectureData.fromDbMap(lectureRows.first);
  }

  Future<void> saveUserSelection(UserSelection selection) async {
    final db = await database;
    if (selection.id == null) {
      final id = await db.insert('user_selection', selection.toMap());
      selection.id = id;
    } else {
      await db.update(
        'user_selection',
        selection.toMap(),
        where: 'id = ?',
        whereArgs: [selection.id],
      );
    }
  }

  Future<UserSelection?> getLastUserSelection() async {
    final db = await database;
    final maps = await db.query(
      'user_selection',
      orderBy: 'id DESC',
      limit: 1,
    );
    if (maps.isNotEmpty) {
      return UserSelection.fromMap(maps.first);
    } else {
      return null;
    }
  }

  Future<void> clearAllData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('lectures');
      await txn.delete('courses');
      await txn.delete('user_selection');
    });
  }

  Future<void> updateLecturesWithTranscripts(List<LectureData> lectures) async {
    final db = await database;
    await db.transaction((txn) async {
      for (final lecture in lectures) {
        await txn.update(
          'lectures',
          {
            'transcript': lecture.transcript,
            'audioUrl': lecture.audioUrl,
            'pdfUrl': lecture.pdfUrl,
          },
          where: 'lectureId = ? AND courseId = ? AND specialization = ? AND level = ? AND semester = ?',
          whereArgs: [
            lecture.id,
            lecture.courseId,
            lecture.specialization,
            lecture.level,
            lecture.semester,
          ],
        );
      }
    });
  }
}
