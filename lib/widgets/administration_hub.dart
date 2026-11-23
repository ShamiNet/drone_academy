import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:flutter/material.dart';
import '../utils/administration_catalog.dart';

class AdministrationHub extends StatefulWidget {
  const AdministrationHub({super.key, required this.owner});
  final bool owner;
  @override
  State<AdministrationHub> createState() => _AdministrationHubState();
}

class _AdministrationHubState extends State<AdministrationHub> {
  String _query = '';
  @override
  Widget build(BuildContext context) {
    final accent = widget.owner
        ? const Color(0xFFFFB454)
        : const Color(0xFF67D4FF);
    final groups = widget.owner
        ? AdministrationCatalog.owner
        : AdministrationCatalog.admin;
    final filtered = groups
        .map(
          (group) => AdministrationGroup(
            group.title,
            group.description,
            group.tools
                .where(
                  (tool) => '${group.title} ${tool.title} ${tool.description}'
                      .contains(_query),
                )
                .toList(),
          ),
        )
        .where((group) => group.tools.isNotEmpty)
        .toList();
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        appBar: AppBar(
          title: Text(widget.owner ? 'إدارة المالك' : 'الإدارة التشغيلية'),
          backgroundColor: const Color(0xFF172236),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: const Color(0xFF172236),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      widget.owner
                          ? Icons.verified_user_outlined
                          : Icons.dashboard_outlined,
                      color: accent,
                      size: 36,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.owner
                          ? 'سيطرة كاملة ورقابة مركزية'
                          : 'إدارة العمل اليومي',
                      style: TextStyle(
                        color: accent,
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.owner
                          ? 'الأمان والأدوار والصلاحيات وإعدادات النظام. يحتفظ المالك بالوصول الكامل إلى جميع أدوات التشغيل.'
                          : 'التدريب والتقييم والتكليفات والموارد. إنشاء المدربين والمتدربين متاح؛ منح الإدارة وتعديل الصلاحيات من اختصاص المالك.',
                      style: const TextStyle(
                        color: Colors.white70,
                        height: 1.6,
                      ),
                    ),
                    if (widget.owner) ...[
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: accent,
                          side: BorderSide(
                            color: accent.withValues(alpha: 0.5),
                          ),
                        ),
                        onPressed: () =>
                            Navigator.pushNamed(context, '/admin_hub'),
                        icon: const Icon(Icons.dashboard_outlined),
                        label: const Text('فتح الإدارة التشغيلية'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('administration-search'),
              onChanged: (value) => setState(() => _query = value.trim()),
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'البحث عن أداة أو إعداد',
                hintStyle: const TextStyle(color: Colors.white54),
                prefixIcon: Icon(Icons.search, color: accent),
                filled: true,
                fillColor: const Color(0xFF172236),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'لا توجد أدوات مطابقة للبحث.',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            for (final group in filtered) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 20, 4, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      group.description,
                      style: const TextStyle(
                        color: Colors.white60,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              for (final tool in group.tools)
                Card(
                  key: ValueKey(tool.route),
                  color: const Color(0xFF172236),
                  margin: const EdgeInsets.only(bottom: 10),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    leading: Icon(tool.icon, color: accent),
                    title: Text(
                      tool.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        tool.description,
                        style: const TextStyle(
                          color: Colors.white60,
                          height: 1.5,
                        ),
                      ),
                    ),
                    trailing: Icon(
                      Directionality.of(context) == TextDirection.rtl
                          ? Icons.chevron_left
                          : Icons.chevron_right,
                      color: Colors.white38,
                    ),
                    onTap: () => Navigator.pushNamed(context, tool.route),
                  ),
                ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
