import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../assistant/voice_assistant.dart';
import '../services/firebase_service.dart';

class HomeWidget extends StatefulWidget {
  final VoiceAssistant assistant;
  const HomeWidget({super.key, required this.assistant});

  @override
  State<HomeWidget> createState() => _HomeWidgetState();
}

class _HomeWidgetState extends State<HomeWidget> {
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isListening = false;
  String _spokenText = '';

  List<String> _specializations = [];
  List<int> _levels = [];
  List<String> _semesters = [];

  String? _selectedSpecialization;

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initializeSpeech();
    if (widget.assistant.currentStep != 'name') {
      _loadSpecializations();
    } else {
      _isLoading = false;
    }
  }

  Future<void> _initializeSpeech() async {
    await _speech.initialize();
  }

  Future<void> _startListening() async {
    if (!_isListening) {
      setState(() => _isListening = true);
      _speech.listen(
        localeId: 'ar_SA',
        onResult: (result) async {
          setState(() {
            _spokenText = result.recognizedWords;
          });
          await _processVoiceInput(_spokenText);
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

  Future<void> _processVoiceInput(String input) async {
    // Handle voice input based on current step
    switch (widget.assistant.currentStep) {
      case 'name':
        // Handle name input directly
        final trimmedInput = input.trim();
        if (trimmedInput.isNotEmpty) {
          widget.assistant.pendingName = trimmedInput;
          widget.assistant.speak("هل اسمك $trimmedInput صحيح؟ قل نعم أو لا.");
          widget.assistant.currentStep = 'name_confirmation';
          setState(() {}); // Update UI to reflect the change
        }
        break;

      case 'name_confirmation':
        final trimmedInput = input.trim();
        if (trimmedInput.contains('نعم') ||
            trimmedInput.contains('أيوه') ||
            trimmedInput.contains('اه')) {
          // Save the name and proceed
          await widget.assistant.saveUserName(widget.assistant.pendingName);
          widget.assistant.speak("تشرفت بمعرفتك يا ${widget.assistant.pendingName}!");
          widget.assistant.pendingName = '';
          widget.assistant.currentStep = 'specialization';
          widget.assistant.speak("الآن سننتقل لاختيار التخصص، المستوى، والسمستر");
          _loadSpecializations();
        } else if (trimmedInput.contains('لا') || trimmedInput.contains('لأ')) {
          widget.assistant.pendingName = '';
          widget.assistant.currentStep = 'name';
          widget.assistant.speak("حسنًا، ممكن تقول لي اسمك مرة أخرى.");
          setState(() {}); // Update UI to go back to name input
        } else {
          widget.assistant.speak("لم أفهم، قل نعم أو لا من فضلك.");
        }
        break;

      case 'specialization':
        widget.assistant.handleSpecialization(input);
        break;

      case 'level':
        widget.assistant.handleLevel(input);
        break;

      case 'semester':
        widget.assistant.handleSemester(input);
        break;
    }
  }

  Future<void> _loadSpecializations() async {
    _specializations = await FirebaseService().getSpecializations();
    _isLoading = false;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (widget.assistant.currentStep == 'name') {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          actions: [
            IconButton(
              icon: Icon(_isListening ? Icons.mic : Icons.mic_none),
              onPressed: _isListening ? _stopListening : _startListening,
              color: Colors.white,
            ),
          ],
        ),
        body: Stack(
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF1a1a1a),
                    Color(0xFF2d2d2d),
                  ], // Black gradient to match image
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      'images/image2.gif',
                      fit: BoxFit.contain,
                      height: 200,
                      errorBuilder: (context, error, stackTrace) {
                        return const Icon(
                          Icons.person,
                          size: 120,
                          color: Colors.white,
                        );
                      },
                    ),
                    const SizedBox(height: 40),
                    Container(
                      padding: const EdgeInsets.all(20),
                      margin: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.2),
                          width: 1,
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            'مرحباً بك! 👋',
                            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'أنا مساعدك الدراسي الصوتي',
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              color: Colors.white.withOpacity(0.9),
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 24),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: _isListening
                                  ? Colors.red.withOpacity(0.2)
                                  : Colors.white.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _isListening
                                    ? Colors.red.withOpacity(0.5)
                                    : Colors.white.withOpacity(0.3),
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  _isListening ? Icons.mic : Icons.mic_none,
                                  color: _isListening ? Colors.red : Colors.white,
                                  size: 32,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _isListening
                                      ? 'استمع... قل اسمك'
                                      : _spokenText.isNotEmpty
                                          ? 'سمعت: $_spokenText'
                                          : 'اضغط مطولاً أو على الميكروفون للبدء',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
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
                child: Container(
                  color: Colors.transparent, // Invisible overlay for touch
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 80,
        title: const Text(
          'اختيار التخصص/المستوى/السمستر',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.bold,
            fontSize: 20,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(_isListening ? Icons.mic : Icons.mic_none),
            onPressed: _isListening ? _stopListening : _startListening,
          ),
        ],
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF1a1a1a), Color(0xFF2d2d2d)], // Black gradient
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        elevation: 8,
      ),
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFFf5f5f5),
                  Color(0xFFe0e0e0),
                ], // Light grey gradient
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: _isLoading
                ? const Center(
                  child: CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Color(0xFF1a1a1a),
                    ),
                  ),
                )
                : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    // Voice status indicator
                    if (_isListening || _spokenText.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: _isListening
                              ? Colors.blue.shade50
                              : Colors.green.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isListening
                                ? Colors.blue.shade200
                                : Colors.green.shade200,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _isListening ? Icons.mic : Icons.check_circle,
                              color: _isListening ? Colors.blue : Colors.green,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _isListening
                                    ? 'استمع... قل اسم التخصص/المستوى/السمستر'
                                    : _spokenText.isNotEmpty
                                        ? 'سمعت: $_spokenText'
                                        : 'اضغط على الميكروفون للبدء',
                                style: TextStyle(
                                  color: _isListening ? Colors.blue : Colors.green,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    _buildSectionTitle('التخصصات المتاحة 🎓'),
                    // Display available specializations
                    if (_specializations.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(16),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'التخصصات (${_specializations.length}):',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: _specializations.map((spec) {
                                return Chip(
                                  label: Text(spec),
                                  backgroundColor: Colors.white,
                                  side: BorderSide(color: Colors.grey.shade300),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),

                    ..._specializations.map(
                      (spec) => _buildSelectionCard(
                        title: spec,
                        onTap: () async {
                          _selectedSpecialization = spec;
                          await widget.assistant.handleSpecialization(spec);
                          _levels = await FirebaseService().getLevels(spec);
                          setState(() {});
                        },
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (_levels.isNotEmpty) ...[
                      _buildSectionTitle('المستويات 📚'),
                      // Display available levels
                      Container(
                        padding: const EdgeInsets.all(16),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'المستويات (${_levels.length}):',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: _levels.map((lvl) {
                                return Chip(
                                  label: Text('المستوى $lvl'),
                                  backgroundColor: Colors.white,
                                  side: BorderSide(color: Colors.grey.shade300),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),

                      ..._levels.map(
                        (lvl) => _buildSelectionCard(
                          title: 'المستوى $lvl',
                          onTap: () async {
                            await widget.assistant.handleLevel('$lvl');
                            _semesters = await FirebaseService().getSemesters(
                              _selectedSpecialization!,
                              lvl,
                            );
                            setState(() {});
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    if (_semesters.isNotEmpty) ...[
                      _buildSectionTitle('السمسترات 📅'),
                      // Display available semesters
                      Container(
                        padding: const EdgeInsets.all(16),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'السمسترات (${_semesters.length}):',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: _semesters.map((sem) {
                                return Chip(
                                  label: Text(sem),
                                  backgroundColor: Colors.white,
                                  side: BorderSide(color: Colors.grey.shade300),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),

                      ..._semesters.map(
                        (sem) => _buildSelectionCard(
                          title: sem,
                          onTap: () async {
                            await widget.assistant.handleSemester(sem);
                            setState(() {});
                          },
                        ),
                      ),
                    ],
                  ],
                ),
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

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.bold,
          color: Color(0xFF1a1a1a), // Black
        ),
        textAlign: TextAlign.center,
      ),
    );
  }

  Widget _buildSelectionCard({
    required String title,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 6,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Colors.white, Color(0xFFf5f5f5)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Color(0xFF1a1a1a).withOpacity(0.1),
            width: 1,
          ),
        ),
        child: ListTile(
          title: Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1a1a1a),
            ),
          ),
          trailing: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Color(0xFF1a1a1a),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.arrow_forward_ios,
              color: Colors.white,
              size: 16,
            ),
          ),
          onTap: () {
            // إيقاف الكلام الحالي قبل تنفيذ الأمر الجديد
            widget.assistant.stopSpeaking();
            onTap();
          },
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }
}
