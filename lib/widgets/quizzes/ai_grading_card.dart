import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';

class AiGradingCard extends StatefulWidget {
  final String questionText;
  final String traineeAnswer;
  final int maxPoints;
  final Function(int score, String feedback) onGradeAccepted;

  const AiGradingCard({
    super.key,
    required this.questionText,
    required this.traineeAnswer,
    required this.maxPoints,
    required this.onGradeAccepted,
  });

  @override
  State<AiGradingCard> createState() => _AiGradingCardState();
}

class _AiGradingCardState extends State<AiGradingCard> {
  bool _isAnalyzing = false;
  int? _suggestedScore;
  String? _aiJustification;

  Future<void> _runAiGrading() async {
    if (widget.traineeAnswer.trim().isEmpty) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text(
            'عذراً ⚠️',
            style: TextStyle(color: Colors.orangeAccent),
          ),
          content: const Text(
            'لا يمكن للذكاء الاصطناعي تقييم سؤال لم يكتب المتدرب إجابة عليه أصلاً!',
            style: TextStyle(color: Colors.white, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'حسناً',
                style: TextStyle(color: Colors.white54),
              ),
            ),
          ],
        ),
      );
      return;
    }

    setState(() => _isAnalyzing = true);
    try {
      final result = await ApiService().getAiGradingForText(
        questionText: widget.questionText,
        traineeAnswer: widget.traineeAnswer,
        maxPoints: widget.maxPoints,
      );

      setState(() {
        _suggestedScore = result['suggestedScore'];
        _aiJustification = result['aiJustification'];
        _isAnalyzing = false;
      });
    } catch (e) {
      setState(() => _isAnalyzing = false);
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text(
            'خطأ في الاتصال 🚨',
            style: TextStyle(color: Colors.redAccent),
          ),
          content: Text(
            e.toString().replaceAll("Exception: ", ""),
            style: const TextStyle(color: Colors.white, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'إغلاق',
                style: TextStyle(color: Colors.white54),
              ),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.purpleAccent.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.psychology_outlined,
                color: Colors.purpleAccent,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                "المصحح التكتيكي الذكي",
                style: TextStyle(
                  color: Colors.purpleAccent.shade100,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const Divider(color: Colors.white10, height: 20),

          if (_suggestedScore == null)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purpleAccent.shade700,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: _isAnalyzing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(
                        Icons.auto_awesome,
                        color: Colors.white,
                        size: 16,
                      ),
                label: Text(
                  _isAnalyzing
                      ? "جاري قراءة وتحليل الإجابة..."
                      : "استشارة المصحح الذكي 🤖",
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
                onPressed: _isAnalyzing ? null : _runAiGrading,
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.purple.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "الدرجة المقترحة: $_suggestedScore / ${widget.maxPoints}",
                        style: const TextStyle(
                          color: Colors.greenAccent,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const Icon(
                        Icons.verified_user_outlined,
                        color: Colors.greenAccent,
                        size: 18,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "تبرير الـ AI: $_aiJustification",
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                      ),
                      child: const Text(
                        "اعتماد هذه الدرجة والتبرير تلقائياً",
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: () => widget.onGradeAccepted(
                        _suggestedScore!,
                        _aiJustification!,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
