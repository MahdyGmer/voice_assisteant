import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:voice_assistant/database/models.dart';

class FirebaseService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// 🔹 جلب أسماء كل التخصصات
  Future<List<String>> getSpecializations() async {
    try {
      final snapshot = await _db.collection('specializations').get();

      // كل وثيقة تمثل تخصص، نقرأ حقل "name"
      final List<String> specializations = snapshot.docs
          .map((doc) => doc.data()['name']?.toString() ?? doc.id)
          .toList();

      return specializations;
    } catch (e) {
      print('❌ خطأ في جلب التخصصات: $e');
      return [];
    }
  }

  Future<DocumentReference<Map<String, dynamic>>?> _getSpecializationDoc(
    String specialization,
  ) async {
    final collection = _db.collection('specializations');

    // نبحث دائمًا حسب الحقل "name" بدلاً من استخدام المعرف
    final querySnapshot = await collection
        .where('name', isEqualTo: specialization)
        .limit(1)
        .get();

    if (querySnapshot.docs.isNotEmpty) {
      return querySnapshot.docs.first.reference;
    }

    print('⚠️ لم يتم العثور على تخصص بالاسم $specialization');
    return null;
  }

  /// 🔹 جلب المستويات المتاحة لتخصص معين
  Future<List<Object>> getLevels() async {
    try {
      // final docRef = await _getSpecializationDoc(specialization);
      // if (docRef == null) {
      //   return [];
      // }
      final snapshot = await _db.collection('levels').get();

      // final snapshot = await docRef.collection('semesters').get();
      // استخراج كل المستويات المختلفة (field: level)
      final levels =
          snapshot.docs.map((doc) => doc.data()['name']?.toString() ?? doc.id).toList();
      return levels;
    } catch (e) {
      print('❌ خطأ في جلب المستويات: $e');
      return [];
    }
  }

  /// 🔹 جلب السمسترات لتخصص ومستوى معين
  Future<List<String>> getSemesters(String levelNmae) async {
    try {
      // final docRef = await _getSpecializationDoc(specialization);
      // if (docRef == null) {
      //   return [];
      // }

      final snapshot = await _db
          .collection('levels')
          .doc('levelName')
          .collection('semesters')
          // .where('level', isEqualTo: level)
          .get();
      final semesters = snapshot.docs.map((doc) => doc.data()['name']?.toString() ?? doc.id).toList();
      return semesters;
    } catch (e) {
      print('❌ خطأ في جلب السمسترات: $e');
      return [];
    }
  }

  /// 🔹 جلب الكورسات المتاحة لسمستر محدد داخل التخصص والمستوى
  Future<List<CourseData>> getCourses(
    String specialization,
    int level,
    String semester,
  ) async {
    try {
      final docRef = await _getSpecializationDoc(specialization);
      if (docRef == null) {
        return [];
      }

      final semestersSnapshot = await docRef
          .collection('semesters')
          .where('level', isEqualTo: level)
          .where('name', isEqualTo: semester)
          .limit(1)
          .get();

      if (semestersSnapshot.docs.isEmpty) {
        return [];
      }

      final semesterDoc = semestersSnapshot.docs.first.reference;
      final coursesSnapshot = await semesterDoc.collection('courses').get();

      final courses = <CourseData>[];
      for (final courseDoc in coursesSnapshot.docs) {
        final lecturesSnapshot = await courseDoc.reference.collection('lectures').get();
        final lectures = lecturesSnapshot.docs.map((lectureDoc) {
          final data = lectureDoc.data();
          return LectureData(
            id: lectureDoc.id,
            courseId: courseDoc.id,
            specialization: specialization,
            level: level,
            semester: semester,
            title: data['title']?.toString() ?? '',
            transcript: data['content']?.toString() ?? '',
            audioUrl: data['audioUrl']?.toString(),
            pdfUrl: data['pdfUrl']?.toString(),
          );
        }).toList();

        final courseData = CourseData(
          id: courseDoc.id,
          specialization: specialization,
          level: level,
          semester: semester,
          name: courseDoc.data()['name']?.toString() ?? courseDoc.id,
          description: courseDoc.data()['description']?.toString() ?? '',
          lectures: lectures,
        );

        courses.add(courseData);
      }

      return courses;
    } catch (e) {
      print('❌ خطأ في جلب الكورسات: $e');
      return [];
    }
  }

  /// 🔹 جلب النصوص (transcripts) من Firebase
  Future<List<LectureData>> fetchTranscriptsFromFirebase({
    required String specialization,
    required int level,
    required String semester,
    required List<CourseData> courses,
  }) async {
    try {
      print('📥 بدء جلب النصوص من Firebase...');

      final updatedLectures = <LectureData>[];

      for (final course in courses) {
        final courseDocRef = _db
            .collection('specializations')
            .doc(specialization)
            .collection('semesters')
            .doc('semester_$level')  // Assuming semester naming convention
            .collection('courses')
            .doc(course.id);

        final lecturesSnapshot = await courseDocRef.collection('lectures').get();

        for (final lectureDoc in lecturesSnapshot.docs) {
          final lectureData = lectureDoc.data();

          // Handle new transcript structure: title, content, timestamp
          final title = lectureData['title']?.toString() ?? lectureDoc.id;
          final content = lectureData['content']?.toString() ?? '';
          final timestamp = lectureData['timestamp'];

          // Convert timestamp to DateTime if it's a valid timestamp
          if (timestamp != null) {
            if (timestamp is int) {
            } else if (timestamp is String) {
              // Try parsing as ISO string or milliseconds
              try {
              } catch (e) {
                // If parsing fails, try as milliseconds
                final ms = int.tryParse(timestamp);
                if (ms != null) {
                }
              }
            }
          }

          final audioUrl = lectureData['audioUrl']?.toString();
          final pdfUrl = lectureData['pdfUrl']?.toString();

          final updatedLecture = LectureData(
            id: lectureDoc.id,
            courseId: course.id,
            specialization: specialization,
            level: level,
            semester: semester,
            title: title,
            transcript: content, // content is now the transcript
            audioUrl: audioUrl,
            pdfUrl: pdfUrl,
            // timestamp: timestampDateTime,
          );

          updatedLectures.add(updatedLecture);
          print('📄 تم جلب نص المحاضرة: ${updatedLecture.title}');
        }
      }

      print('🎉 تم الانتهاء من جلب النصوص من Firebase');
      return updatedLectures;
    } catch (e) {
      print('❌ خطأ في جلب النصوص: $e');
      throw Exception('فشل في جلب النصوص من Firebase: $e');
    }
  }

  /// 🔹 جلب نص محاضرة محددة من Firebase
  Future<Map<String, dynamic>?> fetchLectureTranscript({
    required String specialization,
    required int level,
    required String semester,
    required String courseId,
    required String lectureId,
  }) async {
    try {
      final lectureDoc = await _db
          .collection('specializations')
          .doc(specialization)
          .collection('semesters')
          .doc('semester_$level')
          .collection('courses')
          .doc(courseId)
          .collection('lectures')
          .doc(lectureId)
          .get();

      if (lectureDoc.exists) {
        final data = lectureDoc.data()!;
        return {
          'title': data['title']?.toString() ?? lectureId,
          'content': data['content']?.toString() ?? '',
          'timestamp': data['timestamp'],
          'audioUrl': data['audioUrl']?.toString(),
          'pdfUrl': data['pdfUrl']?.toString(),
        };
      }

      return null;
    } catch (e) {
      print('❌ خطأ في جلب نص المحاضرة: $e');
      return null;
    }
  }
}
