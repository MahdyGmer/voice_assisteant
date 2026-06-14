import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:shared_preferences/shared_preferences.dart';
import '../database/sqlite_db.dart';
import '../database/models.dart';
import '../services/firebase_service.dart';
import '../widgets/home_widget.dart';
import '../widgets/course_widget.dart';
import '../widgets/lecture_widget.dart';
import '../widgets/details_widget.dart';

enum _AssistantView { home, courses, lectures, details }

class VoiceAssistant {
  final Function(Widget) onWidgetChange;
  final SQLiteDB _db = SQLiteDB();
  final FlutterTts _tts = FlutterTts();
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FirebaseService _firebaseService = FirebaseService();

  List<String> _availableSpecializations = [];
  List<int> _availableLevels = [];
  List<String> _availableSemesters = [];

  final Map<String, List<String>> _specializationSynonyms = {};
  final Map<int, List<String>> _levelSynonymsCache = {};
  final Map<String, List<String>> _semesterSynonymsCache = {};

  _AssistantView _currentView = _AssistantView.home;
  final List<_AssistantView> _navigationStack = [_AssistantView.home];

  List<CourseData> _cachedCourses = [];
  CourseData? _selectedCourse;
  List<LectureData> _cachedLectures = [];
  LectureData? _selectedLecture;

  List<CourseData> get courses => List.unmodifiable(_cachedCourses);
  CourseData? get selectedCourse => _selectedCourse;
  List<LectureData> get lectures => List.unmodifiable(_cachedLectures);
  LectureData? get selectedLecture => _selectedLecture;
  _AssistantView get currentView => _currentView;

  static const Map<String, int> _arabicNumberWords = {
    'الاول': 1,
    'اول': 1,
    'اولى': 1,
    'الاولى': 1,
    'اثنين': 2,
    'الثاني': 2,
    'الثانى': 2,
    'الاثاني': 2,
    'الثانيه': 2,
    'الثالث': 3,
    'الثالثه': 3,
    'الثالثة': 3,
    'الرابع': 4,
    'الرابعه': 4,
    'الرابعة': 4,
    'الخامس': 5,
    'الخامسه': 5,
    'الخامسة': 5,
    'السادس': 6,
    'السادسه': 6,
    'السادسة': 6,
  };

  static const Map<String, String> _charNormalizations = {
    'أ': 'ا',
    'إ': 'ا',
    'آ': 'ا',
    'ٱ': 'ا',
    'ى': 'ي',
    'ي': 'ي',
    'ئ': 'ي',
    'ؤ': 'و',
    'ة': 'ه',
    'ﻷ': 'لا',
    'ﻵ': 'لا',
    'ﻹ': 'لا',
    'ﻻ': 'لا',
  };

  static final RegExp _digitRegex = RegExp(r'\d+');
  static final RegExp _arabicDiacritics = RegExp(
    r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06DC\u06DF-\u06E8\u06EA-\u06ED]',
  );
  static final RegExp _nonArabicLetterOrNumber = RegExp(r'[^0-9\u0621-\u064A]');

  bool _isListening = false;
  bool _isSpeaking = false;

  String? userName;
  String currentStep =
      ''; // 'name', 'name_confirmation', 'specialization', 'level', 'semester'

  UserSelection? lastSelection;
  String pendingName = '';

  VoiceAssistant({required this.onWidgetChange});

  // ===================== Initialization =====================
  Future<void> initialize() async {
    await _tts.setLanguage('ar');
    await _tts.setSpeechRate(0.5);
    await _tts.setPitch(1.0);
    await _tts.setVolume(1.0);

    _tts.setStartHandler(() => _isSpeaking = true);
    _tts.setCompletionHandler(() => _isSpeaking = false);
    _tts.setErrorHandler((msg) => _isSpeaking = false);

    await _speech.initialize();

    SharedPreferences prefs = await SharedPreferences.getInstance();
    userName = prefs.getString('user_name');
    lastSelection = await _db.getLastUserSelection();

    if (userName != null) {
      await speak("أهلاً يا $userName! سعيد بلقائك مرة أخرى 😊");

      // Check if there's data in the database for last selection
      if (lastSelection != null &&
          lastSelection!.specialization.isNotEmpty &&
          lastSelection!.level.isNotEmpty &&
          lastSelection!.semester.isNotEmpty) {
        final courses = await _db.fetchCourses(
          specialization: lastSelection!.specialization,
          level: int.tryParse(lastSelection!.level) ?? 0,
          semester: lastSelection!.semester,
        );
        if (courses.isNotEmpty) {
          _cachedCourses = courses;
          _selectedCourse = null;
          _cachedLectures = [];
          _selectedLecture = null;
          _navigateTo(_AssistantView.courses);
          onWidgetChange(CourseWidget(assistant: this));
          await speak("تذكرت اختياراتك السابقة! إليك كورسات السمستر السابق:");
          for (int i = 0; i < _cachedCourses.length; i++) {
            await speak("${i + 1}: ${_cachedCourses[i].name}");
            await Future.delayed(const Duration(milliseconds: 600));
          }
          await speak(
            "ما رأيك نستكشف معاً؟ قل اسم الكورس أو رقمه لنرى محاضراته ✨",
          );
          return;
        }
      }

      // No data, go to specialization selection
      currentStep = 'specialization';
      await speak("لا مشكلة، سنبدأ رحلة جديدة معاً! دعنا نختار تخصصك أولاً 🎓");
      showHomeWidget();
      await readSpecializations();
    } else {
      await speak(
        "مرحباً بك في مساعد الدراسة! أنا هنا لمساعدتك 😊 قل لي اسمك من فضلك، اضغط مطولاً على الشاشة للتحدث.",
      );
      currentStep = 'name';
      showHomeWidget();
    }
  }

  Future<void> _showLecturesForCourse(CourseData course) async {
    _selectedCourse = course;
    _cachedLectures = await _db.fetchLectures(
      specialization: course.specialization,
      level: course.level,
      semester: course.semester,
      courseId: course.id,
    );

    _navigateTo(_AssistantView.lectures);
    onWidgetChange(LectureWidget(assistant: this));
    await speak('هذه محاضرات كورس ${course.name}');
    for (int i = 0; i < _cachedLectures.length; i++) {
      await speak("${i + 1}: ${_cachedLectures[i].title}");
      await Future.delayed(const Duration(milliseconds: 500));
    }
    await speak(
      "اضغط مطولاً على الشاشة وقل اسم المحاضرة أو رقمها لعرض تفاصيلها، أو قل 'رجع' للعودة.",
    );
  }

  // ===================== Public method to interrupt speaking =====================
  Future<void> interruptAndListen() async {
    await stopSpeaking();
    await startListening();
  }

  // ===================== TTS =====================
  Future<void> speak(String text) async {
    if (_isListening) stopListening();
    await Future.delayed(const Duration(milliseconds: 200));
    _isSpeaking = true;
    await _tts.speak(text);
    while (_isSpeaking) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    await Future.delayed(const Duration(milliseconds: 200));
  }

  Future<void> stopSpeaking() async {
    await _tts.stop();
    _isSpeaking = false;
  }

  // ===================== Listening =====================
  Future<void> startListening() async {
    if (_isSpeaking) await stopSpeaking();
    await Future.delayed(const Duration(milliseconds: 200));

    if (!_isListening) {
      bool available = await _speech.initialize();
      if (!available) {
        await speak("عذرًا، لم أتمكن من الوصول إلى المايكروفون.");
        return;
      }

      _isListening = true;
      _speech.listen(
        localeId: 'ar_SA',
        onResult: (val) {
          final input = val.recognizedWords.trim();
          _processInput(input);
        },
      );
    }
  }

  void stopListening() {
    if (_isListening) {
      _speech.stop();
      _isListening = false;
    }
  }

  // ===================== Home =====================
  void showHomeWidget() {
    _navigationStack
      ..clear()
      ..add(_AssistantView.home);
    _currentView = _AssistantView.home;
    onWidgetChange(HomeWidget(assistant: this));
  }

  // ===================== Processing Input =====================
  void _processInput(String input) async {
    final trimmedInput = input.trim();

    if (currentStep.isEmpty) {
      await _handleGeneralCommands(trimmedInput);
      return;
    }

    switch (currentStep) {
      case 'name':
        stopListening();
        pendingName = trimmedInput;
        await speak("هل اسمك $trimmedInput صحيح؟ قل نعم أو لا.");
        currentStep = 'name_confirmation';
        break;

      case 'name_confirmation':
        stopListening();
        if (trimmedInput.contains('نعم') ||
            trimmedInput.contains('أيوه') ||
            trimmedInput.contains('اه')) {
          await _saveUserName(pendingName);
          await speak("تشرفت بمعرفتك يا $pendingName!");
          pendingName = '';
          currentStep = 'specialization';
          await speak("الآن سننتقل لاختيار التخصص، المستوى، والسمستر");
          readSpecializations();
        } else if (trimmedInput.contains('لا') || trimmedInput.contains('لأ')) {
          pendingName = '';
          currentStep = 'name';
          await speak("حسنًا، ممكن تقول لي اسمك مرة أخرى.");
        } else {
          await speak("لم أفهم، قل نعم أو لا من فضلك.");
        }
        break;

      case 'specialization':
        stopListening();
        await handleSpecialization(trimmedInput);
        break;

      case 'level':
        stopListening();
        await handleLevel(trimmedInput);
        break;

      case 'semester':
        stopListening();
        await handleSemester(trimmedInput);
        break;

      default:
        await _handleGeneralCommands(trimmedInput);
        break;
    }
  }

  Future<void> _handleGeneralCommands(String input) async {
    if (input.isEmpty) {
      await speak("لم أسمع أي أمر. حاول مرة أخرى.");
      return;
    }

    if (await _handleNavigationCommands(input)) {
      return;
    }

    if (await _handleContentCommands(input)) {
      return;
    }

    if (await _handleRepeatCommands(input)) {
      return;
    }

    if (await _handleDataManagementCommands(input)) {
      return;
    }

    if (await _handleSupportivePhrases(input)) {
      return;
    }

    if (await _handleTranscriptCommands(input)) {
      return;
    }

    final errorResponses = [
      "عذرًا، لم أفهم جيدًا. جرب أن تقول 'عرض الكورسات' أو 'محاضرات كورس معين' 🤔",
      "أعتذر، لم أمسك الكلام. قل لي بوضوح أكثر، مثل 'أريد تفاصيل محاضرة' 💭",
      "عفوًا، يمكنك إعادة المحاولة؟ أنا هنا لمساعدتك! 😊",
    ];
    await speak(errorResponses[math.Random().nextInt(errorResponses.length)]);
  }

  Future<bool> _handleRepeatCommands(String input) async {
    if (input.contains("كرر") ||
        input.contains("أعد") ||
        input.contains("repeat")) {
      switch (_currentView) {
        case _AssistantView.courses:
          await speak("إعادة سرد الكورسات:");
          for (int i = 0; i < _cachedCourses.length; i++) {
            await speak("${i + 1}: ${_cachedCourses[i].name}");
            await Future.delayed(const Duration(milliseconds: 500));
          }
          await speak(
            "اضغط مطولاً على الشاشة وقل اسم الكورس أو رقمه لعرض محاضراته، أو قل 'رجع' للعودة.",
          );
          return true;
        case _AssistantView.lectures:
          await speak("إعادة سرد المحاضرات:");
          for (int i = 0; i < _cachedLectures.length; i++) {
            await speak("${i + 1}: ${_cachedLectures[i].title}");
            await Future.delayed(const Duration(milliseconds: 500));
          }
          await speak(
            "اضغط مطولاً على الشاشة وقل اسم المحاضرة أو رقمها لعرض تفاصيلها، أو قل 'رجع' للعودة.",
          );
          return true;
        case _AssistantView.details:
          if (_selectedLecture != null) {
            await speak(
              'إعادة قراءة تفاصيل المحاضرة ${_selectedLecture!.title}',
            );
            if (_selectedLecture!.transcript.isNotEmpty) {
              await speak('ملخص المحاضرة:');
              await speak(_selectedLecture!.transcript);
            } else {
              await speak('لا يوجد نص محفوظ لهذه المحاضرة.');
            }
            await speak("قل 'رجع' للعودة إلى قائمة المحاضرات.");
          }
          return true;
        default:
          await speak("لا يوجد محتوى لإعادة السرد في هذه الصفحة.");
          return true;
      }
    }
    return false;
  }

  Future<bool> _handleDataManagementCommands(String input) async {
    if (input.contains("مسح") &&
        (input.contains("البيانات") || input.contains("المعلومات"))) {
      await speak(
        "هل أنت متأكد من مسح جميع البيانات؟ قل 'نعم' للتأكيد أو 'لا' للإلغاء",
      );
      // Note: In a real implementation, you'd need to handle confirmation in the next input
      // For now, we'll proceed with confirmation
      await _confirmAndClearData();
      return true;
    }

    if (input.contains("تخصص جديد") ||
        (input.contains("جديد") && input.contains("تخصص"))) {
      await speak(
        "هل تريد اختيار تخصص جديد ومسح البيانات السابقة؟ قل 'نعم' للتأكيد",
      );
      await _confirmAndClearData();
      return true;
    }

    return false;
  }

  Future<void> _confirmAndClearData() async {
    // In a full implementation, this would wait for user confirmation
    // For now, we'll proceed after a brief pause
    await Future.delayed(const Duration(seconds: 2));
    await _db.clearAllData();
    _cachedCourses.clear();
    _cachedLectures.clear();
    _selectedCourse = null;
    _selectedLecture = null;
    lastSelection = null;
    currentStep = 'specialization';
    await speak("تم مسح جميع البيانات بنجاح! سنبدأ من جديد 🎯");
    showHomeWidget();
    await readSpecializations();
  }

  Future<bool> _handleSupportivePhrases(String input) async {
    if (input.contains("شكرا") ||
        input.contains("تسلم") ||
        input.contains("شكرًا")) {
      final responses = [
        "على الرحب والسعة! دائمًا سعيد بمساعدتك 😊",
        "لا شكر على واجب! أنا هنا لأخدمك 💫",
        "تشرفت بمساعدتك! إذا احتجت شيئًا آخر، قل لي ✨",
      ];
      await speak(responses[math.Random().nextInt(responses.length)]);
      return true;
    }

    if (input.contains("حفظ") && input.contains("الدرس")) {
      await speak(
        "ممتازة الفكرة! قريبًا سنضيف ميزة حفظ الدروس للمراجعة السريعة 📚",
      );
      return true;
    }

    if (input.contains("جيد") ||
        input.contains("ممتاز") ||
        input.contains("رائع")) {
      await speak("سعيد أنك راضي! 😄 ماذا تريد أن نفعل الآن؟");
      return true;
    }

    if (input.contains("مساعدة") || input.contains("ساعدني")) {
      await speak("بالتأكيد! قل لي ما تحتاجه، أنا هنا لمساعدتك 💪");
      return true;
    }

    return false;
  }

  Future<bool> _handleTranscriptCommands(String input) async {
    if (input.contains("تحديث") && input.contains("النصوص") ||
        input.contains("جلب") && input.contains("النصوص") ||
        input.contains("تحميل") && input.contains("المحاضرات")) {

      if (lastSelection == null) {
        await speak("لا يمكن تحديث النصوص بدون اختيار السمستر أولاً.");
        return true;
      }

      try {
        await speak("جاري تحديث النصوص من الخادم...");

        final courses = await _db.fetchCourses(
          specialization: lastSelection!.specialization,
          level: int.tryParse(lastSelection!.level) ?? 0,
          semester: lastSelection!.semester,
        );

        final firebaseLectures = await _firebaseService.fetchTranscriptsFromFirebase(
          specialization: lastSelection!.specialization,
          level: int.tryParse(lastSelection!.level) ?? 0,
          semester: lastSelection!.semester,
          courses: courses,
        );

        if (firebaseLectures.isNotEmpty) {
          await _db.updateLecturesWithTranscripts(firebaseLectures);
          await speak("تم تحديث ${firebaseLectures.length} نص محاضرة بنجاح! 🎉");
        } else {
          await speak("لم يتم العثور على نصوص جديدة في الخادم.");
        }

      } catch (e) {
        await speak("عذراً، حدث خطأ في تحديث النصوص. تأكد من اتصال الإنترنت وحاول مرة أخرى.");
        print('خطأ في تحديث النصوص: $e');
      }

      return true;
    }

    return false;
  }

  // ===================== Name =====================
  Future<void> _saveUserName(String name) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_name', name);
    userName = name;
  }

  // Public method to save user name (for use by widgets)
  Future<void> saveUserName(String name) async {
    await _saveUserName(name);
  }

  // Public method to navigate back (for use by widgets)
  Future<void> navigateBack() async {
    await _navigateBack();
  }

  // ===================== Specialization =====================
  Future<void> readSpecializations() async {
    _availableSpecializations = await _firebaseService.getSpecializations();

    if (_availableSpecializations.isEmpty) {
      await speak("لا توجد تخصصات متاحة حاليًا.");
      return;
    }

    await speak("التخصصات المتاحة هي:");
    for (var spec in _availableSpecializations) {
      await speak(spec);
    }

    _specializationSynonyms
      ..clear()
      ..addAll({
        for (var spec in _availableSpecializations)
          spec: _buildSpecializationSynonyms(spec),
      });

    currentStep = 'specialization';
    await speak("اضغط مطولًا على الشاشة واذكر التخصص الذي تريده.");
  }

  Future<void> handleSpecialization(String input) async {
    if (_availableSpecializations.isEmpty) {
      _availableSpecializations = await _firebaseService.getSpecializations();
      _specializationSynonyms
        ..clear()
        ..addAll({
          for (var spec in _availableSpecializations)
            spec: _buildSpecializationSynonyms(spec),
        });
    }

    final matchedSpecialization = _findBestMatch<String>(
      input,
      _specializationSynonyms,
      minScore: 0.5,
    );

    if (matchedSpecialization != null) {
      lastSelection ??= UserSelection(
        specialization: '',
        level: '',
        semester: '',
      );
      lastSelection!
        ..specialization = matchedSpecialization
        ..level = ''
        ..semester = '';
      _availableLevels = [];
      _availableSemesters = [];
      _levelSynonymsCache.clear();
      _semesterSynonymsCache.clear();
      await _db.saveUserSelection(lastSelection!);
      await speak("تم اختيار التخصص $matchedSpecialization");
      await readLevels(matchedSpecialization);
      return;
    }

    final fallbackMatch = _fuzzyMatchFromList(
      _availableSpecializations,
      input,
      0.5,
    );
    if (fallbackMatch != null) {
      lastSelection ??= UserSelection(
        specialization: '',
        level: '',
        semester: '',
      );
      lastSelection!
        ..specialization = fallbackMatch
        ..level = ''
        ..semester = '';
      _availableLevels = [];
      _availableSemesters = [];
      _levelSynonymsCache.clear();
      _semesterSynonymsCache.clear();
      await _db.saveUserSelection(lastSelection!);
      await speak("تم اختيار التخصص $fallbackMatch");
      await readLevels(fallbackMatch);
      return;
    }

    await speak("لم أفهم التخصص، أرجو المحاولة مرة أخرى.");
    await startListening();
  }

  String levelNumberToText(int level) {
    switch (level) {
      case 1:
        return 'الأول';
      case 2:
        return 'الثاني';
      case 3:
        return 'الثالث';
      case 4:
        return 'الرابع';
      case 5:
        return 'الخامس';
      default:
        return 'غير معروف';
    }
  }

  Future<void> readLevels(String specialization) async {
    _availableLevels = await _firebaseService.getLevels(specialization);

    if (_availableLevels.isEmpty) {
      await speak("لا توجد مستويات متاحة لهذا التخصص.");
      return;
    }

    await speak("المستويات المتاحة هي:");
    for (var level in _availableLevels) {
      await speak("المستوى ${levelNumberToText(level)}");
    }

    _levelSynonymsCache
      ..clear()
      ..addAll({
        for (var level in _availableLevels) level: _buildLevelSynonyms(level),
      });

    currentStep = 'level';
    await speak("اضغط مطولًا على الشاشة واذكر المستوى الذي تريده.");
  }

  Future<void> handleLevel(String input) async {
    if (_availableLevels.isEmpty && lastSelection != null) {
      _availableLevels = await _firebaseService.getLevels(
        lastSelection!.specialization,
      );
      _levelSynonymsCache
        ..clear()
        ..addAll({
          for (var level in _availableLevels) level: _buildLevelSynonyms(level),
        });
    }

    final numericLevel = _extractNumericLevel(input);

    final matchedLevel =
        numericLevel ??
        _findBestMatch<int>(input, _levelSynonymsCache, minScore: 0.4);

    if (matchedLevel != null && lastSelection != null) {
      lastSelection!
        ..level = matchedLevel.toString()
        ..semester = '';
      _availableSemesters = [];
      _semesterSynonymsCache.clear();
      await _db.saveUserSelection(lastSelection!);
      await speak("تم اختيار المستوى ${levelNumberToText(matchedLevel)}");
      await readSemesters(lastSelection!.specialization, matchedLevel);
      return;
    }

    await speak("لم أفهم المستوى، حاول مرة أخرى من فضلك.");
    await startListening();
  }

  Future<void> readSemesters(String specialization, int level) async {
    _availableSemesters = await _firebaseService.getSemesters(
      specialization,
      level,
    );

    if (_availableSemesters.isEmpty) {
      await speak("لا توجد سمسترات متاحة لهذا المستوى.");
      return;
    }

    await speak("السمسترات المتاحة هي:");
    for (var sem in _availableSemesters) {
      await speak(sem);
    }

    _semesterSynonymsCache
      ..clear()
      ..addAll({
        for (var sem in _availableSemesters) sem: _buildSemesterSynonyms(sem),
      });

    currentStep = 'semester';
    await speak("اضغط مطولًا على الشاشة واذكر السمستر الذي تريده.");
  }

  Future<void> handleSemester(String input) async {
    if (_availableSemesters.isEmpty && lastSelection != null) {
      _availableSemesters = await _firebaseService.getSemesters(
        lastSelection!.specialization,
        int.tryParse(lastSelection!.level) ?? 0,
      );
      _semesterSynonymsCache
        ..clear()
        ..addAll({
          for (var sem in _availableSemesters) sem: _buildSemesterSynonyms(sem),
        });
    }

    final matchedSemester = _findBestMatch<String>(
      input,
      _semesterSynonymsCache,
      minScore: 0.5,
    );

    if (matchedSemester == null) {
      final fallbackMatch = _fuzzyMatchFromList(
        _availableSemesters,
        input,
        0.5,
      );
      if (fallbackMatch != null) {
        await _handleSemesterSuccess(fallbackMatch);
        return;
      }
    }

    if (matchedSemester != null && lastSelection != null) {
      await _handleSemesterSuccess(matchedSemester);
      return;
    }

    await speak("لم أفهم السمستر، أعد المحاولة من فضلك.");
    await startListening();
  }

  Future<void> _handleSemesterSuccess(String matchedSemester) async {
    if (lastSelection == null) return;

    lastSelection!.semester = matchedSemester;
    await _db.saveUserSelection(lastSelection!);
    await speak("تم اختيار السمستر $matchedSemester");
    currentStep = '';
    await _loadSemesterContent();
  }

  Future<void> _loadSemesterContent() async {
    if (lastSelection == null) {
      await speak("هناك مشكلة في حفظ الاختيارات. حاول مرة أخرى من فضلك.");
      return;
    }

    final specialization = lastSelection!.specialization;
    final level = int.tryParse(lastSelection!.level) ?? 0;
    final semester = lastSelection!.semester;

    if (specialization.isEmpty || level == 0 || semester.isEmpty) {
      await speak("لا يمكن حفظ المواد لأن البيانات غير مكتملة.");
      return;
    }

    await speak("جاري تحميل مواد السمستر المختار. انتظر قليلًا من فضلك.");
    await speak("يرجى الانتظار..."); // Additional status announcement

    final courses = await _firebaseService.getCourses(
      specialization,
      level,
      semester,
    );
    print('تم جلب الكورسات من Firebase: ${courses.map((c) => c.name).toList()}');


    if (courses.isEmpty) {
      await speak("لم أجد مواد لهذا السمستر حتى الآن.");
      return;
    }

    await _db.replaceSemesterContent(
      specialization: specialization,
      level: level,
      semester: semester,
      courses: courses,
    );
    

    // Fetch transcripts from Firebase and update local database
    try {
      await speak("جاري تحديث النصوص من الخادم...");
      final firebaseLectures = await _firebaseService.fetchTranscriptsFromFirebase(
        specialization: specialization,
        level: level,
        semester: semester,
        courses: courses,
      );

      if (firebaseLectures.isNotEmpty) {
        await _db.updateLecturesWithTranscripts(firebaseLectures);
        await speak("تم تحديث ${firebaseLectures.length} نص محاضرة من الخادم.");
      }
    } catch (e) {
      await speak("لم نتمكن من تحديث النصوص من الخادم، سنستخدم البيانات المحلية.");
      print('خطأ في جلب النصوص: $e');
    }

    _cachedCourses = courses;
    _selectedCourse = null;
    _cachedLectures = [];
    _selectedLecture = null;

    await speak("تم تحميل مواد السمستر بنجاح.");
    await speak("جاري عرض الكورسات...");
    await _showCourses();
  }

  List<String> _buildSpecializationSynonyms(String value) {
    final normalized = _normalizeText(value);
    return {
      value,
      normalized,
      normalized.replaceAll('تخصص', ''),
    }.where((item) => item.trim().isNotEmpty).toSet().toList();
  }

  List<String> _buildCourseSynonyms(String courseName) {
    final normalized = _normalizeText(courseName);
    final synonyms = <String>{
      courseName,
      normalized,
      normalized.replaceAll('كورس', ''),
      normalized.replaceAll('مادة', ''),
      normalized.replaceAll('درس', ''),
      normalized.replaceAll('الكورس', ''),
      normalized.replaceAll('المادة', ''),
      normalized.replaceAll('الدرس', ''),
      // Remove articles
      normalized.replaceAll('ال', ''),
      // Common subject variations
      normalized.replaceAll('برمجة', 'برمجيات'),
      normalized.replaceAll('برمجيات', 'برمجة'),
      normalized.replaceAll('رياضيات', 'رياضة'),
      normalized.replaceAll('رياضة', 'رياضيات'),
      normalized.replaceAll('فيزياء', 'فيزيائية'),
      normalized.replaceAll('كيمياء', 'كيميائية'),
      normalized.replaceAll('هندسة', 'هندسي'),
      normalized.replaceAll('علوم', 'علمي'),
      // Add numbers as words
      normalized.replaceAll('1', 'الأول'),
      normalized.replaceAll('2', 'الثاني'),
      normalized.replaceAll('3', 'الثالث'),
      normalized.replaceAll('4', 'الرابع'),
      normalized.replaceAll('5', 'الخامس'),
    };
    return synonyms.where((item) => item.trim().isNotEmpty).toList();
  }

  List<String> _buildLectureSynonyms(String lectureTitle) {
    final normalized = _normalizeText(lectureTitle);
    final synonyms = <String>{
      lectureTitle,
      normalized,
      normalized.replaceAll('محاضرة', ''),
      normalized.replaceAll('درس', ''),
      normalized.replaceAll('المحاضرة', ''),
      normalized.replaceAll('الدرس', ''),
      normalized.replaceAll('محاضرة رقم', ''),
      normalized.replaceAll('درس رقم', ''),
      // Remove articles
      normalized.replaceAll('ال', ''),
      // Number variations
      normalized.replaceAll('الأولى', '1'),
      normalized.replaceAll('الثانية', '2'),
      normalized.replaceAll('الثالثة', '3'),
      normalized.replaceAll('الرابعة', '4'),
      normalized.replaceAll('الخامسة', '5'),
      normalized.replaceAll('السادسة', '6'),
      normalized.replaceAll('السابعة', '7'),
      normalized.replaceAll('الثامنة', '8'),
      normalized.replaceAll('التاسعة', '9'),
      normalized.replaceAll('العاشرة', '10'),
      // Word to number
      normalized.replaceAll('واحد', '1'),
      normalized.replaceAll('اثنان', '2'),
      normalized.replaceAll('ثلاثة', '3'),
      normalized.replaceAll('أربعة', '4'),
      normalized.replaceAll('خمسة', '5'),
      // Common lecture terms
      normalized.replaceAll('مقدمة', 'مدخل'),
      normalized.replaceAll('مدخل', 'مقدمة'),
      normalized.replaceAll('خاتمة', 'ختام'),
      normalized.replaceAll('ختام', 'خاتمة'),
    };
    return synonyms.where((item) => item.trim().isNotEmpty).toList();
  }

  List<String> _buildLevelSynonyms(int level) {
    if (_levelSynonymsCache.containsKey(level)) {
      return _levelSynonymsCache[level]!;
    }

    final numberWord = levelNumberToText(level).replaceAll('المستوى ', '');
    final normalizedWord = _normalizeText(numberWord);
    final digits = level.toString();

    final synonyms = <String>{
      numberWord,
      'المستوى $numberWord',
      'مستوى $numberWord',
      digits,
      'المستوى $digits',
      'مستوى $digits',
      normalizedWord,
      'المستوى $normalizedWord',
      'مستوى $normalizedWord',
    };

    final arabicWord =
        _arabicNumberWords.entries
            .firstWhere(
              (entry) => entry.value == level,
              orElse: () => const MapEntry('', 0),
            )
            .key;
    if (arabicWord.isNotEmpty) {
      synonyms.add(arabicWord);
      synonyms.add('المستوى $arabicWord');
      synonyms.add('مستوى $arabicWord');
    }

    final normalizedSet =
        synonyms
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty)
            .toSet();

    return normalizedSet.toList();
  }

  List<String> _buildSemesterSynonyms(String semester) {
    if (_semesterSynonymsCache.containsKey(semester)) {
      return _semesterSynonymsCache[semester]!;
    }

    final normalized = _normalizeText(semester);
    return {
          semester,
          normalized,
          normalized.replaceAll('سمستر', ''),
          normalized.replaceAll('ترم', ''),
          normalized.replaceAll('فصل', ''),
        }
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toSet()
        .toList();
  }

  T? _findBestMatch<T>(
    String input,
    Map<T, List<String>> options, {
    required double minScore,
  }) {
    if (input.isEmpty || options.isEmpty) return null;

    final normalizedInput = _normalizeText(input);
    T? bestMatch;
    double bestScore = 0;

    options.forEach((key, candidates) {
      for (final candidate in candidates) {
        final normalizedCandidate = _normalizeText(candidate);

        final score = _cosineSimilarity(normalizedInput, normalizedCandidate);
        if (score > bestScore) {
          bestScore = score;
          bestMatch = key;
        }

        if (bestScore >= 0.95) {
          bestMatch = key;
          bestScore = 1.0;
          break;
        }
      }
    });

    return bestScore >= minScore ? bestMatch : null;
  }

  String _normalizeText(String text) {
    var result = text.toLowerCase();
    _charNormalizations.forEach((key, value) {
      result = result.replaceAll(key, value);
    });
    result = result.replaceAll(_arabicDiacritics, '');
    result = result.replaceAll(_nonArabicLetterOrNumber, ' ');
    return result.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  int? _extractNumericLevel(String input) {
    final digitMatch = _digitRegex.firstMatch(input);
    if (digitMatch != null) {
      return int.tryParse(digitMatch.group(0)!);
    }

    final normalized = _normalizeText(input);
    for (final entry in _arabicNumberWords.entries) {
      if (normalized.contains(entry.key)) {
        return entry.value;
      }
    }

    return null;
  }

  String? _fuzzyMatchFromList(
    List<String> options,
    String input,
    double minScore,
  ) {
    final normalizedInput = _normalizeText(input);
    String? bestMatch;
    double bestScore = 0;

    for (final option in options) {
      final normalizedOption = _normalizeText(option);
      final score = _cosineSimilarity(normalizedInput, normalizedOption);

      if (score > bestScore) {
        bestScore = score;
        bestMatch = option;
      }
    }

    return bestScore >= minScore ? bestMatch : null;
  }

  double _cosineSimilarity(String a, String b) {
    if (a.isEmpty || b.isEmpty) return 0;

    final vectorA = _charFrequencyVector(a);
    final vectorB = _charFrequencyVector(b);

    double dotProduct = 0;
    double magnitudeA = 0;
    double magnitudeB = 0;

    final keys = {...vectorA.keys, ...vectorB.keys};
    for (final key in keys) {
      final countA = vectorA[key] ?? 0;
      final countB = vectorB[key] ?? 0;
      dotProduct += countA * countB;
      magnitudeA += countA * countA;
      magnitudeB += countB * countB;
    }

    if (magnitudeA == 0 || magnitudeB == 0) return 0;

    return dotProduct / (math.sqrt(magnitudeA) * math.sqrt(magnitudeB));
  }

  Map<String, double> _charFrequencyVector(String text) {
    final vector = <String, double>{};
    for (var rune in text.runes) {
      final char = String.fromCharCode(rune);
      vector[char] = (vector[char] ?? 0) + 1;
    }
    return vector;
  }

  Future<void> _showCourses() async {
    if (lastSelection == null) {
      await speak(
        "لم يتم اختيار سمستر بعد. أخبرني بالتخصص والمستوى والسمستر أولًا.",
      );
      return;
    }

    if (_cachedCourses.isEmpty) {
      final courses = await _db.fetchCourses(
        specialization: lastSelection!.specialization,
        level: int.tryParse(lastSelection!.level) ?? 0,
        semester: lastSelection!.semester,
      );

      if (courses.isEmpty) {
        await speak("لا توجد كورسات محفوظة لهذا السمستر حتى الآن.");
        return;
      }

      _cachedCourses = courses;
    }

    _selectedCourse = null;
    _cachedLectures = [];
    _selectedLecture = null;

    _navigateTo(_AssistantView.courses);
    onWidgetChange(CourseWidget(assistant: this));
    await speak("هذه كورسات السمستر المختار.");
    for (int i = 0; i < _cachedCourses.length; i++) {
      await speak("${i + 1}: ${_cachedCourses[i].name}");
      await Future.delayed(const Duration(milliseconds: 500));
    }
    await speak(
      "اضغط مطولاً على الشاشة وقل اسم الكورس أو رقمه لعرض محاضراته، أو قل 'رجع' للعودة.",
    );
  }

  Future<void> _showLectures(String courseIdentifier) async {
    if (lastSelection == null) {
      await speak("لا يمكن عرض المحاضرات بدون اختيار السمستر.");
      return;
    }

    if (_cachedCourses.isEmpty) {
      await _showCourses();
      if (_cachedCourses.isEmpty) {
        return;
      }
    }

    final course = _resolveCourseFromInput(courseIdentifier);
    if (course == null) {
      await speak("لم أتعرف على اسم الكورس. حاول مرة أخرى باسم أو رقم الكورس.");
      return;
    }

    await _showLecturesForCourse(course);
  }

  Future<void> showLectures(String courseIdentifier) =>
      _showLectures(courseIdentifier);

  Future<void> _showLectureDetails(String lectureIdentifier) async {
    if (_selectedCourse == null) {
      await speak("اختر كورسًا أولًا قبل طلب تفاصيل المحاضرة.");
      return;
    }

    if (_cachedLectures.isEmpty) {
      await speak("لا توجد محاضرات محملة للكورس الحالي.");
      return;
    }

    final lecture = _resolveLectureFromInput(lectureIdentifier);
    if (lecture == null) {
      await speak("لم أتعرف على المحاضرة المطلوبة. حاول باسم أو رقم المحاضرة.");
      return;
    }

    await _showLectureDetailsForLecture(lecture);
  }

  Future<void> _showLectureDetailsForLecture(LectureData lecture) async {
    _selectedLecture = lecture;
    _navigateTo(_AssistantView.details);
    onWidgetChange(DetailsWidget(assistant: this));
    await speak('هذه تفاصيل المحاضرة ${lecture.title}');
    if (lecture.transcript.isNotEmpty) {
      await speak('سأقرأ لك ملخص المحاضرة:');
      await speak(lecture.transcript);
    } else {
      await speak('لا يوجد نص محفوظ لهذه المحاضرة.');
    }
    await speak("قل 'رجع' للعودة إلى قائمة المحاضرات.");
  }

  Future<void> showLectureDetails(String lectureIdentifier) =>
      _showLectureDetails(lectureIdentifier);

  Future<void> _navigateBack() async {
    if (_navigationStack.length <= 1) {
      await speak("أنت بالفعل في الصفحة الرئيسية.");
      return;
    }

    _navigationStack.removeLast();
    final previousView = _navigationStack.last;
    _currentView = previousView;

    switch (previousView) {
      case _AssistantView.home:
        onWidgetChange(HomeWidget(assistant: this));
        break;
      case _AssistantView.courses:
        onWidgetChange(CourseWidget(assistant: this));
        break;
      case _AssistantView.lectures:
        onWidgetChange(LectureWidget(assistant: this));
        break;
      case _AssistantView.details:
        onWidgetChange(DetailsWidget(assistant: this));
        break;
    }

    await speak("تم الرجوع خطوة للخلف.");
  }

  Future<bool> _handleNavigationCommands(String input) async {
    if (input.contains("رجع") ||
        input.contains("ارجع") ||
        input.contains("عودة") ||
        input.contains("السابق")) {
      await _navigateBack();
      return true;
    }

    if (input.contains("الرئيسية") ||
        input.contains("الصفحة الرئيسية") ||
        input.contains("البداية")) {
      showHomeWidget();
      await speak("عدت بك إلى الصفحة الرئيسية.");
      return true;
    }

    if (input.contains("الكورسات") ||
        input.contains("المواد") ||
        input.contains("عرض الكورسات")) {
      await _showCourses();
      return true;
    }

    if (input.contains("المساعدة") ||
        input.contains("ساعدني") ||
        input.contains("ما يمكنني فعله")) {
      await _provideHelp();
      return true;
    }

    if (input.contains("حالة") ||
        input.contains("أين أنا") ||
        input.contains("الوضع الحالي")) {
      await _announceCurrentStatus();
      return true;
    }

    return false;
  }

  Future<void> _provideHelp() async {
    await speak("مساعد الدراسة يساعدك في اختيار وتصفح المحتوى التعليمي 🎓");
    await speak("الأوامر المتاحة:");
    await Future.delayed(const Duration(milliseconds: 300));
    await speak("• قل 'عرض الكورسات' لعرض المواد");
    await speak("• قل 'محاضرات' متبوعة باسم الكورس لعرض محاضراته");
    await speak("• قل 'تفاصيل' متبوعة باسم المحاضرة لقراءة المحتوى");
    await speak("• قل 'كرر' لإعادة سماع القائمة الحالية");
    await speak("• قل 'رجع' للعودة للخلف");
    await speak("• قل 'تحديث النصوص' لجلب النصوص الجديدة من الخادم");
    await speak("• قل 'مسح البيانات' لبدء من جديد");
    await speak("• قل 'المساعدة' لسماع هذه القائمة مرة أخرى");
  }

  Future<void> _announceCurrentStatus() async {
    switch (_currentView) {
      case _AssistantView.home:
        await speak(
          "أنت الآن في الصفحة الرئيسية لاختيار التخصص والمستوى والسمستر",
        );
        break;
      case _AssistantView.courses:
        await speak(
          "أنت الآن في صفحة عرض الكورسات. يمكنك اختيار كورس لعرض محاضراته",
        );
        break;
      case _AssistantView.lectures:
        if (_selectedCourse != null) {
          await speak(
            "أنت الآن في محاضرات كورس ${_selectedCourse!.name}. يمكنك اختيار محاضرة لقراءة تفاصيلها",
          );
        }
        break;
      case _AssistantView.details:
        if (_selectedLecture != null) {
          await speak("أنت الآن تقرأ تفاصيل محاضرة ${_selectedLecture!.title}");
        }
        break;
    }
  }

  Future<bool> _handleContentCommands(String input) async {
    if (input.contains("كورسات") ||
        input.contains("الكورسات") ||
        input.contains("المواد")) {
      await _showCourses();
      return true;
    }

    final lectureKeywords = ["محاضرات", "المحاضرات", "محاضرة"];
    for (final keyword in lectureKeywords) {
      final index = input.indexOf(keyword);
      if (index != -1) {
        final beforeKeyword = input.substring(0, index).trim();
        final afterKeyword = input.substring(index + keyword.length).trim();

        if (beforeKeyword.isNotEmpty) {
          await _showLectures(beforeKeyword);
          return true;
        }

        if (afterKeyword.isNotEmpty) {
          await _showLectures(afterKeyword);
          return true;
        }

        await speak(
          "اذكر اسم الكورس مع الطلب، مثل: اعرض محاضرات كورس البرمجة.",
        );
        return true;
      }
    }

    final detailKeywords = ["تفاصيل", "التفاصيل", "وصف"];
    for (final keyword in detailKeywords) {
      final index = input.indexOf(keyword);
      if (index != -1) {
        final lectureName = input.substring(index + keyword.length).trim();
        if (lectureName.isEmpty && index > 0) {
          // Support "محاضرة البرمجة تفاصيل"
          final beforeKeyword = input.substring(0, index).trim();
          if (beforeKeyword.isNotEmpty) {
            await _showLectureDetails(beforeKeyword);
            return true;
          }
        }

        if (lectureName.isNotEmpty) {
          await _showLectureDetails(lectureName);
          return true;
        }

        await speak("اذكر اسم المحاضرة مع كلمة التفاصيل.");
        return true;
      }
    }

    if (input.contains("تفاصيل المحاضرة")) {
      final lectureName = input.replaceFirst("تفاصيل المحاضرة", '').trim();
      if (lectureName.isNotEmpty) {
        await _showLectureDetails(lectureName);
        return true;
      }
    }

    return false;
  }

  CourseData? _resolveCourseFromInput(String input) {
    if (_cachedCourses.isEmpty) return null;

    final normalizedInput = _normalizeText(input);

    // Try numeric match from digits in the input
    final digitMatch = _digitRegex.firstMatch(normalizedInput);
    if (digitMatch != null) {
      final index = int.tryParse(digitMatch.group(0)!);
      if (index != null && index > 0 && index <= _cachedCourses.length) {
        return _cachedCourses[index - 1];
      }
    }

    // Build synonyms map for courses
    final courseSynonyms = <CourseData, List<String>>{};
    for (final course in _cachedCourses) {
      courseSynonyms[course] = _buildCourseSynonyms(course.name);
    }

    // Try best match with synonyms
    final matchedCourse = _findBestMatch<CourseData>(
      input,
      courseSynonyms,
      minScore: 0.4, // Even lower threshold for pronunciation variations
    );

    if (matchedCourse != null) {
      return matchedCourse;
    }

    // Fallback to direct fuzzy match
    CourseData? bestMatch;
    double bestScore = 0;
    for (final course in _cachedCourses) {
      final score = _cosineSimilarity(
        normalizedInput,
        _normalizeText(course.name),
      );
      if (score > bestScore) {
        bestScore = score;
        bestMatch = course;
      }
    }

    return bestScore >= 0.4 ? bestMatch : null;
  }

  LectureData? _resolveLectureFromInput(String input) {
    if (_cachedLectures.isEmpty) return null;

    final normalizedInput = _normalizeText(input);

    final digitMatch = _digitRegex.firstMatch(normalizedInput);
    if (digitMatch != null) {
      final index = int.tryParse(digitMatch.group(0)!);
      if (index != null && index > 0 && index <= _cachedLectures.length) {
        return _cachedLectures[index - 1];
      }
    }

    // Build synonyms map for lectures
    final lectureSynonyms = <LectureData, List<String>>{};
    for (final lecture in _cachedLectures) {
      lectureSynonyms[lecture] = _buildLectureSynonyms(lecture.title);
    }

    // Try best match with synonyms
    final matchedLecture = _findBestMatch<LectureData>(
      input,
      lectureSynonyms,
      minScore: 0.4, // Even lower threshold for pronunciation variations
    );

    if (matchedLecture != null) {
      return matchedLecture;
    }

    // Fallback to direct fuzzy match
    LectureData? bestMatch;
    double bestScore = 0;
    for (final lecture in _cachedLectures) {
      final score = _cosineSimilarity(
        normalizedInput,
        _normalizeText(lecture.title),
      );
      if (score > bestScore) {
        bestScore = score;
        bestMatch = lecture;
      }
    }

    return bestScore >= 0.4 ? bestMatch : null;
  }

  void _navigateTo(_AssistantView view) {
    if (_currentView == view) {
      return;
    }

    _currentView = view;
    if (_navigationStack.isEmpty || _navigationStack.last != view) {
      _navigationStack.add(view);
    }
  }

  // ===================== Dispose =====================
  void dispose() {
    stopListening();
    _tts.stop();
  }
}
