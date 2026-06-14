class UserSelection {
  int? id;
  String specialization;
  String level;
  String semester;
  String lastLecture;

  UserSelection({
    this.id,
    required this.specialization,
    required this.level,
    required this.semester,
    this.lastLecture = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'specialization': specialization,
      'level': level,
      'semester': semester,
      'lastLecture': lastLecture,
    };
  }

  factory UserSelection.fromMap(Map<String, dynamic> map) {
    return UserSelection(
      id: map['id'],
      specialization: map['specialization'],
      level: map['level'],
      semester: map['semester'],
      lastLecture: map['lastLecture'] ?? '',
    );
  }
}

class CourseData {
  final String id;
  final String specialization;
  final int level;
  final String semester;
  final String name;
  final String description;
  final List<LectureData> lectures;

  const CourseData({
    required this.id,
    required this.specialization,
    required this.level,
    required this.semester,
    required this.name,
    this.description = '',
    this.lectures = const [],
  });

  CourseData copyWith({
    String? name,
    String? description,
    List<LectureData>? lectures,
  }) {
    return CourseData(
      id: id,
      specialization: specialization,
      level: level,
      semester: semester,
      name: name ?? this.name,
      description: description ?? this.description,
      lectures: lectures ?? this.lectures,
    );
  }

  Map<String, dynamic> toDbMap() {
    return {
      'courseId': id,
      'specialization': specialization,
      'level': level,
      'semester': semester,
      'name': name,
      'description': description,
    };
  }

  factory CourseData.fromDbMap(
    Map<String, dynamic> map, {
    List<LectureData> lectures = const [],
  }) {
    return CourseData(
      id: (map['courseId'] ?? '').toString(),
      specialization: (map['specialization'] ?? '').toString(),
      level: (map['level'] as num?)?.toInt() ?? 0,
      semester: (map['semester'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      description: (map['description'] ?? '').toString(),
      lectures: lectures,
    );
  }
}

class LectureData {
  final String id;
  final String courseId;
  final String specialization;
  final int level;
  final String semester;
  final String title;
  final String transcript;
  final String? audioUrl;
  final String? pdfUrl;
  // final DateTime? timestamp;

  const LectureData({
    required this.id,
    required this.courseId,
    required this.specialization,
    required this.level,
    required this.semester,
    required this.title,
    this.transcript = '',
    this.audioUrl,
    this.pdfUrl,
    // this.timestamp,
  });

  Map<String, dynamic> toDbMap() {
    return {
      'lectureId': id,
      'courseId': courseId,
      'specialization': specialization,
      'level': level,
      'semester': semester,
      'title': title,
      'transcript': transcript,
      'audioUrl': audioUrl,
      'pdfUrl': pdfUrl,
      // 'timestamp': timestamp?.millisecondsSinceEpoch,
    };
  }

  factory LectureData.fromDbMap(Map<String, dynamic> map) {
    return LectureData(
      id: (map['lectureId'] ?? '').toString(),
      courseId: (map['courseId'] ?? '').toString(),
      specialization: (map['specialization'] ?? '').toString(),
      level: (map['level'] as num?)?.toInt() ?? 0,
      semester: (map['semester'] ?? '').toString(),
      title: (map['title'] ?? '').toString(),
      transcript: (map['transcript'] ?? '').toString(),
      audioUrl: map['audioUrl']?.toString(),
      pdfUrl: map['pdfUrl']?.toString(),
      // timestamp: map['timestamp'] != null
      //     ? DateTime.fromMillisecondsSinceEpoch((map['timestamp'] as num).toInt())
      //     : null,
    );
  }
}