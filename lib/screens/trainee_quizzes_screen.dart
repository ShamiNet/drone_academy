import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'dart:async'; // 🟢 تمت الإضافة للتعامل مع المؤقت الزمني
import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_permissions.dart';

class TraineeQuizzesScreen extends StatefulWidget {
  final String traineeUid;
  final int currentLevel;

  const TraineeQuizzesScreen({
    super.key,
    required this.traineeUid,
    required this.currentLevel,
  });

  @override
  State<TraineeQuizzesScreen> createState() => _TraineeQuizzesScreenState();
}

class _TraineeQuizzesScreenState extends State<TraineeQuizzesScreen> {
  bool _isLoading = true;
  List<dynamic> _quizzes = [];

  // ألوان الهوية التكتيكية
  final Color bgDark = const Color(0xFF0F172A);
  final Color cardDark = const Color(0xFF1E293B);
  final Color accentColor = const Color(0xFF38BDF8);

  @override
  void initState() {
    super.initState();
    _loadQuizzes();
  }

  Future<void> _loadQuizzes() async {
    try {
      // ✅ 1. التحقق من رتبة المستخدم الحالي
      final user = ApiService.currentUser;
      final role = user?['role']?.toString().toLowerCase() ?? 'trainee';
      final isManager = role == 'owner' || role == 'admin' || role == 'trainer';

      // ✅ 2. إذا كان مديراً نمرر (null) لجلب كل الاختبارات، وإذا كان متدرباً نمرر مستواه الفعلي
      final quizzes = await ApiService().fetchQuizzes(
        level: isManager ? null : widget.currentLevel,
      );

      if (!mounted) return;
      setState(() {
        _quizzes = quizzes;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showErrorSnackBar(e.toString());
    }
  }

  void _showErrorSnackBar(String error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('خطأ: $error'), backgroundColor: Colors.redAccent),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ApiService.currentUser ?? {};
    final String role = (user['role'] ?? 'trainee').toString().toLowerCase();
    final bool isStaff =
        role == 'owner' || role == 'admin' || role == 'trainer';

    final bool canViewQuizzes =
        isStaff || AppPermissions.has(AppPermissions.viewQuizzes);

    if (!canViewQuizzes) {
      return ScrollAwareScaffold(
        child: Scaffold(
          backgroundColor: const Color(0xFF0F172A),
          appBar: AppBar(
            backgroundColor: const Color(0xFF0F172A),
            elevation: 0,
          ),
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.shield_outlined,
                  size: 100,
                  color: Colors.redAccent.withValues(alpha: 0.6),
                ),
                const SizedBox(height: 20),
                const Text(
                  'السجل السري',
                  style: TextStyle(
                    color: Colors.redAccent,
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 12),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 40),
                  child: Text(
                    'نتائج وتقييمات مهامك محجوبة حالياً. يتطلب الوصول لهذا القسم تصريحاً مباشراً من القيادة (Owner).',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white60,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: bgDark,
        appBar: AppBar(
          title: const Text(
            'الاختبارات النظرية',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
          ),
          centerTitle: true,
          elevation: 0,
          backgroundColor: bgDark,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFF38BDF8)),
              )
            : _quizzes.isEmpty
            ? _buildEmptyState()
            : ListView.builder(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                itemCount: _quizzes.length,
                itemBuilder: (context, index) =>
                    _buildQuizCard(_quizzes[index]),
              ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.radar,
            size: 80,
            color: accentColor.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 16),
          const Text(
            'لا توجد اختبارات متاحة حالياً',
            style: TextStyle(color: Colors.white70, fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildQuizCard(Map<String, dynamic> quiz) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(20),
        title: Text(
          quiz['title'] ?? 'اختبار',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        subtitle: Text(
          quiz['description'] ?? 'اختبار تقييمي',
          style: const TextStyle(color: Colors.white60),
        ),
        trailing: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.keyboard_arrow_left_rounded, color: accentColor),
        ),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                TakeQuizScreen(quiz: quiz, traineeUid: widget.traineeUid),
          ),
        ),
      ),
    );
  }
}

class TakeQuizScreen extends StatefulWidget {
  final Map<String, dynamic> quiz;
  final String traineeUid;
  const TakeQuizScreen({
    super.key,
    required this.quiz,
    required this.traineeUid,
  });

  @override
  State<TakeQuizScreen> createState() => _TakeQuizScreenState();
}

class _TakeQuizScreenState extends State<TakeQuizScreen> {
  // 🟢 أضف هذا المتحكم الجديد هنا
  final TextEditingController _textController = TextEditingController();
  late List<dynamic> _questions;
  int _currentIndex = 0;
  final Map<int, dynamic> _answers = {};
  bool _isSubmitting = false;

  // ⏱️ 🟢 متغيرات المؤقت الزمني الجديدة
  Timer? _timer;
  int _remainingSeconds = 0;

  final Color bgDark = const Color(0xFF0F172A);
  final Color cardDark = const Color(0xFF1E293B);
  final Color accentColor = const Color(0xFF38BDF8);

  @override
  void initState() {
    super.initState();
    _questions = widget.quiz['questions'] ?? [];
    //  🟢 تحديث المتحكم عند البداية
    _updateTextController();

    // ⏱️ 🟢 إعداد وقت الاختبار (الافتراضي 10 دقائق إذا لم يتم تحديده من الإدارة)
    int durationMinutes = widget.quiz['durationMinutes'] ?? 10;
    _remainingSeconds = durationMinutes * 60;
    _startTimer();
  }

  // ⏱️ 🟢 دالة تشغيل المؤقت
  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_remainingSeconds > 0) {
        setState(() {
          _remainingSeconds--;
        });
      } else {
        _timer?.cancel();
        _showTimeUpDialogAndSubmit(); // الوقت انتهى!
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel(); // ⏱️ 🟢 إيقاف المؤقت عند الخروج من الشاشة
    _textController.dispose(); // 🟢 تنظيف المتحكم من الذاكرة
    super.dispose();
  }

  // ⏱️ 🟢 تنسيق الوقت ليظهر هكذا 09:59
  String get _formattedTime {
    int m = _remainingSeconds ~/ 60;
    int s = _remainingSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  // 🟢 دالة جديدة للتحقق من النص ووضعه في المربع
  void _updateTextController() {
    if (_questions.isNotEmpty && !_isMultipleChoice(_currentIndex)) {
      _textController.text = _answers[_currentIndex] ?? '';
    }
  }

  // ⏱️ 🟢 دالة سحب الورقة إجبارياً
  void _showTimeUpDialogAndSubmit() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: cardDark,
        title: const Text(
          'انتهى الوقت!',
          style: TextStyle(color: Colors.redAccent),
        ),
        content: const Text(
          'تم سحب ورقة الاختبار تلقائياً وسيتم إرسال إجاباتك الحالية للتقييم.',
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _submitQuiz();
            },
            style: ElevatedButton.styleFrom(backgroundColor: accentColor),
            child: const Text('حسناً', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
  }

  void _nextQuestion() {
    if (_currentIndex < _questions.length - 1) {
      setState(() {
        _currentIndex++;
        _updateTextController(); // 🟢 أضف هذا السطر
      });
    } else {
      _showConfirmDialog();
    }
  }

  void _previousQuestion() {
    if (_currentIndex > 0) {
      setState(() {
        _currentIndex--;
        _updateTextController(); // 🟢 أضف هذا السطر
      });
    }
  }

  bool _isMultipleChoice(int index) {
    final options = _questions[index]['options'] as List?;
    return options != null &&
        options.any((o) => o.toString().trim().isNotEmpty);
  }

  @override
  Widget build(BuildContext context) {
    final question = _questions[_currentIndex];
    final progress = (_currentIndex + 1) / _questions.length;
    final user = ApiService.currentUser ?? {};
    final String role = (user['role'] ?? 'trainee').toString().toLowerCase();
    final bool isStaff =
        role == 'owner' || role == 'admin' || role == 'trainer';

    final bool canViewQuizzes =
        isStaff || AppPermissions.has(AppPermissions.viewQuizzes);

    if (!canViewQuizzes) {
      return ScrollAwareScaffold(
        child: Scaffold(
          backgroundColor: const Color(0xFF0F172A),
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.lock_person,
                  size: 100,
                  color: Colors.orangeAccent,
                ),
                const SizedBox(height: 20),
                const Text(
                  'القسم مغلق',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'الوصول للاختبارات النظرية يتطلب تصريحاً خاصاً من الإدارة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white60),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: bgDark,
        appBar: AppBar(
          title: Text(
            widget.quiz['title'] ?? 'اختبار',
            style: const TextStyle(color: Colors.white),
          ),
          elevation: 0,
          backgroundColor: bgDark,
          iconTheme: const IconThemeData(color: Colors.white),
          actions: [
            // ⏱️ 🟢 عرض المؤقت في الشريط العلوي
            Center(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _remainingSeconds < 60
                      ? Colors.red.withValues(alpha: 0.2)
                      : Colors.white10,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _remainingSeconds < 60
                        ? Colors.redAccent
                        : Colors.white24,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.timer,
                      size: 16,
                      color: _remainingSeconds < 60
                          ? Colors.redAccent
                          : Colors.white,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _formattedTime,
                      style: TextStyle(
                        color: _remainingSeconds < 60
                            ? Colors.redAccent
                            : Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        fontFamily: 'Courier', // خط مناسب للأرقام
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: Colors.white10,
              color: accentColor,
            ),
          ),
        ),
        body: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'السؤال ${_currentIndex + 1} من ${_questions.length}',
                    style: TextStyle(
                      color: accentColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (!_isMultipleChoice(_currentIndex))
                    const Chip(
                      label: Text(
                        'سؤال كتابي',
                        style: TextStyle(fontSize: 10, color: Colors.white),
                      ),
                      backgroundColor: Colors.orange,
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                question['questionText'] ?? '',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  height: 1.4,
                ),
              ),

              // ✅ إضافة ميزة عرض الصورة الاختيارية هنا
              if (question['imageUrl'] != null &&
                  question['imageUrl'].toString().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16.0),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      question['imageUrl'],
                      width: double.infinity,
                      height: 200,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) =>
                          const SizedBox.shrink(),
                    ),
                  ),
                ),

              const SizedBox(height: 20),
              Expanded(
                child: _isMultipleChoice(_currentIndex)
                    ? _buildMultipleChoice(question)
                    : _buildWrittenAnswer(),
              ),
              _buildNavigationButtons(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMultipleChoice(Map<String, dynamic> question) {
    final options = question['options'] as List;
    return ListView.builder(
      itemCount: options.length,
      itemBuilder: (context, idx) {
        final optionText = options[idx].toString();
        if (optionText.trim().isEmpty) return const SizedBox();
        bool isSelected = _answers[_currentIndex] == idx;
        return GestureDetector(
          onTap: () => setState(() => _answers[_currentIndex] = idx),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isSelected
                  ? accentColor.withValues(alpha: 0.15)
                  : cardDark,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected
                    ? accentColor
                    : Colors.white.withValues(alpha: 0.1),
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_off,
                  color: isSelected ? accentColor : Colors.white24,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    optionText,
                    style: TextStyle(
                      color: isSelected ? Colors.white : Colors.white70,
                      fontSize: 16,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildWrittenAnswer() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: cardDark,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: TextField(
              controller: _textController, // 🟢 تم ربط المتحكم هنا
              maxLines: 8,
              style: const TextStyle(color: Colors.white, fontSize: 16),
              onChanged: (v) => _answers[_currentIndex] = v,
              decoration: InputDecoration(
                hintText: 'اكتب الإجابة الفنية هنا...',
                hintStyle: TextStyle(
                  color: Colors.white.withValues(alpha: 0.3),
                ),
                border: InputBorder.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavigationButtons() {
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _currentIndex > 0
              ? TextButton.icon(
                  onPressed: _previousQuestion,
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('السابق'),
                  style: TextButton.styleFrom(foregroundColor: Colors.white60),
                )
              : const SizedBox(),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: accentColor,
              foregroundColor: bgDark,
              padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _isSubmitting ? null : _nextQuestion,
            child: Text(
              _currentIndex == _questions.length - 1
                  ? 'إرسال التقييم'
                  : 'السؤال التالي',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showConfirmDialog() {
    showDialog(
      context: context,
      builder: (context) => Theme(
        data: ThemeData.dark(),
        child: AlertDialog(
          backgroundColor: cardDark,
          title: const Text('إنهاء الاختبار'),
          content: const Text('سيتم إرسال إجاباتك للتقييم، هل أنت متأكد؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('مراجعة'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                _submitQuiz();
              },
              child: const Text('إرسال'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitQuiz() async {
    setState(() => _isSubmitting = true);
    _timer
        ?.cancel(); // ⏱️ 🟢 إيقاف المؤقت عند بدء عملية الإرسال لتجنب تشغيله مرتين

    try {
      final List<dynamic> finalAnswers = [];
      for (int i = 0; i < _questions.length; i++) {
        finalAnswers.add(_answers[i] ?? (_isMultipleChoice(i) ? -1 : ""));
      }

      final result = await ApiService().submitQuizResults(
        quizId: widget.quiz['id'],
        traineeUid: widget.traineeUid,
        answers: finalAnswers,
      );

      if (!mounted) return;
      setState(() => _isSubmitting = false);
      _showResultDialog(result['score'], result['total']);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('فشل الإرسال: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  void _showResultDialog(int? score, int? total) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: cardDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.military_tech, color: Colors.amber, size: 80),
            const SizedBox(height: 16),
            const Text(
              'اكتملت المهمة بنجاح',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              score == null || total == null
                  ? 'تم حفظ إجاباتك وبانتظار التصحيح'
                  : 'النتيجة المحققة:',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
            ),
            Text(
              score == null || total == null
                  ? 'قيد المراجعة'
                  : '$score / $total',
              style: const TextStyle(
                color: Colors.greenAccent,
                fontSize: 36,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        actions: [
          Center(
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: accentColor),
              onPressed: () {
                Navigator.pop(context);
                Navigator.pop(context);
              },
              child: const Text(
                'العودة للقائمة الرئيسية',
                style: TextStyle(color: Colors.black),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}
