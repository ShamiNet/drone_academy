import 'package:flutter/material.dart';
import 'personnel_multi_select_dialog.dart';
import 'personnel_table_filter_engine.dart';
import 'personnel_table_models.dart';

class PersonnelTableControlsPanel extends StatelessWidget {
  final PersonnelTableFilterState filterState;
  final PersonnelSortOption sortOption;
  final List<PersonnelSortOption> availableSortOptions;
  final Set<PersonnelTableColumn> selectedColumns;
  final bool includeStatsInPdf;
  final Map<String, int> alwiyaCounts;
  final Map<String, int> sarayaCounts;
  final Map<String, int> levelCounts;
  final Map<String, int> leaderCounts;
  final Map<String, String> leaderLabels;
  final Map<String, int> unitCounts;
  final Map<String, int> groupCounts;
  final Map<String, int> specCounts;
  final Map<String, int> attrCounts;
  final Map<String, int> jobCounts;
  final Map<String, int> roleCounts;
  final VoidCallback onChanged;
  final VoidCallback onResetFilters;
  final ValueChanged<PersonnelSortOption> onSortChanged;
  final ValueChanged<bool> onStatsToggleChanged;

  const PersonnelTableControlsPanel({
    super.key,
    required this.filterState,
    required this.sortOption,
    required this.availableSortOptions,
    required this.selectedColumns,
    required this.includeStatsInPdf,
    required this.alwiyaCounts,
    required this.sarayaCounts,
    required this.levelCounts,
    required this.leaderCounts,
    required this.leaderLabels,
    required this.unitCounts,
    required this.groupCounts,
    required this.specCounts,
    required this.attrCounts,
    required this.jobCounts,
    required this.roleCounts,
    required this.onChanged,
    required this.onResetFilters,
    required this.onSortChanged,
    required this.onStatsToggleChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF141926),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildFiltersRow(context),
          const SizedBox(height: 8),
          _buildStatusChipsRow(),
          const SizedBox(height: 8),
          _buildColumnsChipsRow(),
        ],
      ),
    );
  }

  Widget _buildFiltersRow(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 220,
          height: 36,
          child: TextField(
            style: const TextStyle(color: Colors.white, fontSize: 12.5),
            decoration: InputDecoration(
              hintText: 'بحث شامل (اسم، رقم، هاتف...)',
              hintStyle: const TextStyle(color: Colors.grey, fontSize: 11.5),
              prefixIcon: const Icon(Icons.search, color: Colors.grey, size: 17),
              contentPadding: EdgeInsets.zero,
              filled: true,
              fillColor: const Color(0xFF1E2536),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (val) {
              filterState.searchQuery = val;
              onChanged();
            },
          ),
        ),
        Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF1E2536),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.amber.withValues(alpha: 0.55)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.sort_rounded, color: Colors.amber, size: 17),
              const SizedBox(width: 6),
              DropdownButtonHideUnderline(
                child: DropdownButton<PersonnelSortOption>(
                  value: sortOption,
                  dropdownColor: const Color(0xFF1E2536),
                  style: const TextStyle(
                    color: Colors.amber,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                  items: availableSortOptions
                      .map(
                        (opt) => DropdownMenuItem(
                          value: opt,
                          child: Text('ترتيب: ${opt.label}'),
                        ),
                      )
                      .toList(),
                  onChanged: (opt) {
                    if (opt != null) onSortChanged(opt);
                  },
                ),
              ),
            ],
          ),
        ),
        if (alwiyaCounts.isNotEmpty)
          _filterBtn(context, 'الألوية والمركزية', Icons.military_tech_outlined,
              filterState.selectedAlwiya, alwiyaCounts),
        if (sarayaCounts.isNotEmpty)
          _filterBtn(context, 'السرايا', Icons.security_outlined,
              filterState.selectedSaraya, sarayaCounts),
        _filterBtn(context, 'المستوى', Icons.school_outlined,
            filterState.selectedLevels, levelCounts),
        if (leaderCounts.isNotEmpty)
          _filterBtn(context, 'الفرع / القائد', Icons.account_tree_outlined,
              filterState.selectedLeaderIds, leaderCounts,
              customLabels: leaderLabels),
        _filterBtn(context, 'الوحدة', Icons.flag_outlined,
            filterState.selectedUnits, unitCounts),
        _filterBtn(context, 'المجموعة', Icons.groups_outlined,
            filterState.selectedGroups, groupCounts),
        _filterBtn(context, 'الاختصاص', Icons.engineering_outlined,
            filterState.selectedSpecs, specCounts),
        _filterBtn(context, 'الصفة', Icons.label_outline,
            filterState.selectedAttributes, attrCounts),
        _filterBtn(context, 'العمل', Icons.work_outline,
            filterState.selectedJobs, jobCounts),
        _filterBtn(context, 'الدور', Icons.shield_outlined,
            filterState.selectedRoles, roleCounts),
        if (filterState.activeCount > 0)
          ActionChip(
            backgroundColor: Colors.redAccent.withValues(alpha: 0.2),
            side: const BorderSide(color: Colors.redAccent),
            avatar: const Icon(Icons.filter_alt_off,
                size: 16, color: Colors.redAccent),
            label: Text(
              'مسح الفلاتر (${filterState.activeCount})',
              style: const TextStyle(
                color: Colors.redAccent,
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            onPressed: onResetFilters,
          ),
      ],
    );
  }

  Widget _filterBtn(
    BuildContext context,
    String label,
    IconData icon,
    Set<String> targetSet,
    Map<String, int> options, {
    Map<String, String>? customLabels,
  }) {
    final isActive = targetSet.isNotEmpty;
    return InkWell(
      onTap: () => openPersonnelMultiSelectDialog(
        context: context,
        title: 'تصفية حسب $label',
        optionsWithCounts: options,
        customLabels: customLabels,
        currentSelection: targetSet,
        onApply: (s) {
          targetSet
            ..clear()
            ..addAll(s);
          onChanged();
        },
      ),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: isActive
              ? const Color(0xFF52D9BE).withValues(alpha: 0.18)
              : const Color(0xFF1E2536),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive ? const Color(0xFF52D9BE) : Colors.white12,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 16,
                color: isActive ? const Color(0xFF52D9BE) : Colors.white70),
            const SizedBox(width: 6),
            Text(
              isActive ? '$label (${targetSet.length})' : label,
              style: TextStyle(
                color: isActive ? const Color(0xFF52D9BE) : Colors.white,
                fontSize: 12,
                fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.arrow_drop_down,
                size: 18,
                color: isActive ? const Color(0xFF52D9BE) : Colors.white54),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusChipsRow() {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ...PersonnelStatusFilter.values.map((st) {
          final selected = filterState.statusFilter == st;
          return ChoiceChip(
            visualDensity: VisualDensity.compact,
            label: Text(
              st.label,
              style: TextStyle(
                fontSize: 11,
                color: selected ? Colors.black : Colors.white70,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            selected: selected,
            selectedColor: Colors.amber,
            backgroundColor: const Color(0xFF1E2536),
            onSelected: (_) {
              filterState.statusFilter = st;
              onChanged();
            },
          );
        }),
        const SizedBox(width: 8),
        FilterChip(
          visualDensity: VisualDensity.compact,
          label: const Text('ملخص إحصائي في PDF', style: TextStyle(fontSize: 11)),
          selected: includeStatsInPdf,
          selectedColor: const Color(0xFF52D9BE),
          checkmarkColor: Colors.black,
          labelStyle: TextStyle(
            color: includeStatsInPdf ? Colors.black : Colors.white70,
            fontWeight: includeStatsInPdf ? FontWeight.bold : FontWeight.normal,
          ),
          backgroundColor: const Color(0xFF1E2536),
          onSelected: onStatsToggleChanged,
        ),
      ],
    );
  }

  Widget _buildColumnsChipsRow() {
    final allSelected =
        selectedColumns.length == PersonnelTableColumn.values.length;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ActionChip(
          visualDensity: VisualDensity.compact,
          backgroundColor: const Color(0xFF26334D),
          label: Text(
            allSelected
                ? 'الأعمدة الافتراضية'
                : 'تحديد كل الأعمدة (${PersonnelTableColumn.values.length})',
            style: const TextStyle(
              color: Colors.amber,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
          onPressed: () {
            selectedColumns.clear();
            if (allSelected) {
              selectedColumns.addAll(
                PersonnelTableColumn.values.where((c) => c.defaultSelected),
              );
            } else {
              selectedColumns.addAll(PersonnelTableColumn.values);
            }
            onChanged();
          },
        ),
        ...PersonnelTableColumn.values.map((col) {
          final isSelected = selectedColumns.contains(col);
          return FilterChip(
            visualDensity: VisualDensity.compact,
            label: Text(
              col.label,
              style: TextStyle(
                color: isSelected ? Colors.black : Colors.white70,
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            selected: isSelected,
            selectedColor: const Color(0xFF52D9BE),
            backgroundColor: const Color(0xFF1E2536),
            checkmarkColor: Colors.black,
            onSelected: (checked) {
              if (checked) {
                selectedColumns.add(col);
              } else if (selectedColumns.length > 1) {
                selectedColumns.remove(col);
              }
              onChanged();
            },
          );
        }),
      ],
    );
  }
}