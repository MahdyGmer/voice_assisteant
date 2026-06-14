import 'package:flutter/material.dart';
import '../assistant/voice_assistant.dart';
import '../pages/assistant_splash_widget.dart';

class MainAssistantPage extends StatefulWidget {
  const MainAssistantPage({super.key});

  @override
  _MainAssistantPageState createState() => _MainAssistantPageState();
}

class _MainAssistantPageState extends State<MainAssistantPage> {
  late VoiceAssistant assistant;
  late Widget currentWidget;

  @override
  void initState() {
    super.initState();

    // نبدأ بعرض Splash أولاً
    currentWidget = const AssistantSplashWidget();

    assistant = VoiceAssistant(
      onWidgetChange: (widget) {
        // هنا أي تغيير من المساعد سيتم عرضه
        setState(() {
          currentWidget = widget;
        });
      },
    );

    // نهيئ المساعد
    assistant.initialize();
  }

  @override
  void dispose() {
    assistant.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: currentWidget,
    );
  }
}
