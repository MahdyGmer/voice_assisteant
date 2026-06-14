import 'package:flutter/material.dart';
import '../assistant/voice_assistant.dart';

class DetailsWidget extends StatelessWidget {
  final VoiceAssistant assistant;

  const DetailsWidget({super.key, required this.assistant});


  @override
  Widget build(BuildContext context) {
    final selectedLecture = assistant.selectedLecture;
    final selectedCourse = assistant.selectedCourse;

    if (selectedLecture == null || selectedCourse == null) {
      return const Scaffold(
        body: Center(
          child: Text(
            'اختر محاضرة لعرض تفاصيلها أو استخدم أمرًا صوتيًا مثل: تفاصيل المحاضرة ...',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          selectedLecture.title,
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'الكورس: ${selectedCourse.name}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    if (selectedCourse.description.isNotEmpty)
                      Text(
                        selectedCourse.description,
                        style: const TextStyle(fontSize: 16),
                      ),
                    const SizedBox(height: 24),
                    Text(
                      'عنوان المحاضرة',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      selectedLecture.title,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    // if (selectedLecture.timestamp != null)
                    //   Row(
                    //     children: [
                    //       const Icon(Icons.access_time, size: 16, color: Colors.grey),
                    //       const SizedBox(width: 4),
                    //       Text(
                    //         'تم التحديث: ${_formatTimestamp(selectedLecture.timestamp!)}',
                    //         style: const TextStyle(
                    //           fontSize: 14,
                    //           color: Colors.grey,
                    //           fontStyle: FontStyle.italic,
                    //         ),
                    //       ),
                    //     ],
                    //   ),
                    const SizedBox(height: 16),
                    Text(
                      'محتوى المحاضرة',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      selectedLecture.transcript.isNotEmpty
                          ? selectedLecture.transcript
                          : 'لا يوجد نص محفوظ لهذه المحاضرة بعد.',
                      style: const TextStyle(fontSize: 16, height: 1.5),
                    ),
                    const SizedBox(height: 16),
                    if (selectedLecture.audioUrl != null && selectedLecture.audioUrl!.isNotEmpty)
                      Row(
                        children: [
                          const Icon(Icons.audiotrack, color: Colors.green),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'ملف صوتي متاح: ${selectedLecture.audioUrl}',
                              style: const TextStyle(decoration: TextDecoration.underline),
                            ),
                          ),
                        ],
                      ),
                    if (selectedLecture.pdfUrl != null && selectedLecture.pdfUrl!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8.0),
                        child: Row(
                          children: [
                            const Icon(Icons.picture_as_pdf, color: Colors.red),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'ملف PDF متاح: ${selectedLecture.pdfUrl}',
                                style: const TextStyle(decoration: TextDecoration.underline),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
