import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
// lib/screens/commanders_dashboard_screen.dart

import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/widgets/loading_view.dart';

class CommandersDashboardScreen extends StatefulWidget {
  const CommandersDashboardScreen({super.key});

  @override
  State<CommandersDashboardScreen> createState() =>
      _CommandersDashboardScreenState();
}

class _CommandersDashboardScreenState extends State<CommandersDashboardScreen> {
  final ApiService _apiService = ApiService();

  final Color _bgColor = const Color(0xFF111318);
  final Color _cardColor = const Color(0xFF1E2230);
  final Color _orangeColor = const Color(0xFFFF9800);

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: _bgColor,
        appBar: AppBar(
          backgroundColor: _bgColor,
          elevation: 0,
          title: const Text(
            'غرفة العمليات والإحصائيات الحية',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
          centerTitle: true,
        ),
        body: FutureBuilder<Map<String, dynamic>>(
          future: _apiService
              .fetchOwnerSummary(), // استدعاء مسار الأونر الشامل بالسيرفر[cite: 2]
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const LoadingView(
                message: 'جاري تحليل وقراءة مؤشرات الجاهزية...',
              );
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return const Center(
                child: Text(
                  'فشل تحميل لوحة القيادة الاستراتيجية',
                  style: TextStyle(color: Colors.red),
                ),
              );
            }

            final data = snapshot.data!;
            // استخراج الأرقام التشغيلية من رد السيرفر
            final int totalDrones = data['totalDrones'] ?? 0;
            final int dronesInAir = data['dronesInUse'] ?? 0;
            final int dronesMaintenance = data['dronesInMaintenance'] ?? 0;
            final double taskCompletionRate =
                double.tryParse(
                  data['taskCompletionRate']?.toString() ?? '0.0',
                ) ??
                0.0;
            final List<dynamic> lowStockItems = data['lowStockItems'] ?? [];

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // 1. قسم كروت الحالة السريعة (Quick Stats)
                Row(
                  children: [
                    _buildStatCard(
                      'طائرات بالجو 🛸',
                      '$dronesInAir / $totalDrones',
                      Colors.blueAccent,
                    ),
                    const SizedBox(width: 12),
                    _buildStatCard(
                      'في الصيانة 🛠️',
                      '$dronesMaintenance',
                      Colors.redAccent,
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // 2. كارت نسبة إنجاز المهام اليومية (Linear Gauge Chart)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _cardColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'معدل إتمام المهام اليومية للمجموعات',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${(taskCompletionRate * 100).toInt()}%',
                            style: TextStyle(
                              color: _orangeColor,
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Icon(Icons.analytics, color: Colors.grey),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: taskCompletionRate,
                          minHeight: 8,
                          backgroundColor: Colors.white12,
                          color: _orangeColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 3. لوحة المراقبة الفورية للمخزون الحرج (Low Stock Monitoring)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _cardColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '${lowStockItems.length}',
                              style: const TextStyle(
                                color: Colors.red,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const Text(
                            'مراقبة النقص الحرج في المخزن',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const Divider(color: Colors.white10, height: 20),
                      if (lowStockItems.isEmpty)
                        const Text(
                          'المخزن بحالة مستقرة وآمنة ولا يوجد نقص حالياً ✅',
                          style: TextStyle(color: Colors.green, fontSize: 12),
                        )
                      else
                        Column(
                          children: lowStockItems.map((item) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'متاح: ${item['availableQuantity']} قطة',
                                    style: const TextStyle(
                                      color: Colors.redAccent,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    item['name'] ?? '',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildStatCard(String title, String value, Color accentColor) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _cardColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(color: Colors.white60, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                color: accentColor,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
