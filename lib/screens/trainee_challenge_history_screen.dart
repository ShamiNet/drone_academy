import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:drone_academy/models/trainee_challenge_record.dart';
import 'package:drone_academy/services/api_service.dart';

class TraineeChallengeHistoryScreen extends StatefulWidget {
  final String traineeUid;
  final String traineeName;

  const TraineeChallengeHistoryScreen({
    super.key,
    required this.traineeUid,
    required this.traineeName,
  });

  @override
  State<TraineeChallengeHistoryScreen> createState() =>
      _TraineeChallengeHistoryScreenState();
}

class _TraineeChallengeHistoryScreenState
    extends State<TraineeChallengeHistoryScreen> {
  final ApiService _apiService = ApiService();
  bool _isLoading = true;
  List<TraineeChallengeRecord> _records = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory({bool forceRefresh = false}) async {
    setState(() => _isLoading = true);
    final rawData = await _apiService.getTraineeChallengeHistory(
      traineeUid: widget.traineeUid,
      forceRefresh: forceRefresh,
    );
    if (mounted) {
      setState(() {
        _records = rawData
            .map(
              (item) => TraineeChallengeRecord.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final int totalPoints = _records.fold(0, (acc, curr) => acc + curr.score);
    final double overallAccuracy = _records.isEmpty
        ? 0.0
        : _records.fold(0.0, (acc, curr) => acc + curr.accuracyRate) /
              _records.length;

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        appBar: AppBar(
          backgroundColor: const Color(0xFF1E2230),
          title: Text(
            'سجل التحديات: ${widget.traineeName}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh, color: Color(0xFFFF9800)),
              onPressed: () => _loadHistory(forceRefresh: true),
            ),
          ],
        ),
        body: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFFFF9800)),
              )
            : Column(
                children: [
                  _buildMetricsHeader(totalPoints, overallAccuracy),
                  Expanded(
                    child: _records.isEmpty
                        ? const Center(
                            child: Text(
                              'لا يوجد سجل مشاركات سابقة في التحديات لهذا المتدرب.',
                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: 14,
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            color: const Color(0xFFFF9800),
                            onRefresh: () => _loadHistory(forceRefresh: true),
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: _records.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final record = _records[index];
                                return _buildRecordCard(record);
                              },
                            ),
                          ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildMetricsHeader(int totalPoints, double overallAccuracy) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2230),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildMetricItem(
            label: 'إجمالي الجولات',
            value: '${_records.length}',
            icon: Icons.sports_score,
            color: const Color(0xFF38BDF8),
          ),
          _buildMetricItem(
            label: 'مجموع النقاط',
            value: '$totalPoints',
            icon: Icons.military_tech,
            color: const Color(0xFFFF9800),
          ),
          _buildMetricItem(
            label: 'متوسط الدقة',
            value: '${overallAccuracy.toStringAsFixed(1)}%',
            icon: Icons.check_circle_outline,
            color: Colors.greenAccent,
          ),
        ],
      ),
    );
  }

  Widget _buildMetricItem({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Column(
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: const TextStyle(color: Colors.white54, fontSize: 11),
        ),
      ],
    );
  }

  Widget _buildRecordCard(TraineeChallengeRecord record) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2230),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.black26,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFFF9800), width: 1.5),
            ),
            child: Text(
              '+${record.score}',
              style: const TextStyle(
                color: Color(0xFFFF9800),
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'تصنيف: ${record.category == "all" ? "شامل" : record.category}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      DateFormat('yyyy-MM-dd HH:mm').format(record.createdAt),
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'إجابات صحيحة: ${record.correctAnswers} من ${record.totalQuestions} (${record.accuracyRate.toStringAsFixed(0)}%) | المدة: ${record.timeSpentSeconds} ثانية',
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
