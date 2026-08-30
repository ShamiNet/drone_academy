// lib/screens/owner_challenge_reports_screen.dart

import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:intl/intl.dart';

class OwnerChallengeReportsScreen extends StatefulWidget {
  const OwnerChallengeReportsScreen({super.key});

  @override
  State<OwnerChallengeReportsScreen> createState() =>
      _OwnerChallengeReportsScreenState();
}

class _OwnerChallengeReportsScreenState
    extends State<OwnerChallengeReportsScreen> {
  final ApiService _apiService = ApiService();
  List<dynamic> _reports = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  Future<void> _loadReports() async {
    setState(() => _isLoading = true);
    final data = await _apiService.fetchOwnerAllChallenges();
    if (mounted) {
      setState(() {
        _reports = data;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.query_stats, color: Color(0xFFFF9800)),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'سجل تحديات ومصطلحات المتدربين',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF1E293B),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFFFF9800)),
            )
          : _reports.isEmpty
          ? const Center(
              child: Text(
                'لا توجد سجلات بعد',
                style: TextStyle(color: Colors.white54),
              ),
            )
          : RefreshIndicator(
              onRefresh: _loadReports,
              color: const Color(0xFFFF9800),
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: _reports.length,
                itemBuilder: (ctx, i) {
                  final item = _reports[i];
                  final wrongDetails =
                      (item['wrongTermsDetails'] as List<dynamic>?) ?? [];

                  DateTime date = DateTime.now();
                  if (item['timestamp'] != null) {
                    date =
                        DateTime.tryParse(item['timestamp'].toString()) ??
                        DateTime.now();
                  }

                  return Card(
                    color: const Color(0xFF1E2230),
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
                    ),
                    child: ExpansionTile(
                      iconColor: const Color(0xFFFF9800),
                      collapsedIconColor: Colors.white54,
                      leading: CircleAvatar(
                        backgroundColor: const Color(
                          0xFFFF9800,
                        ).withValues(alpha: 0.2),
                        child: const Icon(
                          Icons.person,
                          color: Color(0xFFFF9800),
                        ),
                      ),
                      title: Text(
                        item['traineeName'] ?? 'متدرب',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(
                        'النقاط: ${item['score']} • الدقة: ${item['accuracy']}% • ${DateFormat('yyyy-MM-dd HH:mm').format(date)}',
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'التبعية: ${item['division'] ?? 'عام'}',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                    ),
                                  ),
                                  Text(
                                    'إجمالي الوقت: ${item['totalTimeSeconds']} ثانية',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'متوسط وقت السؤال: ${item['avgTimePerQuestionSeconds']} ثوانٍ',
                                style: const TextStyle(
                                  color: Colors.blueAccent,
                                  fontSize: 12,
                                ),
                              ),
                              const Divider(color: Colors.white12, height: 20),
                              if (wrongDetails.isNotEmpty) ...[
                                const Text(
                                  'المصطلحات الخاطئة في الجولة:',
                                  style: TextStyle(
                                    color: Colors.redAccent,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                ...wrongDetails.map(
                                  (w) => Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text(
                                      '• ${w['english']}: الإجابة الصحيحة (${w['correctArabic']}) - اختار (${w['chosenOption']})',
                                      style: const TextStyle(
                                        color: Colors.white60,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ),
                              ] else
                                const Text(
                                  '🎯 حقق العلامة الكاملة دون أي خطأ!',
                                  style: TextStyle(color: Colors.greenAccent),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
    );
  }
}
