import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:drone_academy/services/api_service.dart';

// ✅ إعداد Cloudinary بالتفاصيل الخاصة بك
final cloudinary = CloudinaryPublic('dvocrpapc', 'ml_default', cache: false);

class AdminQuizzesScreen extends StatefulWidget {
  const AdminQuizzesScreen({super.key});
  @override
  _AdminQuizzesScreenState createState() => _AdminQuizzesScreenState();
}

class _AdminQuizzesScreenState extends State<AdminQuizzesScreen> {
  bool _isLoading = true;
  List<dynamic> _quizzes = [];

  // ألوان الهوية التكتيكية الموحدة
  final Color bgDark = const Color(0xFF0F172A);
  final Color cardDark = const Color(0xFF1E293B);
  final Color accentColor = const Color(0xFF38BDF8);

  @override
  void initState() {
    super.initState();
    _loadQuizzes();
  }

  Future<void> _loadQuizzes() async {
    setState(() => _isLoading = true);
    try {
      final quizzes = await ApiService().fetchQuizzes();
      setState(() {
        _quizzes = quizzes;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  void _confirmDelete(String id) {
    showDialog(
      context: context,
      builder: (context) => Theme(
        data: ThemeData.dark(),
        child: AlertDialog(
          backgroundColor: cardDark,
          title: const Text('تأكيد الحذف التكتيكي'),
          content: const Text(
            'سيتم تدمير بيانات المهمة نهائياً من السجلات. هل أنت متأكد؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
              ),
              onPressed: () async {
                await ApiService().deleteQuiz(id);
                Navigator.pop(context);
                _loadQuizzes();
              },
              child: const Text('تأكيد الحذف'),
            ),
          ],
        ),
      ),
    );
  }

  void _showPreview(Map<String, dynamic> q) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: bgDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.8,
        expand: false,
        builder: (context, scrollController) => Column(
          children: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white10,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Text(
              q['title'] ?? 'معاينة الإحداثيات',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Divider(color: Colors.white10, height: 30),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                padding: const EdgeInsets.all(20),
                itemCount: (q['questions'] as List).length,
                itemBuilder: (context, index) {
                  final question = q['questions'][index];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 15),
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: cardDark,
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'سؤال ${index + 1}: ${question['questionText']}',
                          style: const TextStyle(color: Colors.white70),
                        ),
                        if (question['imageUrl'] != null &&
                            question['imageUrl'].isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.network(
                                question['imageUrl'],
                                height: 120,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgDark,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: bgDark,
        title: const Text(
          'منظومة الاختبارات',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(Icons.leaderboard_outlined, color: accentColor),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const QuizLeaderboardScreen()),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: accentColor))
          : _quizzes.isEmpty
          ? const Center(
              child: Text(
                'لا توجد مهمات نشطة حالياً',
                style: TextStyle(color: Colors.white24),
              ),
            )
          : RefreshIndicator(
              onRefresh: _loadQuizzes,
              color: accentColor,
              child: ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: _quizzes.length,
                itemBuilder: (context, index) =>
                    _buildQuizTile(_quizzes[index]),
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final result = await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AddQuizScreen()),
          );
          if (result == true) _loadQuizzes();
        },
        backgroundColor: accentColor,
        icon: const Icon(Icons.add_task, color: Color(0xFF0F172A)),
        label: const Text(
          'إنشاء مهمة جديدة',
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildQuizTile(Map<String, dynamic> q) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          width: 45,
          height: 45,
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(Icons.assignment_outlined, color: accentColor),
        ),
        title: Text(
          q['title'] ?? '',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 8.0),
          child: Row(
            children: [
              _buildBadge('Lvl ${q['level']}', Colors.amber),
              const SizedBox(width: 8),
              _buildBadge(
                '${q['questions']?.length ?? 0} سؤال',
                Colors.blueGrey,
              ),
            ],
          ),
        ),
        trailing: PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert, color: Colors.white38),
          color: cardDark,
          onSelected: (value) {
            if (value == 'edit') {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => AddQuizScreen(quizToEdit: q)),
              ).then((_) => _loadQuizzes());
            } else if (value == 'delete') {
              _confirmDelete(q['id']);
            } else if (value == 'preview') {
              _showPreview(q);
            }
          },
          itemBuilder: (context) => [
            _buildPopupItem(
              'preview',
              Icons.visibility_outlined,
              'معاينة الخطوط',
            ),
            _buildPopupItem('edit', Icons.edit_outlined, 'تعديل المهمة'),
            const PopupMenuDivider(height: 1),
            _buildPopupItem(
              'delete',
              Icons.delete_outline,
              'إلغاء المهمة',
              isDestructive: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  PopupMenuItem<String> _buildPopupItem(
    String value,
    IconData icon,
    String text, {
    bool isDestructive = false,
  }) {
    return PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: isDestructive ? Colors.redAccent : Colors.white70,
          ),
          const SizedBox(width: 12),
          Text(
            text,
            style: TextStyle(
              color: isDestructive ? Colors.redAccent : Colors.white70,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}

class AddQuizScreen extends StatefulWidget {
  final Map<String, dynamic>? quizToEdit;
  const AddQuizScreen({super.key, this.quizToEdit});
  @override
  _AddQuizScreenState createState() => _AddQuizScreenState();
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
    return Scaffold(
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
          // ✅ السطر المضاف لحل المشكلة: إرسال الوصف القديم أو الافتراضي لتجنب خطأ undefined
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
      Navigator.pop(context, true);
    } catch (e) {
      setState(() => _isSubmitting = false);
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
  _QuestionEditorItemState createState() => _QuestionEditorItemState();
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
        CloudinaryFile.fromFile(file.path, folder: 'drone_academy_quizzes'),
      );
      setState(() {
        widget.questionData.imageUrlController.text = response.secureUrl;
        _isUploading = false;
      });
    } catch (e) {
      setState(() => _isUploading = false);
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
                      border: Border.all(color: accentColor.withValues(alpha: 0.1)),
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
                  ...List.generate(
                    q.type == 'multiple_choice' ? 4 : 2,
                    (i) => _buildOpt(i, q, accentColor),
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
          color: sel ? accent.withValues(alpha: 0.5) : Colors.white.withValues(alpha: 0.03),
        ),
      ),
      child: Row(
        children: [
          Radio<int>(
            value: i,
            activeColor: accent,
            groupValue: q.correctOptionIndex,
            onChanged: (v) => setState(() => q.correctOptionIndex = v!),
          ),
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

class QuizLeaderboardScreen extends StatefulWidget {
  const QuizLeaderboardScreen({super.key});
  @override
  State<QuizLeaderboardScreen> createState() => _QuizLeaderboardScreenState();
}

class _QuizLeaderboardScreenState extends State<QuizLeaderboardScreen> {
  bool _isLoading = false;

  Future<void> _resetLeaderboard() async {
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text(
          'بدء موسم جديد',
          style: TextStyle(
            color: Colors.redAccent,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: const Text(
          'هل أنت متأكد من تصفير نقاط جميع المتدربين في قائمة النخبة؟\nملاحظة: هذا الإجراء لن يحذف تقارير أو إجابات اختباراتهم السابقة.',
          style: TextStyle(color: Colors.white, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'تأكيد التصفير',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() => _isLoading = true);
      bool success = await ApiService().resetLeaderboard();
      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تم تصفير لوحة الصدارة بنجاح، يمكنك بدء المنافسة من جديد!',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('قائمة النخبة'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.redAccent),
            tooltip: 'تصفير النقاط',
            onPressed: _resetLeaderboard,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF38BDF8)),
            )
          : FutureBuilder<List<dynamic>>(
              future: ApiService().fetchQuizLeaderboard(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: Color(0xFF38BDF8)),
                  );
                }
                // 🟢 إضافة التقاط الأخطاء لعرضها إن حدثت
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'حدث خطأ في الاتصال: ${snapshot.error}',
                      style: const TextStyle(color: Colors.redAccent),
                      textAlign: TextAlign.center,
                    ),
                  );
                }

                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return const Center(
                    child: Text(
                      'لا توجد نقاط مسجلة حالياً',
                      style: TextStyle(color: Colors.white54),
                    ),
                  );
                }
                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return const Center(
                    child: Text(
                      'لا توجد نقاط مسجلة حالياً',
                      style: TextStyle(color: Colors.white54),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(20),
                  itemCount: snapshot.data!.length,
                  itemBuilder: (context, i) => Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                    ),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: const Color(
                          0xFF38BDF8,
                        ).withValues(alpha: 0.1),
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(
                            color: Color(0xFF38BDF8),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      title: Text(
                        snapshot.data![i]['displayName'] ?? 'مجهول',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      trailing: Text(
                        '${snapshot.data![i]['totalPoints']} XP',
                        style: const TextStyle(
                          color: Colors.amber,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
