import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/models/daily_schedule_model.dart';
import 'package:drone_academy/models/field_services_model.dart';

class DailyScheduleScreen extends StatefulWidget {
  const DailyScheduleScreen({super.key});

  @override
  State<DailyScheduleScreen> createState() => _DailyScheduleScreenState();
}

class _DailyScheduleScreenState extends State<DailyScheduleScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  DateTime _selectedDate = DateTime.now();

  List<DailyScheduleItem> _scheduleItems = [];
  DutyScheduleDay? _currentDuty;
  GuardScheduleDay? _currentGuard;
  bool _isLoading = true;

  final Color _bgColor = const Color(0xFF0F172A);
  final Color _cardColor = const Color(0xFF1E293B);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData({bool forceRefresh = false}) async {
    setState(() => _isLoading = true);
    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);

    final results = await Future.wait([
      ApiService().fetchDailySchedule(
        date: dateStr,
        forceRefresh: forceRefresh,
      ),
      ApiService().fetchDutiesSchedule(date: dateStr),
      ApiService().fetchGuardsSchedule(date: dateStr),
    ]);

    if (mounted) {
      final rawSchedule = results[0];
      final parsedItems = rawSchedule
          .map((e) => DailyScheduleItem.fromJson(e))
          .toList();
      parsedItems.sort(
        (a, b) => DailyScheduleItem.parseTimeToMinutes(
          a.startTime,
        ).compareTo(DailyScheduleItem.parseTimeToMinutes(b.startTime)),
      );

      final dutyList = results[1] as List<Map<String, dynamic>>;
      final guardList = results[2] as List<Map<String, dynamic>>;

      setState(() {
        _scheduleItems = parsedItems;
        _currentDuty = dutyList.isNotEmpty
            ? DutyScheduleDay.fromJson(dutyList.first)
            : null;
        _currentGuard = guardList.isNotEmpty
            ? GuardScheduleDay.fromJson(guardList.first)
            : null;
        _isLoading = false;
      });
    }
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

  @override
  Widget build(BuildContext context) {
    final user = ApiService.currentUser;
    final String myName = (user?['displayName'] ?? user?['email'] ?? '')
        .toString();

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: _bgColor,
        appBar: AppBar(
          title: const Text(
            "البرنامج الميداني والمهام",
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
          ),
          backgroundColor: const Color(0xFF1E293B),
          elevation: 0,
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.tealAccent),
              onPressed: () => _loadData(forceRefresh: true),
            ),
          ],
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: Colors.tealAccent,
            labelColor: Colors.tealAccent,
            unselectedLabelColor: Colors.white60,
            tabs: const [
              Tab(icon: Icon(Icons.calendar_month), text: "البرنامج اليومي"),
              Tab(icon: Icon(Icons.cleaning_services), text: "جدول الخدمات"),
              Tab(icon: Icon(Icons.shield), text: "نوبات الرباط"),
            ],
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
                        _buildDutiesTab(myName),
                        _buildGuardsTab(myName),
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
              _loadData(forceRefresh: true);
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
                _loadData(forceRefresh: true);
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
              _loadData(forceRefresh: true);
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
              "لا توجد مواعيد مبرمجة لهذا اليوم",
              style: TextStyle(color: Colors.white54),
            ),
          )
        : ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _scheduleItems.length,
            itemBuilder: (context, idx) {
              final item = _scheduleItems[idx];
              final isNow = item.isActiveNow;
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isNow
                      ? Colors.teal.withValues(alpha: 0.15)
                      : _cardColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isNow
                        ? Colors.tealAccent
                        : Colors.teal.withValues(alpha: 0.25),
                    width: isNow ? 1.8 : 1,
                  ),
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
                        if (isNow)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.redAccent,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              "جارٍ الآن",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on,
                          size: 14,
                          color: Colors.tealAccent,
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
                            color: Colors.tealAccent,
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
                    if (item.traineeNotes.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        "📌 ملاحظة: ${item.traineeNotes}",
                        style: const TextStyle(
                          color: Colors.amberAccent,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          );
  }

  Widget _buildDutiesTab(String myName) {
    if (_currentDuty == null) {
      return const Center(
        child: Text(
          "لم يتم نشر جدول خدمات لهذا اليوم",
          style: TextStyle(color: Colors.white54),
        ),
      );
    }

    final duty = _currentDuty!;
    final myDuties = <String>[];
    if (duty.dishwashing.any((n) => n.contains(myName) || myName.contains(n))) {
      myDuties.add("🍽️ قطاع الجلاء");
    }
    if (duty.bathrooms.any((n) => n.contains(myName) || myName.contains(n))) {
      myDuties.add("🚿 قطاع الحمامات");
    }
    if (duty.kitchenFridge.any(
      (n) => n.contains(myName) || myName.contains(n),
    )) {
      myDuties.add("🍳 مطبخ + براد");
    }
    if (duty.hallwayPrayer.any(
      (n) => n.contains(myName) || myName.contains(n),
    )) {
      myDuties.add("🕌 ممر + مصلى");
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (myDuties.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.teal.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.tealAccent),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.assignment_turned_in,
                  color: Colors.tealAccent,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "مهمتك اليوم: ${myDuties.join(' و ')}",
                    style: const TextStyle(
                      color: Colors.tealAccent,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        _buildDutyCard("🍽️ قطاع الجلاء", duty.dishwashing, Colors.cyanAccent),
        const SizedBox(height: 12),
        _buildDutyCard("🚿 قطاع الحمامات", duty.bathrooms, Colors.orangeAccent),
        const SizedBox(height: 12),
        _buildDutyCard(
          "🍳 مطبخ + براد",
          duty.kitchenFridge,
          Colors.greenAccent,
        ),
        const SizedBox(height: 12),
        _buildDutyCard(
          "🕌 ممر + مصلى",
          duty.hallwayPrayer,
          Colors.purpleAccent,
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _cardColor,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const Icon(Icons.info_outline, color: Colors.amberAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "توجيه: ${duty.generalNotes}",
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

  Widget _buildDutyCard(String title, List<String> names, Color color) {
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
              "لا يوجد مكلفين",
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

  Widget _buildGuardsTab(String myName) {
    final shifts = _currentGuard?.shifts ?? [];
    if (shifts.isEmpty) {
      return const Center(
        child: Text(
          "لا توجد نوبات رباط مسجلة لهذا اليوم",
          style: TextStyle(color: Colors.white54),
        ),
      );
    }

    final myShifts = shifts
        .where(
          (s) => s.guards.any((g) => g.contains(myName) || myName.contains(g)),
        )
        .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (myShifts.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.redAccent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.redAccent),
            ),
            child: Row(
              children: [
                const Icon(Icons.shield, color: Colors.redAccent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "أنت مكلّف بالرباط في الوردية: ${myShifts.map((s) => '(${s.startTime} 🠄 ${s.endTime})').join(' و ')}",
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ...shifts.map(
          (s) => Container(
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
                    "لا يوجد مرابطين",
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
          ),
        ),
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
