import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../assistant/voice_assistant.dart';
import '../database/models.dart';

class AnimatedCourseCard extends StatefulWidget {
  final CourseData course;
  final bool isSelected;
  final bool isHighlighted;
  final VoidCallback onTap;

  const AnimatedCourseCard({
    super.key,
    required this.course,
    required this.isSelected,
    required this.isHighlighted,
    required this.onTap,
  });

  @override
  State<AnimatedCourseCard> createState() => _AnimatedCourseCardState();
}

class _AnimatedCourseCardState extends State<AnimatedCourseCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: widget.isSelected ? 0.98 : 0.95,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    ));

    _opacityAnimation = Tween<double>(
      begin: 1.0,
      end: 0.8,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    ));
  }

  @override
  void didUpdateWidget(AnimatedCourseCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSelected != oldWidget.isSelected ||
        widget.isHighlighted != oldWidget.isHighlighted) {
      if (widget.isSelected || widget.isHighlighted) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.scale(
          scale: _scaleAnimation.value,
          child: Opacity(
            opacity: widget.isSelected ? _opacityAnimation.value : 1.0,
            child: Card(
              elevation: widget.isSelected || widget.isHighlighted ? 8 : 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: widget.isSelected
                      ? Theme.of(context).primaryColor
                      : widget.isHighlighted
                          ? Colors.green
                          : Colors.transparent,
                  width: widget.isSelected || widget.isHighlighted ? 2 : 0,
                ),
              ),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: LinearGradient(
                    colors: widget.isSelected
                        ? [Theme.of(context).primaryColor, Theme.of(context).primaryColor.withOpacity(0.8)]
                        : widget.isHighlighted
                            ? [Colors.green.shade50, Colors.white]
                            : [Colors.white, const Color(0xFFF8FAFC)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: widget.isHighlighted
                        ? Colors.green
                        : widget.isSelected
                            ? Theme.of(context).primaryColor
                            : Theme.of(context).primaryColor.withOpacity(0.1),
                    child: Text(
                      '${widget.course.name.characters.first}',
                      style: TextStyle(
                        color: widget.isHighlighted || widget.isSelected
                            ? Colors.white
                            : Theme.of(context).primaryColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Text(
                    widget.course.name,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: widget.isSelected || widget.isHighlighted
                          ? (widget.isSelected ? Colors.white : Colors.green.shade800)
                          : const Color(0xFF1E293B),
                    ),
                  ),
                  subtitle: widget.course.description.isNotEmpty
                      ? Text(
                          widget.course.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: widget.isSelected
                                ? Colors.white.withOpacity(0.8)
                                : const Color(0xFF64748B),
                          ),
                        )
                      : null,
                  trailing: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: widget.isSelected || widget.isHighlighted
                          ? Colors.white
                          : Theme.of(context).primaryColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.arrow_forward_ios,
                      color: widget.isSelected || widget.isHighlighted
                          ? Theme.of(context).primaryColor
                          : Colors.white,
                      size: 16,
                    ),
                  ),
                  onTap: widget.onTap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class CourseWidget extends StatefulWidget {
  final VoiceAssistant assistant;

  const CourseWidget({super.key, required this.assistant});

  @override
  State<CourseWidget> createState() => _CourseWidgetState();
}

class _CourseWidgetState extends State<CourseWidget> {
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isListening = false;
  String _spokenText = '';
  CourseData? _highlightedCourse;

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
    final courses = widget.assistant.courses;

    CourseData? matchedCourse;
    for (final course in courses) {
      if (_normalizeText(course.name) == normalizedInput) {
        matchedCourse = course;
        break;
      }
    }

    setState(() {
      _highlightedCourse = matchedCourse;
    });

    if (matchedCourse != null) {
      widget.assistant.speak('تم اختيار كورس ${matchedCourse.name}');
      _handleCourseSelection(matchedCourse);
    } else {
      widget.assistant.speak('لم أجد كورس يطابق "$input". حاول مرة أخرى.');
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

  void _handleCourseSelection(CourseData course) async {
    // إيقاف الكلام الحالي قبل بدء عملية جديدة
    await widget.assistant.stopSpeaking();
    await widget.assistant.speak('سأعرض محاضرات كورس ${course.name}');
    await widget.assistant.showLectures(course.id);
  }

  void _handleCourseTap(BuildContext context, CourseData course) async {
    await widget.assistant.stopSpeaking();
    _handleCourseSelection(course);
  }

  @override
  Widget build(BuildContext context) {
    final courses = widget.assistant.courses;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'كورسات السمستر',
          style: TextStyle(fontFamily: 'Cairo'),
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
          courses.isEmpty
              ? const Center(
                  child: Text(
                    'لا توجد كورسات محفوظة بعد. استخدم الأوامر الصوتية لتحميلها.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18),
                  ),
                )
              : Column(
                  children: [
                    // Voice status indicator
                    if (_isListening || _spokenText.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _isListening
                              ? Colors.red.shade50
                              : Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isListening
                                ? Colors.red.shade200
                                : Colors.blue.shade200,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _isListening ? Icons.mic : Icons.mic_none,
                              color: _isListening ? Colors.red : Colors.blue,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _isListening
                                    ? 'استمع... قل اسم الكورس أو رقمه'
                                    : _spokenText.isNotEmpty
                                        ? 'سمعت: $_spokenText'
                                        : 'اضغط على الميكروفون للبدء',
                                style: TextStyle(
                                  color: _isListening ? Colors.red : Colors.blue,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Available options display
                    if (courses.isNotEmpty)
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
                              'الكورسات المتاحة (${courses.length}):',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: courses.asMap().entries.map((entry) {
                                final index = entry.key + 1;
                                final course = entry.value;
                                return Chip(
                                  label: Text('$index. ${course.name}'),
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
                        itemCount: courses.length,
                        itemBuilder: (context, index) {
                          final course = courses[index];
                          final isSelected =
                              widget.assistant.selectedCourse?.id == course.id;
                          final isHighlighted =
                              _highlightedCourse?.id == course.id;
                          return AnimatedCourseCard(
                            course: course,
                            isSelected: isSelected,
                            isHighlighted: isHighlighted,
                            onTap: () => _handleCourseTap(context, course),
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
