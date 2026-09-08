import 'package:flutter/material.dart';

class QuizGeneratorWizardDialog extends StatefulWidget {
  final Future<void> Function(
    int level,
    String notes,
    int questionsCount,
    int timeLimit,
  ) onGenerate;

  const QuizGeneratorWizardDialog({
    super.key,
    required this.onGenerate,
  });

  static Future<void> show(
    BuildContext context, {
    required Future<void> Function(
      int level,
      String notes,
      int questionsCount,
      int timeLimit,
    ) onGenerate,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) => QuizGeneratorWizardDialog(onGenerate: onGenerate),
    );
  }

  @override
  State<QuizGeneratorWizardDialog> createState() =>
      _QuizGeneratorWizardDialogState();
}

class _QuizGeneratorWizardDialogState extends State<QuizGeneratorWizardDialog> {
  int _selectedLevel = 1;
  int _selectedQuestionsCount = 7;
  int _selectedTimeLimit = 15;
  final TextEditingController _notesController = TextEditingController();

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1E293B),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
      ),
      title: const Row(
        children: [
          Icon(Icons.auto_awesome, color: Colors.purpleAccent),
          SizedBox(width: 10),
          Text(
            'صانع الاختبارات الذكي',
            style: TextStyle(color: Colors.white, fontSize: 18),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'المستوى التدريبي:',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(10),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: _selectedLevel,
                  dropdownColor: const Color(0xFF0F172A),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                  isExpanded: true,
                  items: [1, 2, 3, 4, 5]
                      .map(
                        (e) => DropdownMenuItem(
                          value: e,
                          child: Text('متدربي المستوى $e'),
                        ),
                      )
                      .toList(),
                  onChanged: (val) =>
                      setState(() => _selectedLevel = val!),
                ),
              ),
            ),
            const SizedBox(height: 15),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'عدد الأسئلة:',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: _selectedQuestionsCount,
                            dropdownColor: const Color(0xFF0F172A),
                            style: const TextStyle(
                              color: Colors.purpleAccent,
                              fontWeight: FontWeight.bold,
                            ),
                            isExpanded: true,
                            items: [5, 7, 10, 15, 20]
                                .map(
                                  (e) => DropdownMenuItem(
                                    value: e,
                                    child: Text('$e أسئلة'),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) => setState(
                              () => _selectedQuestionsCount = val!,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'الوقت المخصص:',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: _selectedTimeLimit,
                            dropdownColor: const Color(0xFF0F172A),
                            style: const TextStyle(
                              color: Colors.orangeAccent,
                              fontWeight: FontWeight.bold,
                            ),
                            isExpanded: true,
                            items: [5, 10, 15, 20, 30, 45, 60]
                                .map(
                                  (e) => DropdownMenuItem(
                                    value: e,
                                    child: Text('$e دقيقة'),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) => setState(
                              () => _selectedTimeLimit = val!,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 15),
            const Text(
              'نقاط التركيز (اختياري):',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notesController,
              style: const TextStyle(color: Colors.white),
              maxLines: 2,
              decoration: InputDecoration(
                hintText: 'مثال: ركز على الهبوط الاضطراري...',
                hintStyle: const TextStyle(
                  color: Colors.white38,
                  fontSize: 12,
                ),
                filled: true,
                fillColor: const Color(0xFF0F172A),
                border: OutlineInputBorder(
                  borderSide: BorderSide.none,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'إلغاء',
            style: TextStyle(color: Colors.white54),
          ),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.purpleAccent,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          icon: const Icon(Icons.memory, size: 18),
          label: const Text(
            'توليد الاختبار',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          onPressed: () {
            final notes = _notesController.text.trim();
            final level = _selectedLevel;
            final count = _selectedQuestionsCount;
            final time = _selectedTimeLimit;
            Navigator.pop(context);
            widget.onGenerate(
              level,
              notes.isNotEmpty ? notes : 'المواضيع التدريبية الأساسية',
              count,
              time,
            );
          },
        ),
      ],
    );
  }
}