import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../assistant/voice_assistant.dart';
import '../database/models.dart';

class LectureWidget extends StatefulWidget {
  final VoiceAssistant assistant;

  const LectureWidget({super.key, required this.assistant});

  @override
  State<LectureWidget> createState() => _LectureWidgetState();
}

class _LectureWidgetState extends State<LectureWidget> {
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isListening = false;
  String _spokenText = '';

  @override
  void initState() {
    super.initState();
    _initializeSpeech();
  }

  Future<void> _initializeSpeech() async {
    await _speech.initialize();
  }

  Future<void> _startListening() async {
    if (!_isListening) {
      setState(() => _isListening = true);
      _speech.listen(
        localeId: 'ar_SA',
        onResult: (result) {
          setState(() {
            _spokenText = result.recognizedWords;
          });
          _processVoiceInput(_spokenText);
        },
      );
    }
  }

  void _stopListening() {
    if (_isListening) {
      _speech.stop();
      setState(() => _isListening = false);
    }
  }

  void _processVoiceInput(String input) {
    // Check for navigation commands first
    if (_handleNavigationCommands(input)) {
      return;
    }

    final normalizedInput = _normalizeText(input);
    final lectures = widget.assistant.lectures;

    LectureData? matchedLecture;
    for (final lecture in lectures) {
      if (_normalizeText(lecture.title) == normalizedInput) {
        matchedLecture = lecture;
        break;
      }
    }

    setState(() {
      // Highlight the matched lecture if found
    });

    if (matchedLecture != null) {
      widget.assistant.speak('تم اختيار محاضرة ${matchedLecture.title}');
      _handleLectureTap(context, matchedLecture);
    } else {
      widget.assistant.speak('لم أجد محاضرة تطابق "$input". حاول مرة أخرى.');
    }
  }

  bool _handleNavigationCommands(String input) {
    if (input.contains("رجع") ||
        input.contains("ارجع") ||
        input.contains("عودة") ||
        input.contains("السابق")) {
      widget.assistant.navigateBack();
      return true;
    }

    if (input.contains("الرئيسية") ||
        input.contains("الصفحة الرئيسية") ||
        input.contains("البداية")) {
      widget.assistant.showHomeWidget();
      widget.assistant.speak("عدت بك إلى الصفحة الرئيسية.");
      return true;
    }

    return false;
  }

  String _normalizeText(String text) {
    var result = text.toLowerCase();
    const charNormalizations = {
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
    charNormalizations.forEach((key, value) {
      result = result.replaceAll(key, value);
    });
    result = result.replaceAll(
      RegExp(
        r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06DC\u06DF-\u06E8\u06EA-\u06ED]',
      ),
      '',
    );
    result = result.replaceAll(RegExp(r'[^0-9\u0621-\u064A]'), ' ');
    return result.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  void _handleLectureTap(BuildContext context, LectureData lecture) async {
    // إيقاف الكلام الحالي قبل بدء عملية جديدة
    await widget.assistant.stopSpeaking();
    await widget.assistant.speak('سأعرض تفاصيل المحاضرة ${lecture.title}');
    await widget.assistant.showLectureDetails(lecture.id);
  }

  @override
  Widget build(BuildContext context) {
    final selectedCourse = widget.assistant.selectedCourse;
    final lectures = widget.assistant.lectures;

    if (selectedCourse == null) {
      return const Center(
        child: Text(
          'اختر كورسًا لعرض محاضراته أو استخدم أمرًا صوتيًا مثل: اعرض محاضرات كورس ...',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 18),
        ),
      );
    }

    if (lectures.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            'محاضرات ${selectedCourse.name}',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          centerTitle: true,
        ),
        body: const Center(
          child: Text(
            'لا توجد محاضرات محفوظة لهذا الكورس.',
            style: TextStyle(fontSize: 18),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'محاضرات ${selectedCourse.name}',
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(_isListening ? Icons.mic : Icons.mic_none),
            onPressed: _isListening ? _stopListening : _startListening,
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              // Voice status indicator
              if (_isListening || _spokenText.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _isListening
                        ? Colors.purple.shade50
                        : Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _isListening
                          ? Colors.purple.shade200
                          : Colors.orange.shade200,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _isListening ? Icons.mic : Icons.mic_none,
                        color: _isListening ? Colors.purple : Colors.orange,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _isListening
                              ? 'استمع... قل اسم المحاضرة أو رقمها'
                              : _spokenText.isNotEmpty
                                  ? 'سمعت: $_spokenText'
                                  : 'اضغط على الميكروفون للبدء',
                          style: TextStyle(
                            color: _isListening ? Colors.purple : Colors.orange,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // Available options display
              Container(
                padding: const EdgeInsets.all(16),
                margin: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'المحاضرات المتاحة (${lectures.length}):',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: lectures.asMap().entries.map((entry) {
                        final index = entry.key + 1;
                        final lecture = entry.value;
                        return Chip(
                          label: Text('$index. ${lecture.title}'),
                          backgroundColor: Colors.white,
                          side: BorderSide(color: Colors.grey.shade300),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: lectures.length,
                  itemBuilder: (context, index) {
                    final lecture = lectures[index];
                    final isSelected = widget.assistant.selectedLecture?.id == lecture.id;
                    return Card(
                      elevation: isSelected ? 6 : 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color:
                              isSelected
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: ListTile(
                        leading: CircleAvatar(child: Text('${index + 1}')),
                        title: Text(
                          lecture.title,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle:
                            lecture.transcript.isNotEmpty
                                ? Text(
                                  lecture.transcript,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                )
                                : null,
                        trailing: const Icon(Icons.info_outline),
                        onTap: () => _handleLectureTap(context, lecture),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),

          // Voice control overlay
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () {
                if (_isListening) {
                  _stopListening();
                } else {
                  _startListening();
                }
              },
              onLongPressStart: (_) {
                widget.assistant.stopSpeaking();
                _startListening();
              },
              onLongPressEnd: (_) {
                _stopListening();
              },
            ),
          ),
        ],
      ),
    );
  }
}
