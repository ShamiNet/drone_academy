import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:drone_academy/screens/daily_schedule_form_screen.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/models/daily_schedule_model.dart';
import 'package:drone_academy/models/field_services_model.dart';

class AdminDailyScheduleScreen extends StatefulWidget {
  const AdminDailyScheduleScreen({super.key});

  @override
  State<AdminDailyScheduleScreen> createState() =>
      _AdminDailyScheduleScreenState();
}

class _AdminDailyScheduleScreenState extends State<AdminDailyScheduleScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  DateTime _selectedDate = DateTime.now();

  List<DailyScheduleItem> _scheduleItems = [];
  DutyScheduleDay? _currentDuty;
  GuardScheduleDay? _currentGuard;
  List<Map<String, dynamic>> _allUsers = [];
  bool _isLoading = true;

  final Color _bgColor = const Color(0xFF0F172A);
  final Color _cardColor = const Color(0xFF1E293B);

  final List<Map<String, String>> _affiliations = [
    {"key": "all", "label": "🌐 جميع التشكيلات"},
    {"key": "first", "label": "اللواء الأول"},
    {"key": "second", "label": "اللواء الثاني"},
    {"key": "third", "label": "اللواء الثالث"},
    {"key": "fourth", "label": "اللواء الرابع"},
    {"key": "artillery", "label": "سلاح المدفعية"},
    {"key": "central", "label": "المركزية"},
    {"key": "brigades", "label": "ألوية"},
  ];

  final List<Map<String, String>> _levels = [
    {"val": "1", "label": "المستوى الأول (1)"},
    {"val": "2", "label": "المستوى الثاني (2)"},
    {"val": "3", "label": "المستوى الثالث (3)"},
    {"val": "4", "label": "المستوى الرابع (4)"},
    {"val": "5", "label": "المستوى الخامس (5)"},
  ];

  final List<Map<String, String>> _roles = [
    {"val": "trainee", "label": "متدرب"},
    {"val": "trainer", "label": "مدرب"},
    {"val": "brigade_admin", "label": "مسؤول لواء"},
    {"val": "admin", "label": "مدير / مشرف عام"},
    {"val": "owner", "label": "مالك النظام"},
  ];

  final List<Map<String, dynamic>> _reminderOptions = [
    {"val": 0, "label": "عند الموعد تماماً"},
    {"val": 5, "label": "قبل 5 دقائق"},
    {"val": 10, "label": "قبل 10 دقائق (موصى به)"},
    {"val": 15, "label": "قبل 15 دقيقة"},
    {"val": 30, "label": "قبل 30 دقيقة"},
    {"val": 60, "label": "قبل ساعة"},
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadAllData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAllData({bool forceRefresh = false}) async {
    setState(() => _isLoading = true);
    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);

    await Future.wait([
      _fetchSchedule(dateStr, forceRefresh),
      _fetchDuty(dateStr),
      _fetchGuard(dateStr),
      _fetchUsersList(),
    ]);

    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _fetchSchedule(String dateStr, bool forceRefresh) async {
    final raw = await ApiService().fetchDailySchedule(
      date: dateStr,
      forceRefresh: forceRefresh,
    );
    _scheduleItems = raw.map((e) => DailyScheduleItem.fromJson(e)).toList();
    _scheduleItems.sort(
      (a, b) => DailyScheduleItem.parseTimeToMinutes(
        a.startTime,
      ).compareTo(DailyScheduleItem.parseTimeToMinutes(b.startTime)),
    );
  }

  Future<void> _fetchDuty(String dateStr) async {
    final raw = await ApiService().fetchDutiesSchedule(date: dateStr);
    _currentDuty = raw.isNotEmpty ? DutyScheduleDay.fromJson(raw.first) : null;
  }

  Future<void> _fetchGuard(String dateStr) async {
    final raw = await ApiService().fetchGuardsSchedule(date: dateStr);
    _currentGuard = raw.isNotEmpty
        ? GuardScheduleDay.fromJson(raw.first)
        : null;
  }

  Future<void> _fetchUsersList() async {
    try {
      final raw = await ApiService().fetchUsers();
      _allUsers = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {}
  }

  String _getDayNameArabic(DateTime d) {
    switch (d.weekday) {
      case DateTime.saturday:
        return "السبت";
      case DateTime.sunday:
        return "الأحد";
      case DateTime.monday:
        return "الاثنين";
      case DateTime.tuesday:
        return "الثلاثاء";
      case DateTime.wednesday:
        return "الأربعاء";
      case DateTime.thursday:
        return "الخميس";
      case DateTime.friday:
        return "الجمعة";
      default:
        return "";
    }
  }

  void _openFullFormScreen([DailyScheduleItem? existingItem]) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => DailyScheduleFormScreen(
          date: _selectedDate,
          existingItem: existingItem,
          affiliations: _affiliations,
          levels: _levels,
          roles: _roles,
          reminderOptions: _reminderOptions,
          allUsers: _allUsers,
          currentDuty: _currentDuty,
          currentGuard: _currentGuard,
        ),
      ),
    ).then((saved) {
      if (saved == true) {
        _loadAllData(forceRefresh: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: _bgColor,
        appBar: AppBar(
          title: const Text(
            "البرنامج الميداني الشامل",
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
          ),
          backgroundColor: const Color(0xFF1E293B),
          elevation: 0,
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.tealAccent),
              onPressed: () => _loadAllData(forceRefresh: true),
            ),
          ],
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: Colors.tealAccent,
            labelColor: Colors.tealAccent,
            unselectedLabelColor: Colors.white60,
            tabs: const [
              Tab(icon: Icon(Icons.calendar_month), text: "البرنامج اليومي"),
              Tab(
                icon: Icon(Icons.cleaning_services),
                text: "الخدمات والنظافة",
              ),
              Tab(icon: Icon(Icons.shield), text: "نوبات الرباط"),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: Colors.teal,
          foregroundColor: Colors.white,
          onPressed: () => _openFullFormScreen(),
          icon: const Icon(Icons.add_task),
          label: const Text(
            "إضافة موعد / خدمة",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        body: Column(
          children: [
            _buildDateSelector(),
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Colors.tealAccent,
                      ),
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildScheduleTab(),
                        _buildDutiesTab(),
                        _buildGuardsTab(),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateSelector() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: const Color(0xFF1E293B),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_right, color: Colors.white),
            onPressed: () {
              setState(
                () => _selectedDate = _selectedDate.subtract(
                  const Duration(days: 1),
                ),
              );
              _loadAllData(forceRefresh: true);
            },
          ),
          InkWell(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _selectedDate,
                firstDate: DateTime.now().subtract(const Duration(days: 60)),
                lastDate: DateTime.now().add(const Duration(days: 90)),
              );
              if (picked != null) {
                setState(() => _selectedDate = picked);
                _loadAllData(forceRefresh: true);
              }
            },
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_month,
                  color: Colors.tealAccent,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  "${_getDayNameArabic(_selectedDate)} | ${DateFormat('yyyy/MM/dd').format(_selectedDate)}",
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_left, color: Colors.white),
            onPressed: () {
              setState(
                () =>
                    _selectedDate = _selectedDate.add(const Duration(days: 1)),
              );
              _loadAllData(forceRefresh: true);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildScheduleTab() {
    return _scheduleItems.isEmpty
        ? const Center(
            child: Text(
              "لا توجد مواعيد تدريبية لهذا اليوم",
              style: TextStyle(color: Colors.white54),
            ),
          )
        : ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _scheduleItems.length,
            itemBuilder: (context, idx) {
              final item = _scheduleItems[idx];
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _cardColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.teal.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.teal,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            "${item.startTime} - ${item.endTime}",
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.edit,
                            color: Colors.tealAccent,
                            size: 18,
                          ),
                          onPressed: () => _openFullFormScreen(item),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.redAccent,
                            size: 18,
                          ),
                          onPressed: () async {
                            await ApiService().deleteDailyScheduleItem(
                              item.id,
                              item.date,
                            );
                            _loadAllData(forceRefresh: true);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on,
                          size: 14,
                          color: Colors.white54,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          item.location,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                        if (item.instructorName.isNotEmpty) ...[
                          const SizedBox(width: 16),
                          const Icon(
                            Icons.people,
                            size: 14,
                            color: Colors.white54,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              item.instructorName,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              );
            },
          );
  }

  Widget _buildDutiesTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildSectorCard(
          "🍽️ قطاع الجلاء",
          _currentDuty?.dishwashing ?? [],
          Colors.cyanAccent,
        ),
        const SizedBox(height: 12),
        _buildSectorCard(
          "🚿 قطاع الحمامات",
          _currentDuty?.bathrooms ?? [],
          Colors.orangeAccent,
        ),
        const SizedBox(height: 12),
        _buildSectorCard(
          "🍳 مطبخ + براد",
          _currentDuty?.kitchenFridge ?? [],
          Colors.greenAccent,
        ),
        const SizedBox(height: 12),
        _buildSectorCard(
          "🕌 ممر + مصلى",
          _currentDuty?.hallwayPrayer ?? [],
          Colors.purpleAccent,
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const Icon(Icons.info_outline, color: Colors.amberAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "ملاحظة: ${_currentDuty?.generalNotes ?? 'المحافظة على نظافة المكان بشكل عام.'}",
                  style: const TextStyle(
                    color: Colors.amberAccent,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSectorCard(String title, List<String> names, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          if (names.isEmpty)
            const Text(
              "لم يتم تعيين مكلفين بعد",
              style: TextStyle(color: Colors.white38, fontSize: 12),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: names
                  .map(
                    (n) => Chip(
                      backgroundColor: color.withValues(alpha: 0.15),
                      side: BorderSide(color: color),
                      label: Text(
                        n,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildGuardsTab() {
    final shifts = _currentGuard?.shifts ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (shifts.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                "لم يتم توزيع نوبات رباط لهذا اليوم",
                style: TextStyle(color: Colors.white54),
              ),
            ),
          )
        else
          ...shifts.map((s) {
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _cardColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.redAccent.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      "الوردية ${s.shiftIndex} (${s.startTime} 🠄 ${s.endTime})",
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (s.guards.isEmpty)
                    const Text(
                      "لا يوجد مرابطين مسجلين",
                      style: TextStyle(color: Colors.white38, fontSize: 12),
                    )
                  else
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: s.guards
                          .map(
                            (g) => Chip(
                              backgroundColor: Colors.redAccent.withValues(
                                alpha: 0.2,
                              ),
                              side: const BorderSide(color: Colors.redAccent),
                              label: Text(
                                g,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                ],
              ),
            );
          }),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.redAccent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              const Icon(Icons.warning_amber, color: Colors.redAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "تنبيه: ${_currentGuard?.generalNotes ?? 'الرباط بالسلاح الكامل، وعدم الجلوس أثناء الرباط.'}",
                  style: const TextStyle(
                    color: Colors.redAccent,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
