import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:drone_academy/services/api_service.dart';

final cloudinary = CloudinaryPublic('dvocrpapc', 'ml_default', cache: false);

class AddQuizScreen extends StatefulWidget {
  final Map<String, dynamic>? quizToEdit;
  const AddQuizScreen({super.key, this.quizToEdit});

  @override
  State<AddQuizScreen> createState() => _AddQuizScreenState();
}

class _AddQuizScreenState extends State<AddQuizScreen> {
  final _formKey = GlobalKey<FormState>();
  String _title = '';
  int _level = 1;
  bool _isSubmitting = false;
  final List<QuestionData> _questions = [];

  final Color bgDark = const Color(0xFF0F172A);
  final Color cardDark = const Color(0xFF1E293B);
  final Color accentColor = const Color(0xFF38BDF8);

  @override
  void initState() {
    super.initState();
    if (widget.quizToEdit != null) {
      _title = widget.quizToEdit!['title'] ?? '';
      _level = widget.quizToEdit!['level'] ?? 1;
      final qList = widget.quizToEdit!['questions'] as List;
      for (var qData in qList) {
        final q = QuestionData(type: qData['type'] ?? 'multiple_choice');
        q.questionController.text = qData['questionText'] ?? '';
        q.imageUrlController.text = qData['imageUrl'] ?? '';
        q.correctOptionIndex = qData['correctOptionIndex'] ?? 0;
        if (qData['options'] != null) {
          final opts = qData['options'] as List;
          for (
            int i = 0;
            i < opts.length && i < q.optionControllers.length;
            i++
          ) {
            q.optionControllers[i].text = opts[i];
          }
        }
        _questions.add(q);
      }
    }
  }

  void _addQuestion(String type) {
    setState(() {
      _questions.add(QuestionData(type: type));
    });
  }

  @override
  void dispose() {
    for (var q in _questions) {
      q.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    bool isEdit = widget.quizToEdit != null;
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: bgDark,
        appBar: AppBar(
          title: Text(
            isEdit ? 'تعديل بيانات المهمة' : 'تصميم مهمة جديدة',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          backgroundColor: bgDark,
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _buildHeaderCard(),
              const SizedBox(height: 30),
              _buildTacticalLabel('تكوين مصفوفة الأسئلة'),
              const SizedBox(height: 12),
              _buildTypeSelector(),
              const SizedBox(height: 20),
              ...List.generate(
                _questions.length,
                (i) => QuestionEditorItem(
                  key: ObjectKey(_questions[i]),
                  questionData: _questions[i],
                  index: i,
                  onDelete: () {
                    setState(() {
                      _questions[i].dispose();
                      _questions.removeAt(i);
                    });
                  },
                ),
              ),
              const SizedBox(height: 30),
              _buildSubmitButton(),
              const SizedBox(height: 50),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: cardDark,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accentColor.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _inputLabel('عنوان المهمة الفني'),
          TextFormField(
            initialValue: _title,
            style: const TextStyle(color: Colors.white),
            decoration: _tacticalInputDeco('أدخل مسمى المهمة...', Icons.radar),
            onChanged: (v) => _title = v,
          ),
          const SizedBox(height: 20),
          _inputLabel('رتبة الصعوبة'),
          DropdownButtonFormField<int>(
            dropdownColor: cardDark,
            initialValue: _level,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
            decoration: _tacticalInputDeco('المستوى', Icons.military_tech),
            items: [1, 2, 3]
                .map(
                  (l) => DropdownMenuItem(
                    value: l,
                    child: Text(
                      'المستوى التدريبي $l',
                      style: TextStyle(color: accentColor),
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) => setState(() => _level = v!),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeSelector() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _typeChip(
          'خيارات',
          Icons.list_alt,
          Colors.indigoAccent,
          'multiple_choice',
        ),
        _typeChip('صح / خطأ', Icons.rule, Colors.tealAccent, 'true_false'),
        _typeChip('كتابي', Icons.edit_note, Colors.orangeAccent, 'short_text'),
      ],
    );
  }

  Widget _typeChip(String label, IconData icon, Color color, String type) {
    return ActionChip(
      backgroundColor: cardDark,
      side: BorderSide(color: color.withValues(alpha: 0.3)),
      avatar: Icon(icon, size: 16, color: color),
      label: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
      onPressed: () => _addQuestion(type),
    );
  }

  Widget _buildSubmitButton() {
    bool isEdit = widget.quizToEdit != null;
    return Container(
      width: double.infinity,
      height: 55,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        gradient: LinearGradient(
          colors: [accentColor, accentColor.withValues(alpha: 0.7)],
        ),
      ),
      child: ElevatedButton(
        onPressed: _isSubmitting ? null : _submit,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
        ),
        child: Text(
          isEdit ? 'تحديث الإحداثيات' : 'بدء نشر المهمة',
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: Color(0xFF0F172A),
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (_title.isEmpty || _questions.isEmpty) return;
    setState(() => _isSubmitting = true);
    List<Map<String, dynamic>> formattedQuestions = _questions
        .map((q) => q.toMap())
        .toList();
    try {
      if (widget.quizToEdit != null) {
        await ApiService().updateQuiz(widget.quizToEdit!['id'], {
          'title': _title,
          'level': _level,
          'description':
              widget.quizToEdit!['description'] ??
              'مهمة تقييم طياري الأكاديمية',
          'type': 'theoretical',
          'questions': formattedQuestions,
        });
      } else {
        await ApiService().addQuiz(
          title: _title,
          description: 'مهمة تقييم طياري الأكاديمية',
          level: _level,
          type: 'theoretical',
          questions: formattedQuestions,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Widget _inputLabel(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8, left: 4),
    child: Text(
      t,
      style: TextStyle(
        color: accentColor.withValues(alpha: 0.7),
        fontSize: 11,
        fontWeight: FontWeight.bold,
      ),
    ),
  );

  Widget _buildTacticalLabel(String t) => Row(
    children: [
      Container(width: 3, height: 15, color: accentColor),
      const SizedBox(width: 8),
      Text(
        t,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
    ],
  );

  InputDecoration _tacticalInputDeco(String hint, IconData icon) =>
      InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white10, fontSize: 13),
        prefixIcon: Icon(icon, color: accentColor, size: 18),
        filled: true,
        fillColor: const Color(0xFF0F172A),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.03)),
        ),
      );
}

class QuestionEditorItem extends StatefulWidget {
  final QuestionData questionData;
  final int index;
  final VoidCallback onDelete;
  const QuestionEditorItem({
    super.key,
    required this.questionData,
    required this.index,
    required this.onDelete,
  });

  @override
  State<QuestionEditorItem> createState() => _QuestionEditorItemState();
}

class _QuestionEditorItemState extends State<QuestionEditorItem>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  bool _isUploading = false;
  final ImagePicker _picker = ImagePicker();

  Future<void> _pickAndUpload() async {
    final XFile? file = await _picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;
    setState(() => _isUploading = true);
    try {
      CloudinaryResponse response = await cloudinary.uploadFile(
        CloudinaryFile.fromBytesData(
          await file.readAsBytes(),
          identifier: file.name,
          folder: 'drone_academy_quizzes',
        ),
      );
      if (mounted) {
        setState(() {
          widget.questionData.imageUrlController.text = response.secureUrl;
          _isUploading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final q = widget.questionData;
    final Color accentColor = const Color(0xFF38BDF8);
    return Container(
      margin: const EdgeInsets.only(bottom: 25),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.03),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: accentColor,
                  radius: 10,
                  child: Text(
                    '${widget.index + 1}',
                    style: const TextStyle(
                      fontSize: 10,
                      color: Colors.black,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'بيانات السؤال',
                  style: TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(
                    Icons.delete_sweep_outlined,
                    color: Colors.redAccent,
                    size: 20,
                  ),
                  onPressed: widget.onDelete,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _subLabel('نص السؤال'),
                TextFormField(
                  controller: q.questionController,
                  maxLines: 2,
                  style: const TextStyle(color: Colors.white),
                  decoration: _innerDeco('اكتب نص السؤال هنا...'),
                ),
                const SizedBox(height: 20),
                _subLabel('الوسائط البصرية'),
                GestureDetector(
                  onTap: _isUploading ? null : _pickAndUpload,
                  child: Container(
                    height: 140,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.1),
                      ),
                    ),
                    child: _isUploading
                        ? Center(
                            child: CircularProgressIndicator(
                              color: accentColor,
                            ),
                          )
                        : q.imageUrlController.text.isNotEmpty
                        ? Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(15),
                                child: Image.network(
                                  q.imageUrlController.text,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const Center(
                                    child: Icon(Icons.broken_image_outlined),
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 8,
                                right: 8,
                                child: CircleAvatar(
                                  backgroundColor: Colors.black54,
                                  child: IconButton(
                                    icon: const Icon(
                                      Icons.close,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                    onPressed: () => setState(
                                      () => q.imageUrlController.clear(),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.add_photo_alternate_outlined,
                                color: accentColor.withValues(alpha: 0.4),
                                size: 35,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'رفع صورة توضيحية',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.white24,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
                if (q.type != 'short_text') ...[
                  const SizedBox(height: 25),
                  _subLabel('تحديد مصفوفة الإجابة'),
                  RadioGroup<int>(
                    groupValue: q.correctOptionIndex,
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => q.correctOptionIndex = value);
                      }
                    },
                    child: Column(
                      children: List.generate(
                        q.type == 'multiple_choice' ? 4 : 2,
                        (i) => _buildOpt(i, q, accentColor),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _subLabel(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      t,
      style: const TextStyle(
        color: Colors.white38,
        fontSize: 11,
        fontWeight: FontWeight.bold,
      ),
    ),
  );

  InputDecoration _innerDeco(String h) => InputDecoration(
    hintText: h,
    hintStyle: const TextStyle(color: Colors.white10, fontSize: 13),
    filled: true,
    fillColor: const Color(0xFF0F172A),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
  );

  Widget _buildOpt(int i, QuestionData q, Color accent) {
    bool sel = q.correctOptionIndex == i;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: sel ? accent.withValues(alpha: 0.05) : const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: sel
              ? accent.withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.03),
        ),
      ),
      child: Row(
        children: [
          Radio<int>(value: i, activeColor: accent),
          Expanded(
            child: TextFormField(
              controller: q.optionControllers[i],
              enabled: q.type == 'multiple_choice',
              style: TextStyle(
                color: sel ? Colors.white : Colors.white60,
                fontSize: 13,
              ),
              decoration: const InputDecoration(
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(horizontal: 5),
              ),
            ),
          ),
          if (sel)
            Padding(
              padding: const EdgeInsets.only(right: 15),
              child: Icon(Icons.verified, color: accent, size: 16),
            ),
        ],
      ),
    );
  }
}

class QuestionData {
  final String type;
  final TextEditingController questionController = TextEditingController();
  final TextEditingController imageUrlController = TextEditingController();
  final List<TextEditingController> optionControllers = [];
  int correctOptionIndex = 0;

  QuestionData({required this.type}) {
    if (type == 'multiple_choice') {
      for (int i = 0; i < 4; i++) {
        optionControllers.add(TextEditingController());
      }
    } else if (type == 'true_false') {
      optionControllers.addAll([
        TextEditingController(text: 'صح'),
        TextEditingController(text: 'خطأ'),
      ]);
    }
  }

  void dispose() {
    questionController.dispose();
    imageUrlController.dispose();
    for (var c in optionControllers) {
      c.dispose();
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'questionText': questionController.text,
      'imageUrl': imageUrlController.text,
      'type': type,
      'points': 10,
      if (type != 'short_text')
        'options': optionControllers.map((c) => c.text).toList(),
      if (type != 'short_text') 'correctOptionIndex': correctOptionIndex,
    };
  }
}
