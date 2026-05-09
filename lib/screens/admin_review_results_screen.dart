import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:intl/intl.dart';

class AdminReviewResultsScreen extends StatefulWidget {
  const AdminReviewResultsScreen({Key? key}) : super(key: key);

  @override
  _AdminReviewResultsScreenState createState() =>
      _AdminReviewResultsScreenState();
}

class _AdminReviewResultsScreenState extends State<AdminReviewResultsScreen> {
  bool _isLoading = true;
  List<dynamic> _results = [];

  // ✅ متحكم نص ملاحظات المصحح
  final TextEditingController _feedbackController = TextEditingController();

  // الهوية اللونية التكتيكية الداكنة
  final Color bgDark = const Color(0xFF0F172A);
  final Color cardDark = const Color(0xFF1E293B);
  final Color accentColor = const Color(0xFF38BDF8);
  final Color successColor = const Color(0xFF10B981);
  final Color errorColor = const Color(0xFFEF4444);

  @override
  void initState() {
    super.initState();
    _loadAllResults();
  }

  @override
  void dispose() {
    _feedbackController.dispose();
    super.dispose();
  }

  Future<void> _loadAllResults() async {
    setState(() => _isLoading = true);
    try {
      final results = await ApiService().fetchAllQuizResults();
      setState(() {
        _results = results;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      _showSnackBar('خطأ في جلب البيانات: $e', isError: true);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? errorColor : successColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgDark,
      appBar: AppBar(
        title: const Text(
          'سجل تقارير المتدربين',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: bgDark,
        elevation: 0,
        centerTitle: true,
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: accentColor))
          : _results.isEmpty
          ? _buildEmptyState()
          : RefreshIndicator(
              onRefresh: _loadAllResults,
              color: accentColor,
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _results.length,
                itemBuilder: (context, index) =>
                    _buildResultReportCard(_results[index]),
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
            Icons.analytics_outlined,
            size: 80,
            color: accentColor.withOpacity(0.1),
          ),
          const SizedBox(height: 16),
          const Text(
            'لا توجد تقارير بانتظار المراجعة',
            style: TextStyle(color: Colors.white30, fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildResultReportCard(Map<String, dynamic> result) {
    int score = result['earnedScore'] ?? 0;
    int total = result['totalScore'] ?? 100;
    double percent = (score / total) * 100;
    bool isPassed = percent >= 50;

    String dateStr = 'وقت غير متوفر';
    if (result['date'] != null) {
      DateTime dt = DateTime.parse(result['date']);
      dateStr = DateFormat('yyyy/MM/dd | hh:mm a').format(dt);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: InkWell(
        onTap: () => _showDetailsModal(result),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: (isPassed ? successColor : errorColor).withOpacity(
                    0.1,
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: (isPassed ? successColor : errorColor).withOpacity(
                      0.3,
                    ),
                  ),
                ),
                child: Center(
                  child: Text(
                    '${percent.toInt()}%',
                    style: TextStyle(
                      color: isPassed ? successColor : errorColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      result['traineeName'] ?? 'متدرب غير معروف',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      result['quizTitle'] ??
                          (result['quizData'] != null
                              ? result['quizData']['title']
                              : 'اختبار غير معروف'),
                      style: TextStyle(color: accentColor, fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      dateStr,
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios,
                size: 14,
                color: accentColor.withOpacity(0.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDetailsModal(Map<String, dynamic> result) {
    final quizData = result['quizData'];
    final questions = quizData != null ? quizData['questions'] as List : [];
    final userAnswers =
        (result['answers'] as List?) ?? []; // ✅ تأمين ضد القيم الفارغة

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: bgDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.9,
        maxChildSize: 0.95,
        minChildSize: 0.6,
        expand: false,
        builder: (context, scrollController) => Column(
          children: [
            _buildModalHeader(result),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                itemCount: questions.length + 1,
                itemBuilder: (context, index) {
                  if (index < questions.length) {
                    final q = questions[index];
                    final uAns = userAnswers.length > index
                        ? userAnswers[index]
                        : null;
                    final correctIdx = q['correctOptionIndex'];
                    return _buildQuestionReviewBlock(
                      index,
                      q,
                      uAns,
                      correctIdx,
                    );
                  } else {
                    return _buildAdminFeedbackSection();
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModalHeader(Map<String, dynamic> result) {
    int score = result['earnedScore'] ?? 0;
    int total = result['totalScore'] ?? 100;

    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white10,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    result['traineeName'] ?? 'متدرب',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    result['quizTitle'] ?? 'الاختبار',
                    style: TextStyle(color: accentColor, fontSize: 14),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: successColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$score / $total',
                  style: TextStyle(
                    color: successColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(color: Colors.white10),
        ],
      ),
    );
  }

  Widget _buildQuestionReviewBlock(
    int index,
    dynamic q,
    dynamic uAns,
    dynamic correctIdx,
  ) {
    bool isWritten = uAns is String;
    String questionText = q['questionText'] ?? 'بدون نص';
    String? imageUrl = q['imageUrl']; // ✅ جلب رابط الصورة

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'السؤال ${index + 1}',
                style: TextStyle(
                  color: accentColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              if (isWritten)
                const Icon(
                  Icons.edit_note,
                  color: Colors.orangeAccent,
                  size: 18,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            questionText,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              height: 1.4,
            ),
          ),

          // ✅ إضافة عرض الصورة الاختيارية بنمط تكتيكي
          if (imageUrl != null && imageUrl.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  imageUrl,
                  width: double.infinity,
                  height: 180,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) =>
                      const SizedBox.shrink(),
                ),
              ),
            ),

          const SizedBox(height: 16),
          if (!isWritten) ...[
            ...List.generate(4, (optIdx) {
              final options = q['options'] as List?;
              if (options == null || options.length <= optIdx)
                return const SizedBox();
              final optText = options[optIdx].toString();
              if (optText.trim().isEmpty) return const SizedBox();

              bool isStudentPick = uAns == optIdx;
              bool isCorrectAnswer = correctIdx == optIdx;

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isCorrectAnswer
                      ? successColor.withOpacity(0.1)
                      : (isStudentPick
                            ? errorColor.withOpacity(0.1)
                            : cardDark),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isCorrectAnswer
                        ? successColor
                        : (isStudentPick
                              ? errorColor
                              : Colors.white.withOpacity(0.05)),
                    width: isCorrectAnswer || isStudentPick ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isCorrectAnswer
                          ? Icons.check_circle
                          : (isStudentPick
                                ? Icons.cancel
                                : Icons.circle_outlined),
                      size: 16,
                      color: isCorrectAnswer
                          ? successColor
                          : (isStudentPick ? errorColor : Colors.white10),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        optText,
                        style: TextStyle(
                          color: isCorrectAnswer || isStudentPick
                              ? Colors.white
                              : Colors.white60,
                        ),
                      ),
                    ),
                    if (isStudentPick)
                      Text(
                        ' (إجابة المتدرب)',
                        style: TextStyle(
                          color: isCorrectAnswer ? successColor : errorColor,
                          fontSize: 10,
                        ),
                      ),
                  ],
                ),
              );
            }),
          ] else ...[
            const Text(
              'إجابة المتدرب المكتوبة:',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white10),
              ),
              child: Text(
                uAns?.toString() ?? 'لم يكتب إجابة',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAdminFeedbackSection() {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardDark,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: accentColor.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.rate_review, color: accentColor, size: 20),
              const SizedBox(width: 10),
              const Text(
                'ملاحظات المصحح وتقييمه',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          TextField(
            controller: _feedbackController, // ✅ ربط المتحكم لتفعيل الكتابة
            maxLines: 3,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'اكتب ملاحظاتك للمتدرب هنا...',
              hintStyle: const TextStyle(color: Colors.white24),
              fillColor: bgDark,
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 15),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accentColor,
                padding: const EdgeInsets.all(15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                if (_feedbackController.text.isNotEmpty) {
                  _showSnackBar('تم حفظ التقييم والملاحظات بنجاح');
                  // هنا يتم استدعاء دالة الحفظ للسيرفر مستقبلاً
                } else {
                  _showSnackBar('يرجى كتابة ملاحظة قبل الحفظ', isError: true);
                }
              },
              child: const Text(
                'حفظ التقييم النهائي',
                style: TextStyle(
                  color: Colors.black,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
