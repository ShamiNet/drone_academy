import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:flutter/material.dart';
import '../services/api_service.dart';

class OwnerControlCenterScreen extends StatefulWidget {
  const OwnerControlCenterScreen({super.key});
  @override
  State<OwnerControlCenterScreen> createState() =>
      _OwnerControlCenterScreenState();
}

class _OwnerControlCenterScreenState extends State<OwnerControlCenterScreen> {
  late Future<Map<String, dynamic>> _stats;
  bool _clearing = false;
  @override
  void initState() {
    super.initState();
    _stats = ApiService().fetchOwnerControlSummary();
  }

  Future<void> _refresh() async {
    final future = ApiService().fetchOwnerControlSummary();
    setState(() => _stats = future);
    try {
      await future;
    } catch (_) {
      /* FutureBuilder displays the failure. */
    }
  }

  Future<void> _clearCache() async {
    setState(() => _clearing = true);
    try {
      await ApiService().clearAllCache();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم تنظيف الذاكرة المحلية لهذا الجهاز.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('تعذر تنظيف الذاكرة: $error')));
      }
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) => ScrollAwareScaffold(
    child: Scaffold(
      appBar: AppBar(
        title: const Text('نظرة عامة على النظام'),
        actions: [
          IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث الإحصاءات',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'مؤشرات النظام',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'أرقام من الخادم. تُعرض مشكلة الاتصال بوضوح بدل تحويلها إلى أصفار.',
            ),
            const SizedBox(height: 16),
            FutureBuilder<Map<String, dynamic>>(
              future: _stats,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Text('تعذر تحميل الإحصاءات: ${snapshot.error}'),
                          TextButton(
                            onPressed: _refresh,
                            child: const Text('إعادة المحاولة'),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                final stats = snapshot.data ?? {};
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth >= 500
                        ? (constraints.maxWidth - 24) / 3
                        : constraints.maxWidth;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final item in [
                          ('usersCount', 'المستخدمون', Icons.people_outline),
                          ('quizzesCount', 'الاختبارات', Icons.quiz_outlined),
                          (
                            'errorsCount',
                            'سجلات الأخطاء',
                            Icons.bug_report_outlined,
                          ),
                        ])
                          SizedBox(
                            width: width,
                            child: Card(
                              margin: EdgeInsets.zero,
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Row(
                                  children: [
                                    Icon(item.$3),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${stats[item.$1] ?? '—'}',
                                            style: const TextStyle(
                                              fontSize: 28,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          Text(item.$2),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 24),
            Card(
              child: ListTile(
                leading: const Icon(Icons.security_outlined),
                title: const Text('الأمان وإعدادات المالك'),
                subtitle: const Text(
                  'الأدوار والصلاحيات والنظام والبث والهيكل التنظيمي',
                ),
                onTap: () => Navigator.pushNamed(context, '/owner_hub'),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.dashboard_outlined),
                title: const Text('الإدارة التشغيلية'),
                subtitle: const Text(
                  'التدريب والتكليفات والموارد وحسابات التدريب',
                ),
                onTap: () => Navigator.pushNamed(context, '/admin_hub'),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.storage_outlined),
                title: const Text('غرفة عمليات البيانات'),
                subtitle: const Text('تصدير الأقسام أو معاينة ملف للاستعادة'),
                onTap: () => Navigator.pushNamed(context, '/data_operations'),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.cleaning_services_outlined),
                title: const Text('تنظيف الذاكرة المحلية'),
                subtitle: const Text('يمسح البيانات المؤقتة لهذا الجهاز فقط'),
                trailing: _clearing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
                onTap: _clearing ? null : _clearCache,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
