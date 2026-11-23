import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import '../widgets/compact_user_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../models/personnel_report_entry.dart';
import '../widgets/context_actions.dart';
import 'personnel_reports_screen.dart';
import '../widgets/block_confirmation_dialog.dart';
import '../utils/admin_access.dart';
// lib/screens/manage_users_screen.dart

import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/screens/add_user_screen.dart';
import 'package:drone_academy/screens/trainee_profile_screen.dart';
import 'package:drone_academy/screens/user_details_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_permissions.dart';
import 'package:drone_academy/utils/organization_mapping.dart';
import 'package:drone_academy/utils/snackbar_helper.dart';
import 'package:drone_academy/widgets/trainee_report_wizard.dart';
import 'package:drone_academy/widgets/user_permissions_manager_dialog.dart';
import 'package:flutter/material.dart';

class ManageUsersScreen extends StatefulWidget {
  const ManageUsersScreen({super.key});

  @override
  State<ManageUsersScreen> createState() => _ManageUsersScreenState();
}

class _ManageUsersScreenState extends State<ManageUsersScreen> {
  final ApiService _apiService = ApiService();

  final Set<String> _blockingUsers = {};
  String _searchQuery = '';
  bool _filtersExpanded = false;
  int get _activeFilters => [
    _searchQuery.isNotEmpty,
    _selectedRoleFilter != 'All',
    _selectedLevelFilter != 0,
    _selectedManagerFilter != 'All',
    _selectedUnitFilter != 'All',
    _selectedAffiliationFilter != 'All' &&
        _selectedAffiliationFilter.isNotEmpty,
    _duplicatesOnly,
  ].where((active) => active).length;
  String _selectedRoleFilter = 'All';
  int _selectedLevelFilter = 0;
  String _selectedManagerFilter = 'All';
  String _selectedUnitFilter = 'All';
  bool _duplicatesOnly = false;
  String _selectedAffiliationFilter = 'All';

  late Future<List<dynamic>> _usersFuture;

  final Color _bgColor = const Color(0xFF111318);
  final Color _cardColor = const Color(0xFF1E2230);
  final Color _orangeColor = const Color(0xFFFF9800);

  @override
  void initState() {
    super.initState();
    _usersFuture = _apiService.getUsers();
    _loadFilterPreference();
  }

  Future<void> _loadFilterPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(
          () => _filtersExpanded =
              prefs.getBool('academy_users_filters_expanded') ?? false,
        );
      }
    } catch (_) {}
  }

  Future<void> _toggleFilters() async {
    setState(() => _filtersExpanded = !_filtersExpanded);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('academy_users_filters_expanded', _filtersExpanded);
    } catch (_) {}
  }

  Widget _compactBadge(String label, Color color, {VoidCallback? onTap}) =>
      Tooltip(
        message: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 180),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                height: 1.15,
              ),
            ),
          ),
        ),
      );

  Future<void> _onRefresh() async {
    setState(() {
      _usersFuture = _apiService.getUsers(forceRefresh: true);
    });
  }

  Color _getUnitColor(String? unitType) {
    if (unitType == 'markazia') return const Color(0xFF9C27B0);
    if (unitType == 'liwa') return const Color(0xFF009688);
    return _cardColor;
  }

  Color _getAffiliationColor(String? affiliation) {
    switch (affiliation) {
      case 'first':
        return const Color(0xFF4CAF50);
      case 'second':
        return const Color(0xFF2196F3);
      case 'third':
        return const Color(0xFFFF9800);
      case 'fourth':
        return const Color(0xFF9C27B0);
      case 'artillery':
        return const Color(0xFFF44336);
      case 'central':
        return const Color(0xFF607D8B);
      case 'administrative':
        return const Color(0xFF795548);
      default:
        return _cardColor;
    }
  }

  String _getAffiliationLabel(String affiliation) {
    switch (affiliation) {
      case 'first':
        return _selectedUnitFilter == 'markazia' ? 'الأولى' : 'الأول';
      case 'second':
        return _selectedUnitFilter == 'markazia' ? 'الثانية' : 'الثاني';
      case 'third':
        return _selectedUnitFilter == 'markazia' ? 'الثالثة' : 'الثالث';
      case 'fourth':
        return _selectedUnitFilter == 'markazia' ? 'الرابعة' : 'الرابع';
      case 'artillery':
        return 'المدفعية';
      case 'central':
        return 'المركزية';
      case 'administrative':
        return 'إداري';
      default:
        return '';
    }
  }

  Color _getRoleColor(String role) {
    switch (role.toLowerCase()) {
      case 'owner':
        return const Color(0xFFFFD700);
      case 'admin':
        return const Color(0xFFFF5252);
      case 'trainer':
        return const Color(0xFF448AFF);
      case 'trainee':
        return const Color(0xFF69F0AE);
      default:
        return Colors.grey;
    }
  }

  String _getRoleLabel(String role, AppLocalizations l10n) {
    switch (role.toLowerCase()) {
      case 'owner':
        return l10n.generalSupervisor;
      case 'admin':
        return l10n.admin;
      case 'trainer':
        return l10n.trainers;
      case 'trainee':
        return l10n.trainees;
      default:
        return role;
    }
  }

  int _getRoleOrder(String role) {
    switch (role.toLowerCase()) {
      case 'owner':
        return 1;
      case 'admin':
        return 2;
      case 'trainer':
        return 3;
      case 'trainee':
        return 4;
      default:
        return 5;
    }
  }

  void _navigateToUserProfile(Map<String, dynamic> user) {
    final role = (user['role'] ?? 'trainee').toString().toLowerCase();
    if (role == 'trainee') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => TraineeProfileScreen(traineeData: user),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => UserDetailsScreen(userData: user),
        ),
      );
    }
  }

  void _navigateToUserProfileInfo(Map<String, dynamic> user) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            UserDetailsScreen(userData: user, forceInfoView: true),
      ),
    );
  }

  void _applyQuickUnitFilter(String unitType) {
    setState(() {
      _selectedUnitFilter = unitType;
      _selectedManagerFilter = 'All';
      if (unitType != 'markazia') {
        _selectedAffiliationFilter = 'All';
      } else if (_selectedAffiliationFilter == 'All') {
        _selectedAffiliationFilter = '';
      }
    });
  }

  void _applyQuickAffiliationFilter(String affiliation, {String? unitType}) {
    setState(() {
      if (unitType != null && unitType.isNotEmpty) {
        _selectedUnitFilter = unitType;
      }
      if (affiliation == 'administrative') {
        _selectedUnitFilter = 'markazia';
      }
      _selectedAffiliationFilter = affiliation;
      _selectedManagerFilter = 'All';
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: _bgColor,
        body: RefreshIndicator(
          onRefresh: _onRefresh,
          child: FutureBuilder<List<dynamic>>(
            future: _usersFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    'خطأ: ${snapshot.error}',
                    style: const TextStyle(color: Colors.white),
                  ),
                );
              }

              final allUsers = snapshot.data ?? [];
              final managers = allUsers.where((u) {
                final r = (u['role'] ?? '').toString().toLowerCase();
                return r == 'owner' || r == 'admin' || r == 'trainer';
              }).toList();

              String nameKey(dynamic user) => (user['displayName'] ?? '')
                  .toString()
                  .trim()
                  .toLowerCase()
                  .replaceAll(RegExp(r'\s+'), ' ');

              final nameCounts = <String, int>{};
              if (_duplicatesOnly) {
                for (final user in allUsers) {
                  final key = nameKey(user);
                  if (key.isEmpty || key == 'no name' || key == 'غير محدد') {
                    continue;
                  }
                  nameCounts.update(
                    key,
                    (count) => count + 1,
                    ifAbsent: () => 1,
                  );
                }
              }
              final levels =
                  allUsers
                      .map(
                        (user) =>
                            PersonnelReportEntry(
                              Map<String, dynamic>.from(user),
                            ).levelNumber ??
                            -1,
                      )
                      .toSet()
                      .toList()
                    ..sort();
              final effectiveLevel = levels.contains(_selectedLevelFilter)
                  ? _selectedLevelFilter
                  : 0;
              final filteredUsers = allUsers.where((user) {
                final name = (user['displayName'] ?? '')
                    .toString()
                    .toLowerCase();
                final email = (user['email'] ?? '').toString().toLowerCase();
                final role = (user['role'] ?? 'trainee')
                    .toString()
                    .toLowerCase();
                final parentId = user['parentId'] ?? '';
                final unitType = (user['unitType'] ?? '')
                    .toString()
                    .trim()
                    .toLowerCase();
                final affiliation = user['affiliation'] ?? '';

                bool matchesSearch =
                    name.contains(_searchQuery.toLowerCase()) ||
                    email.contains(_searchQuery.toLowerCase());
                bool matchesRole =
                    _selectedRoleFilter == 'All' ||
                    role == _selectedRoleFilter.toLowerCase();
                bool matchesManager =
                    _selectedManagerFilter == 'All' ||
                    parentId == _selectedManagerFilter;
                bool matchesUnit =
                    _selectedUnitFilter == 'All' ||
                    (_selectedUnitFilter == 'unspecified'
                        ? unitType != 'liwa' && unitType != 'markazia'
                        : unitType == _selectedUnitFilter);
                bool matchesAffiliation =
                    _selectedAffiliationFilter.isEmpty ||
                    _selectedAffiliationFilter == 'All' ||
                    affiliation == _selectedAffiliationFilter;

                return (!_duplicatesOnly ||
                        (nameCounts[nameKey(user)] ?? 0) > 1) &&
                    matchesSearch &&
                    matchesRole &&
                    (effectiveLevel == 0 ||
                        (PersonnelReportEntry(
                                  Map<String, dynamic>.from(user),
                                ).levelNumber ??
                                -1) ==
                            effectiveLevel) &&
                    matchesManager &&
                    matchesUnit &&
                    matchesAffiliation;
              }).toList();

              filteredUsers.sort((a, b) {
                int orderA = _getRoleOrder(a['role'] ?? '');
                int orderB = _getRoleOrder(b['role'] ?? '');
                return orderA.compareTo(orderB);
              });

              return Column(
                children: [
                  Container(
                    // تقليص البادينغ الكلي لتوفير مساحة عمودية للكيبورد
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12.0,
                      vertical: 8.0,
                    ),
                    color: _bgColor,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (AdminAccess.isAdmin(ApiService.currentUser))
                          Row(
                            children: [
                              if (AdminAccess.isOwner(ApiService.currentUser))
                                Expanded(
                                  child: Tooltip(
                                    message: 'إدارة الصلاحيات حسب الجهات',
                                    child: TextButton.icon(
                                      style: TextButton.styleFrom(
                                        minimumSize: const Size(0, 36),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 4,
                                        ),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      icon: const Icon(
                                        Icons.security_outlined,
                                        size: 16,
                                      ),
                                      label: const Text(
                                        'الصلاحيات الجماعية',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 11),
                                      ),
                                      onPressed: () => Navigator.of(
                                        context,
                                      ).pushNamed('/advanced_permissions'),
                                    ),
                                  ),
                                ),
                              Expanded(
                                child: Tooltip(
                                  message: 'إحصاءات وتقارير المستخدمين',
                                  child: TextButton.icon(
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(0, 36),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 4,
                                      ),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    icon: const Icon(
                                      Icons.bar_chart_rounded,
                                      size: 16,
                                    ),
                                    label: const Text(
                                      'إحصاءات وتقارير',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 11),
                                    ),
                                    onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => PersonnelReportsScreen(
                                          users: allUsers,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'الحسابات المعروضة: ${filteredUsers.length} من ${allUsers.length}',
                                style: const TextStyle(
                                  color: Color(0xFF87E7D2),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: _toggleFilters,
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 34),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              icon: Icon(
                                _filtersExpanded
                                    ? Icons.expand_less
                                    : Icons.search,
                                size: 18,
                              ),
                              label: Text(
                                'البحث والفلاتر${_activeFilters == 0 ? '' : ' ($_activeFilters)'}',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                        if (_filtersExpanded) ...[
                          TextField(
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                            ),
                            decoration: InputDecoration(
                              hintText: l10n.searchTrainee,
                              hintStyle: const TextStyle(
                                color: Colors.grey,
                                fontSize: 13,
                              ),
                              prefixIcon: const Icon(
                                Icons.search,
                                color: Colors.grey,
                                size: 18,
                              ),
                              filled: true,
                              fillColor: _cardColor,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide.none,
                              ),
                              // ضغط حقل الإدخال عمودياً لأقصى حد آمن
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 8.0,
                                horizontal: 10.0,
                              ),
                            ),
                            onChanged: (val) =>
                                setState(() => _searchQuery = val),
                          ),

                          // تقليص الفراغ الفاصل بين حقل البحث والفلاتر
                          const SizedBox(height: 6),

                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.role,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(
                                      height: 2,
                                    ), // تقليص من 4 إلى 2
                                    SizedBox(
                                      width: 110,
                                      height:
                                          36, // قفل الارتفاع عمودياً بشكل تكتيكي مضغوط
                                      child: _buildDropdownFilter<String>(
                                        value: _selectedRoleFilter,
                                        label: l10n.role,
                                        items: [
                                          DropdownMenuItem(
                                            value: 'All',
                                            child: Text(
                                              l10n.all,
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          DropdownMenuItem(
                                            value: 'owner',
                                            child: Text(
                                              l10n.generalSupervisor,
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          DropdownMenuItem(
                                            value: 'admin',
                                            child: Text(
                                              l10n.admin,
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          DropdownMenuItem(
                                            value: 'trainer',
                                            child: Text(
                                              l10n.trainers,
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          DropdownMenuItem(
                                            value: 'trainee',
                                            child: Text(
                                              l10n.trainees,
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ],
                                        onChanged: (val) => setState(
                                          () => _selectedRoleFilter = val!,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 6),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'المستوى',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    SizedBox(
                                      width: 110,
                                      height: 36,
                                      child: _buildDropdownFilter<int>(
                                        value: effectiveLevel,
                                        label: 'المستوى',
                                        items: [
                                          DropdownMenuItem(
                                            value: 0,
                                            child: Text(
                                              l10n.all,
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          for (final level in levels)
                                            DropdownMenuItem(
                                              value: level,
                                              child: Text(
                                                level == -1
                                                    ? 'غير محدد'
                                                    : 'المستوى $level',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ),
                                        ],
                                        onChanged: (level) => setState(
                                          () =>
                                              _selectedLevelFilter = level ?? 0,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 6),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.unitType,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(
                                      height: 2,
                                    ), // تقليص من 4 إلى 2
                                    SizedBox(
                                      width: 115,
                                      height: 36, // قفل الارتفاع عمودياً
                                      child: _buildDropdownFilter<String>(
                                        value: _selectedUnitFilter,
                                        label: l10n.unitType,
                                        items: [
                                          DropdownMenuItem(
                                            value: 'All',
                                            child: Text(
                                              l10n.all,
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          DropdownMenuItem(
                                            value: 'unspecified',
                                            child: Text(
                                              'غير محدد',
                                              style: TextStyle(fontSize: 12),
                                            ),
                                          ),
                                          DropdownMenuItem(
                                            value: 'liwa',
                                            child: Text(
                                              l10n.liwa,
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          DropdownMenuItem(
                                            value: 'markazia',
                                            child: Text(
                                              l10n.markazia,
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ],
                                        onChanged: (val) => setState(() {
                                          _selectedUnitFilter = val!;
                                          _selectedAffiliationFilter =
                                              val == 'markazia' ? '' : 'All';
                                        }),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 6),
                                if (_selectedUnitFilter == 'markazia' ||
                                    _selectedUnitFilter == 'liwa' ||
                                    _selectedUnitFilter == 'All')
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _selectedUnitFilter == 'markazia'
                                            ? "السرية *"
                                            : "التبعية",
                                        style: TextStyle(
                                          color:
                                              _selectedUnitFilter ==
                                                      'markazia' &&
                                                  _selectedAffiliationFilter
                                                      .isEmpty
                                              ? Colors.red
                                              : Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(
                                        height: 2,
                                      ), // تقليص من 4 إلى 2
                                      SizedBox(
                                        width: 110,
                                        height: 36, // قفل الارتفاع عمودياً
                                        child: _buildDropdownFilter<String>(
                                          value: _selectedAffiliationFilter,
                                          label:
                                              _selectedUnitFilter == 'markazia'
                                              ? "السرية"
                                              : "التبعية",
                                          items:
                                              _selectedUnitFilter == 'markazia'
                                              ? const [
                                                  DropdownMenuItem(
                                                    value: '',
                                                    child: Text(
                                                      'اختر السرية',
                                                      style: TextStyle(
                                                        color: Colors.red,
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'first',
                                                    child: Text(
                                                      'الأولى',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'second',
                                                    child: Text(
                                                      'الثانية',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'third',
                                                    child: Text(
                                                      'الثالثة',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'fourth',
                                                    child: Text(
                                                      'الرابعة',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'administrative',
                                                    child: Text(
                                                      'إداري',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                ]
                                              : const [
                                                  DropdownMenuItem(
                                                    value: 'All',
                                                    child: Text(
                                                      'الكل',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'first',
                                                    child: Text(
                                                      'الأول',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'second',
                                                    child: Text(
                                                      'الثاني',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'third',
                                                    child: Text(
                                                      'الثالث',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'fourth',
                                                    child: Text(
                                                      'الرابع',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'artillery',
                                                    child: Text(
                                                      'المدفعية',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'central',
                                                    child: Text(
                                                      'المركزية',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                          onChanged: (val) => setState(
                                            () => _selectedAffiliationFilter =
                                                val!,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                const SizedBox(width: 6),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.filterByManager,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(
                                      height: 2,
                                    ), // تقليص من 4 إلى 2
                                    SizedBox(
                                      width: 130,
                                      height: 36, // قفل الارتفاع عمودياً
                                      child: _buildDropdownFilter<String>(
                                        value: _selectedManagerFilter,
                                        label: l10n.filterByManager,
                                        items: [
                                          DropdownMenuItem(
                                            value: 'All',
                                            child: Text(
                                              l10n.allManagers,
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          ...managers.map(
                                            (m) => DropdownMenuItem(
                                              value: m['id'] ?? m['uid'],
                                              child: Text(
                                                m['displayName'] ?? 'Unknown',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ),
                                        ],
                                        onChanged: (val) => setState(
                                          () => _selectedManagerFilter = val!,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 8),
                                FilterChip(
                                  label: const Text('الأسماء المكررة'),
                                  selected: _duplicatesOnly,
                                  onSelected: (value) =>
                                      setState(() => _duplicatesOnly = value),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Expanded(
                    child: filteredUsers.isEmpty
                        ? Center(
                            child: Text(
                              l10n.noResultsFound,
                              style: const TextStyle(color: Colors.grey),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            itemCount: filteredUsers.length,
                            itemBuilder: (context, index) {
                              final user = filteredUsers[index];
                              final isBlocked = user['isBlocked'] == true;
                              final String role = user['role'] ?? 'trainee';
                              final String photoUrl = user['photoUrl'] ?? '';
                              final Color roleColor = _getRoleColor(role);
                              final String unitType = user['unitType'] ?? '';

                              final Color cardBackground = unitType.isNotEmpty
                                  ? _getUnitColor(
                                      unitType,
                                    ).withValues(alpha: 0.15)
                                  : _cardColor;

                              final Color borderColor = unitType.isNotEmpty
                                  ? _getUnitColor(
                                      unitType,
                                    ).withValues(alpha: 0.5)
                                  : Colors.transparent;

                              return Card(
                                color: cardBackground,
                                margin: const EdgeInsets.only(bottom: 6),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(
                                    color: isBlocked ? Colors.red : borderColor,
                                    width: isBlocked ? 1.5 : 1,
                                  ),
                                ),
                                child: ContextActionRegion(
                                  actions: (() {
                                    final actor = ApiService.currentUser;
                                    final canManage =
                                        AdminAccess.canManageAccount(
                                          actor,
                                          user,
                                        );
                                    final targetIsOwner = AdminAccess.isOwner(
                                      user,
                                    );
                                    final blocked = user['isBlocked'] == true;
                                    return <ContextMenuEntry>[
                                      if (AdminAccess.isOwner(actor))
                                        (
                                          label: 'تغيير كلمة المرور',
                                          icon: Icons.key,
                                          run: () => _changeUserPassword(user),
                                        ),

                                      (
                                        label: 'عرض الملف',
                                        icon: Icons.person_outline,
                                        run: () => _navigateToUserProfile(user),
                                      ),
                                      if (canManage)
                                        (
                                          label: l10n.edit,
                                          icon: Icons.edit_outlined,
                                          run: () => _showEditUserDialog(
                                            user,
                                            allUsers,
                                          ),
                                        ),
                                      if (AdminAccess.isOwner(actor) &&
                                          !targetIsOwner)
                                        (
                                          label: blocked
                                              ? l10n.unblockUser
                                              : l10n.blockUser,
                                          icon: blocked
                                              ? Icons.check_circle_outline
                                              : Icons.block,
                                          run: () => _toggleBlockStatus(
                                            user,
                                            !blocked,
                                          ),
                                        ),
                                      if (canManage && !targetIsOwner)
                                        (
                                          label: l10n.delete,
                                          icon: Icons.delete_outline,
                                          run: () => _showDeleteDialog(
                                            user['id'] ?? user['uid'],
                                            user['displayName'],
                                            l10n,
                                          ),
                                        ),
                                    ];
                                  })(),
                                  child: CompactUserTile(
                                    id: (user['id'] ?? user['uid']).toString(),
                                    name: (user['displayName'] ?? 'No Name')
                                        .toString(),
                                    email: (user['email'] ?? '').toString(),
                                    photoUrl: photoUrl,
                                    roleLabel: _getRoleLabel(role, l10n),
                                    roleColor: roleColor,
                                    isBlocked: isBlocked,
                                    onTap: () => _navigateToUserProfile(user),
                                    onAvatarTap: () =>
                                        _navigateToUserProfileInfo(user),
                                    onLongPress: () => _showUserOptions(
                                      context,
                                      user,
                                      allUsers,
                                    ),
                                    onPermissions:
                                        AdminAccess.isOwner(
                                          ApiService.currentUser,
                                        )
                                        ? () =>
                                              UserPermissionsManagerDialog.show(
                                                context,
                                                user,
                                                onSaved: _onRefresh,
                                              )
                                        : null,
                                    badges: [
                                      if (unitType.isNotEmpty)
                                        _compactBadge(
                                          unitType == 'liwa'
                                              ? l10n.liwa
                                              : l10n.markazia,
                                          _getUnitColor(unitType),
                                          onTap: () =>
                                              _applyQuickUnitFilter(unitType),
                                        ),
                                      if ((user['affiliation'] ?? '')
                                          .toString()
                                          .isNotEmpty)
                                        _compactBadge(
                                          _getAffiliationLabel(
                                            user['affiliation'],
                                          ),
                                          _getAffiliationColor(
                                            user['affiliation'],
                                          ),
                                          onTap: () =>
                                              _applyQuickAffiliationFilter(
                                                user['affiliation'],
                                                unitType: unitType,
                                              ),
                                        ),
                                      if ((user['nickname'] ?? '')
                                          .toString()
                                          .trim()
                                          .isNotEmpty)
                                        _compactBadge(
                                          user['nickname'].toString(),
                                          const Color(0xFF2196F3),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
        floatingActionButton: FloatingActionButton(
          tooltip: 'إضافة حساب إلى الأكاديمية',
          onPressed: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AddUserScreen()),
            );
            if (mounted) await _onRefresh();
          },
          backgroundColor: _orangeColor,
          child: const Icon(Icons.add, color: Colors.black),
        ),
      ),
    );
  }

  void _showUserOptions(
    BuildContext context,
    Map<String, dynamic> user,
    List<dynamic> allUsers,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final bool isBlocked = user['isBlocked'] == true;
    final String role = (user['role'] ?? 'trainee').toString().toLowerCase();

    showModalBottomSheet(
      context: context,
      backgroundColor: _cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                user['displayName'] ?? l10n.users,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Divider(color: Colors.grey),

              if (AdminAccess.isOwner(ApiService.currentUser))
                ListTile(
                  leading: const Icon(Icons.key),
                  title: const Text('تغيير كلمة المرور'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _changeUserPassword(user);
                  },
                ),
              if (role == 'trainee')
                ListTile(
                  leading: const Icon(
                    Icons.picture_as_pdf,
                    color: Colors.redAccent,
                  ),
                  title: const Text(
                    'إصدار تقرير أداء فني (PDF)',
                    style: TextStyle(color: Colors.white),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    TraineeReportWizard.openReportWizard(
                      context: context,
                      traineeUid: (user['id'] ?? user['uid']).toString(),
                      traineeName: (user['displayName'] ?? 'No Name')
                          .toString(),
                    );
                  },
                ),

              if (AdminAccess.canManageAccount(ApiService.currentUser, user))
                ListTile(
                  leading: const Icon(Icons.edit, color: Colors.blue),
                  title: Text(
                    l10n.edit,
                    style: const TextStyle(color: Colors.white),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showEditUserDialog(user, allUsers);
                  },
                ),
              if (AdminAccess.isOwner(ApiService.currentUser) &&
                  !AdminAccess.isOwner(user))
                ListTile(
                  leading: Icon(
                    isBlocked ? Icons.check_circle : Icons.block,
                    color: isBlocked ? Colors.green : Colors.orange,
                  ),
                  title: Text(
                    isBlocked ? l10n.unblockUser : l10n.blockUser,
                    style: const TextStyle(color: Colors.white),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _toggleBlockStatus(user, !isBlocked);
                  },
                ),
              if (AdminAccess.canManageAccount(ApiService.currentUser, user) &&
                  !AdminAccess.isOwner(user))
                ListTile(
                  leading: const Icon(Icons.delete, color: Colors.red),
                  title: Text(
                    l10n.delete,
                    style: const TextStyle(color: Colors.red),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showDeleteDialog(
                      user['id'] ?? user['uid'],
                      user['displayName'],
                      l10n,
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _changeUserPassword(Map<String, dynamic> user) async {
    final uid = (user['uid'] ?? user['id'])?.toString();
    if (uid == null || uid.isEmpty) return;
    var password = '';
    var confirmation = '';
    var showPassword = false;
    var showConfirmation = false;
    var saving = false;
    String? error;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => PopScope(
          canPop: !saving,
          child: AlertDialog(
            title: const Text('تغيير كلمة المرور'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text((user['displayName'] ?? '').toString()),
                  TextField(
                    obscureText: !showPassword,
                    enabled: !saving,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (value) => password = value,
                    decoration: InputDecoration(
                      labelText: 'كلمة المرور الجديدة',
                      suffixIcon: IconButton(
                        tooltip: showPassword
                            ? 'إخفاء كلمة المرور'
                            : 'إظهار كلمة المرور',
                        onPressed: saving
                            ? null
                            : () => refresh(() => showPassword = !showPassword),
                        icon: Icon(
                          showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                      ),
                    ),
                  ),
                  TextField(
                    obscureText: !showConfirmation,
                    enabled: !saving,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (value) => confirmation = value,
                    decoration: InputDecoration(
                      labelText: 'تأكيد كلمة المرور',
                      suffixIcon: IconButton(
                        tooltip: showConfirmation
                            ? 'إخفاء تأكيد كلمة المرور'
                            : 'إظهار تأكيد كلمة المرور',
                        onPressed: saving
                            ? null
                            : () => refresh(
                                () => showConfirmation = !showConfirmation,
                              ),
                        icon: Icon(
                          showConfirmation
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                      ),
                    ),
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialogContext),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (password.length < 8 ||
                            password.length > 128 ||
                            password.trim().isEmpty ||
                            password != confirmation) {
                          refresh(
                            () => error =
                                'أدخل كلمة مرور متطابقة من 8 إلى 128 حرفًا.',
                          );
                          return;
                        }
                        refresh(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          await FirebaseFunctions.instance
                              .httpsCallable('academychangeuserpassword')
                              .call({'uid': uid, 'password': password});
                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext);
                          }
                          if (mounted) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(
                                content: Text('تم تغيير كلمة المرور.'),
                              ),
                            );
                          }
                        } on FirebaseFunctionsException catch (failure) {
                          if (dialogContext.mounted) {
                            refresh(() {
                              saving = false;
                              error = switch (failure.code) {
                                'permission-denied' =>
                                  'لا تملك صلاحية تغيير كلمة مرور هذا الحساب.',
                                'not-found' => 'حساب الأكاديمية غير موجود.',
                                'unauthenticated' =>
                                  'أعد تسجيل الدخول ثم حاول مجددًا.',
                                'invalid-argument' => 'كلمة المرور غير مقبولة.',
                                _ => 'تعذّر تغيير كلمة المرور. حاول مجددًا.',
                              };
                            });
                          }
                        } catch (_) {
                          if (dialogContext.mounted) {
                            refresh(() {
                              saving = false;
                              error = 'تعذّر تغيير كلمة المرور. حاول مجددًا.';
                            });
                          }
                        }
                      },
                child: Text(saving ? 'جارٍ الحفظ…' : 'حفظ'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEditUserDialog(Map<String, dynamic> user, List<dynamic> allUsers) {
    final l10n = AppLocalizations.of(context)!;
    final currentUser = ApiService.currentUser;
    final canEditOwner = AdminAccess.isOwner(currentUser);
    if (!AdminAccess.canManageAccount(currentUser, user)) {
      showCustomSnackBar(context, 'تعديل حساب المالك متاح للمالك فقط.');
      return;
    }

    String currentRole = (user['role']?.toString() ?? '').isEmpty
        ? 'trainee'
        : user['role'].toString();
    String? currentParentId = user['parentId'];
    String? currentUnitType = (user['unitType'] ?? '').toString().trim();
    if (currentUnitType.isEmpty) {
      currentUnitType = null;
    }
    final normalizedDivision = (divisionLabelFromUser(user)).trim();
    String? currentDivision = normalizedDivision.isEmpty
        ? null
        : normalizedDivision;

    int currentLevel = int.tryParse((user['level'] ?? '1').toString()) ?? 1;
    if (currentLevel < 1 || currentLevel > 3) {
      currentLevel = 1;
    }
    final permissions = user['permissions'] is Map
        ? Map<String, dynamic>.from(user['permissions'] as Map)
        : <String, dynamic>{};
    bool currentHasInventoryAccess =
        permissions[AppPermissions.viewInventory] == true ||
        user[AppPermissions.viewInventory] == true;

    final userId = (user['id'] ?? user['uid'] ?? '').toString();

    if (currentParentId != null && currentParentId.isEmpty) {
      currentParentId = null;
    }
    String currentParentName = l10n.noTrainer;
    if (currentParentId != null) {
      final parent = allUsers.firstWhere(
        (u) => (u['id'] ?? u['uid']) == currentParentId,
        orElse: () => <String, dynamic>{},
      );
      if (parent.isNotEmpty) {
        currentParentName = (parent['displayName'] ?? l10n.noTrainer)
            .toString();
      } else {
        currentParentId = null;
      }
    }

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E2230),
              title: Text(
                l10n.editProfile,
                style: const TextStyle(color: Colors.white),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.role,
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    DropdownButton<String>(
                      value: currentRole,
                      isExpanded: true,
                      dropdownColor: const Color(0xFF2C2C2C),
                      style: const TextStyle(color: Colors.white),
                      underline: Container(height: 1, color: Colors.grey),
                      items: [
                        if (![
                          'owner',
                          'admin',
                          'trainer',
                          'trainee',
                        ].contains(currentRole))
                          DropdownMenuItem(
                            value: currentRole,
                            child: Text('الدور الحالي: $currentRole'),
                          ),
                        if (canEditOwner || currentRole == 'owner')
                          DropdownMenuItem(
                            value: 'owner',
                            child: Text(l10n.generalSupervisor),
                          ),
                        if (canEditOwner)
                          DropdownMenuItem(
                            value: 'admin',
                            child: Text(l10n.admin),
                          ),
                        DropdownMenuItem(
                          value: 'trainer',
                          child: Text(l10n.trainers),
                        ),
                        DropdownMenuItem(
                          value: 'trainee',
                          child: Text(l10n.trainees),
                        ),
                      ],
                      onChanged: (val) {
                        if (val == 'owner' && !canEditOwner) return;
                        setDialogState(() => currentRole = val!);
                      },
                    ),
                    const SizedBox(height: 16),

                    if (currentRole == 'trainee') ...[
                      Text(
                        l10n.traineeLevel,
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                      DropdownButton<int>(
                        value: currentLevel,
                        isExpanded: true,
                        dropdownColor: const Color(0xFF2C2C2C),
                        style: const TextStyle(color: Colors.white),
                        underline: Container(height: 1, color: Colors.grey),
                        items: [
                          DropdownMenuItem(
                            value: 1,
                            child: Text(l10n.level1Beginner),
                          ),
                          DropdownMenuItem(
                            value: 2,
                            child: Text(l10n.level2Intermediate),
                          ),
                          DropdownMenuItem(
                            value: 3,
                            child: Text(l10n.level3Advanced),
                          ),
                        ],
                        onChanged: (val) =>
                            setDialogState(() => currentLevel = val!),
                      ),
                      const SizedBox(height: 16),
                    ],

                    Text(
                      l10n.unitType,
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    DropdownButton<String>(
                      value: currentUnitType,
                      isExpanded: true,
                      hint: Text(
                        l10n.notSpecified,
                        style: const TextStyle(color: Colors.grey),
                      ),
                      dropdownColor: const Color(0xFF2C2C2C),
                      style: const TextStyle(color: Colors.white),
                      underline: Container(height: 1, color: Colors.grey),
                      items: [
                        DropdownMenuItem(
                          value: null,
                          child: Text(l10n.notSpecified),
                        ),
                        DropdownMenuItem(value: 'liwa', child: Text(l10n.liwa)),
                        DropdownMenuItem(
                          value: 'markazia',
                          child: Text(l10n.markazia),
                        ),
                      ],
                      onChanged: (val) =>
                          setDialogState(() => currentUnitType = val),
                    ),
                    const SizedBox(height: 16),

                    const Text(
                      'اللواء',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    DropdownButton<String>(
                      value: currentDivision,
                      isExpanded: true,
                      hint: Text(
                        l10n.notSpecified,
                        style: const TextStyle(color: Colors.grey),
                      ),
                      dropdownColor: const Color(0xFF2C2C2C),
                      style: const TextStyle(color: Colors.white),
                      underline: Container(height: 1, color: Colors.grey),
                      items: [
                        DropdownMenuItem(
                          value: null,
                          child: Text(l10n.notSpecified),
                        ),
                        const DropdownMenuItem(
                          value: 'اللواء الأول',
                          child: Text('اللواء الأول'),
                        ),
                        const DropdownMenuItem(
                          value: 'اللواء الثاني',
                          child: Text('اللواء الثاني'),
                        ),
                        const DropdownMenuItem(
                          value: 'اللواء الثالث',
                          child: Text('اللواء الثالث'),
                        ),
                        const DropdownMenuItem(
                          value: 'اللواء الرابع',
                          child: Text('اللواء الرابع'),
                        ),
                        const DropdownMenuItem(
                          value: 'المدفعية',
                          child: Text('المدفعية'),
                        ),
                        const DropdownMenuItem(
                          value: 'المركزية',
                          child: Text('المركزية'),
                        ),
                      ],
                      onChanged: (val) =>
                          setDialogState(() => currentDivision = val),
                    ),
                    const SizedBox(height: 16),

                    Text(
                      l10n.responsibleTrainer,
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    InkWell(
                      onTap: () async {
                        final result = await _showSelectParentDialog(
                          allUsers,
                          userId,
                        );
                        if (result != null) {
                          setDialogState(() {
                            currentParentId = result['id'];
                            currentParentName = result['name'];
                          });
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              currentParentName,
                              style: const TextStyle(color: Colors.white),
                            ),
                            const Icon(
                              Icons.arrow_drop_down,
                              color: Colors.white,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    if (currentRole == 'trainee' && canEditOwner) ...[
                      Row(
                        children: [
                          Checkbox(
                            value: currentHasInventoryAccess,
                            onChanged: (val) => setDialogState(
                              () => currentHasInventoryAccess = val ?? false,
                            ),
                            activeColor: const Color(0xFFFF9800),
                          ),
                          Expanded(
                            child: Text(
                              l10n.inventoryAccessPermission,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(
                    l10n.cancel,
                    style: const TextStyle(color: Colors.grey),
                  ),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    final dialogNavigator = Navigator.of(
                      context,
                      rootNavigator: true,
                    );

                    if (userId.isEmpty) {
                      if (messenger != null) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(l10n.failed),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                      return;
                    }

                    final updatedPermissions = Map<String, dynamic>.from(
                      permissions,
                    );
                    updatedPermissions[AppPermissions.viewInventory] =
                        currentHasInventoryAccess;

                    final safeDivision = currentDivision ?? '';
                    final success = await _apiService.updateUser({
                      'uid': userId,
                      'role': currentRole,
                      'parentId': currentParentId ?? '',
                      'unitType': currentUnitType ?? '',
                      'division': safeDivision,
                      'affiliation': affiliationFromDivision(safeDivision),
                      'level': currentLevel.clamp(1, 3),
                      if (canEditOwner) 'permissions': updatedPermissions,
                    });

                    if (!mounted) return;
                    if (success) {
                      if (dialogNavigator.canPop()) {
                        dialogNavigator.pop();
                      }
                      setState(() {
                        _usersFuture = _apiService.getUsers(forceRefresh: true);
                      });
                      if (messenger != null) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(l10n.userDataUpdated),
                            backgroundColor: Colors.green,
                          ),
                        );
                      }
                    } else if (messenger != null) {
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(l10n.failed),
                          backgroundColor: Colors.red,
                        ),
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                  child: Text(l10n.save),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<Map<String, dynamic>?> _showSelectParentDialog(
    List<dynamic> allUsers,
    String currentUserId,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final potentialParents = allUsers
        .where((u) => (u['id'] ?? u['uid']) != currentUserId)
        .toList();
    potentialParents.sort(
      (a, b) => _getRoleOrder(
        a['role'] ?? '',
      ).compareTo(_getRoleOrder(b['role'] ?? '')),
    );
    TextEditingController searchCtrl = TextEditingController();

    return await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final filtered = potentialParents.where((u) {
              final name = (u['displayName'] ?? '').toString().toLowerCase();
              return name.contains(searchCtrl.text.toLowerCase());
            }).toList();

            return AlertDialog(
              backgroundColor: const Color(0xFF1E2230),
              title: Text(
                l10n.selectNewParent,
                style: const TextStyle(color: Colors.white),
              ),
              content: SizedBox(
                width: double.maxFinite,
                height: 400,
                child: Column(
                  children: [
                    TextField(
                      controller: searchCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: l10n.lookup,
                        hintStyle: const TextStyle(color: Colors.grey),
                        prefixIcon: const Icon(
                          Icons.search,
                          color: Colors.grey,
                        ),
                      ),
                      onChanged: (v) => setModalState(() {}),
                    ),
                    const SizedBox(height: 10),
                    ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Colors.grey,
                        child: Icon(Icons.highlight_off, color: Colors.white),
                      ),
                      title: Text(
                        l10n.noTrainer,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onTap: () => Navigator.pop(context, {
                        'id': null,
                        'name': l10n.noTrainer,
                      }),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final user = filtered[index];
                          return ListTile(
                            title: Tooltip(
                              message: (user['displayName'] ?? 'Unknown')
                                  .toString(),
                              child: Text(
                                user['displayName'] ?? 'Unknown',
                                style: const TextStyle(color: Colors.white),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            onTap: () => Navigator.pop(context, {
                              'id': user['id'] ?? user['uid'],
                              'name': user['displayName'],
                            }),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _toggleBlockStatus(Map<String, dynamic> user, bool shouldBlock) async {
    final uid = (user['uid'] ?? user['id'] ?? '').toString();
    if (_blockingUsers.contains(uid) || AdminAccess.isOwner(user)) return;
    _blockingUsers.add(uid);
    try {
      final reason = await confirmBlockAction(
        context,
        name: user['displayName']?.toString() ?? 'الحساب',
        block: shouldBlock,
      );
      if (reason == null || !mounted) return;
      await _apiService.setUserBlocked(uid, shouldBlock, reason: reason);
      if (!mounted) return;
      await _onRefresh();
      if (mounted) {
        showCustomSnackBar(
          context,
          shouldBlock ? 'تم حظر الحساب' : 'تم فك حظر الحساب',
        );
      }
    } catch (_) {
      if (mounted) {
        showCustomSnackBar(context, 'تعذر تحديث حالة الحظر', isError: true);
      }
    } finally {
      _blockingUsers.remove(uid);
    }
  }

  void _showDeleteDialog(
    String userId,
    String? userName,
    AppLocalizations l10n,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _cardColor,
        title: Text(
          l10n.confirmDeletion,
          style: const TextStyle(color: Colors.white),
        ),
        content: Text(
          'إزالة عضوية ($userName) من الأكاديمية؟ تبقى بياناته وحساب تسجيل دخوله في التطبيقات الأخرى محفوظة. استخدم الحظر إذا أردت منع الدخول إلى الأكاديمية.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              l10n.cancel,
              style: const TextStyle(color: Colors.grey),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              final dialogNavigator = Navigator.of(ctx, rootNavigator: true);
              final deleted = await _apiService.deleteUser(userId);
              if (!ctx.mounted || !mounted) return;
              if (!deleted) {
                showCustomSnackBar(
                  context,
                  'تعذرت إزالة العضوية. تحقق من الصلاحية والاتصال.',
                );
                return;
              }
              if (dialogNavigator.canPop()) {
                dialogNavigator.pop();
              }
              await _onRefresh();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
  }

  Widget _buildDropdownFilter<T>({
    required T value,
    required String label,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    T? validValue = value;
    if (!items.any((item) => item.value == value)) {
      validValue = items.isNotEmpty ? items.first.value : null;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.3), width: 1),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: validValue,
          items: items,
          onChanged: onChanged,
          isExpanded: true,
          dropdownColor: _cardColor,
          style: const TextStyle(color: Colors.white, fontFamily: 'Cairo'),
          icon: const Icon(Icons.arrow_drop_down, color: Colors.white),
        ),
      ),
    );
  }
}
