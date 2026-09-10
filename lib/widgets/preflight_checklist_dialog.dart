// lib/widgets/preflight_checklist_dialog.dart

import 'package:flutter/material.dart';

class PreflightChecklistDialog extends StatefulWidget {
  final String trainingTitle;
  final VoidCallback onCompleted;

  const PreflightChecklistDialog({
    super.key,
    required this.trainingTitle,
    required this.onCompleted,
  });

  static Future<void> show(
    BuildContext context, {
    required String trainingTitle,
    required VoidCallback onCompleted,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PreflightChecklistDialog(
        trainingTitle: trainingTitle,
        onCompleted: onCompleted,
      ),
    );
  }

  @override
  State<PreflightChecklistDialog> createState() =>
      _PreflightChecklistDialogState();
}

class _PreflightChecklistDialogState extends State<PreflightChecklistDialog> {
  final Map<int, bool> _checkedItems = {
    0: false,
    1: false,
    2: false,
    3: false,
    4: false,
  };

  final List<Map<String, String>> _checklistSteps = const [
    {
      'title': '1. الفحص الفيزيائي (الهيكل والمراوح)',
      'desc':
          'فرد الأذرع بالكامل، فحص الشفرات من الشقوق، ونزع غطاء الكاميرا (الجمبل).',
    },
    {
      'title': '2. فحص الطاقة وإحكام البطارية',
      'desc':
          'شحن 100% للدرون والريموت، وسماع صوت نقرة قفل البطارية في مكانها.',
    },
    {
      'title': '3. فحص التطبيق والشاشة التشغيلية',
      'desc':
          'مراجعة خلو الشاشة من أي تحذير أحمر (أخطاء البوصلة، الـ IMU، أو المعايرة).',
    },
    {
      'title': '4. فحص التموضع والأقمار الصناعية (GPS)',
      'desc':
          'التقاط 10+ أقمار صناعية وتأكيد تحديث نقطة العودة (Home Point Updated).',
    },
    {
      'title': '5. المسح البيئي وتأمين المجال الجوي',
      'desc':
          'التأكد من خلو مسار الصعود من الأسلاك الكهربائية والأشخاص وتقييم الرياح.',
    },
  ];

  bool get _allChecked => _checkedItems.values.every((checked) => checked);

  @override
  Widget build(BuildContext context) {
    final checkedCount = _checkedItems.values.where((c) => c).length;

    return AlertDialog(
      backgroundColor: const Color(0xFF1E2230),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.fact_check_rounded, color: Color(0xFFFF9800)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'قائمة الفحص قبل الطيران',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                '$checkedCount / 5',
                style: const TextStyle(
                  color: Color(0xFFFF9800),
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            widget.trainingTitle,
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
      ),
      content: SizedBox(
        width: MediaQuery.of(context).size.width * 0.9,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(_checklistSteps.length, (index) {
              final step = _checklistSteps[index];
              final isChecked = _checkedItems[index] == true;

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: isChecked
                      ? const Color(0xFF00C853).withValues(alpha: 0.1)
                      : const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isChecked
                        ? const Color(0xFF00C853).withValues(alpha: 0.5)
                        : Colors.white12,
                  ),
                ),
                child: CheckboxListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 2,
                  ),
                  activeColor: const Color(0xFF00C853),
                  checkColor: Colors.black,
                  value: isChecked,
                  title: Text(
                    step['title']!,
                    style: TextStyle(
                      color: isChecked ? Colors.greenAccent : Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    step['desc']!,
                    style: const TextStyle(color: Colors.white60, fontSize: 11),
                  ),
                  onChanged: (val) {
                    setState(() => _checkedItems[index] = val ?? false);
                  },
                ),
              );
            }),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء', style: TextStyle(color: Colors.white54)),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: _allChecked
                ? const Color(0xFFFF9800)
                : Colors.grey.shade800,
            foregroundColor: _allChecked ? Colors.black : Colors.white38,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          icon: const Icon(Icons.flight_takeoff_rounded, size: 18),
          label: const Text(
            'تأكيد الجاهزية والإتمام',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          onPressed: _allChecked
              ? () {
                  Navigator.pop(context);
                  widget.onCompleted();
                }
              : null,
        ),
      ],
    );
  }
}
