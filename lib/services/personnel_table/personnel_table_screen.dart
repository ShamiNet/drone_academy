import 'package:drone_academy/models/organization_tree.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'personnel_pdf_builder.dart';
import 'personnel_table_controls.dart';
import 'personnel_table_extractor.dart';
import 'personnel_table_filter_engine.dart';
import 'personnel_table_grid.dart';
import 'personnel_table_models.dart';
import 'personnel_table_sorter.dart';

class PersonnelTableReportScreen extends StatefulWidget {
  final List<UserMap> users;
  final String reportTitle;
  final String? subtitle;
  final OrganizationTree? tree;
  final String? branchRootId;

  const PersonnelTableReportScreen({
    super.key,
    required this.users,
    required this.reportTitle,
    this.subtitle,
    this.tree,
    this.branchRootId,
  });

  @override
  State<PersonnelTableReportScreen> createState() =>
      _PersonnelTableReportScreenState();
}

class _PersonnelTableReportScreenState
    extends State<PersonnelTableReportScreen> {
  final PersonnelTableFilterState _filterState = PersonnelTableFilterState();
  late Set<PersonnelTableColumn> _selectedColumns;
  late PersonnelSortOption _sortOption;
  bool _includeStatsInPdf = true;
  bool _showControlsPanel = true;

  final ScrollController _horizontalScrollCtrl = ScrollController();
  final ScrollController _verticalScrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _selectedColumns = {
      for (final col in PersonnelTableColumn.values)
        if (col.defaultSelected) col,
    };
    _sortOption = widget.tree != null
        ? PersonnelSortOption.hierarchy
        : PersonnelSortOption.unitAndName;
  }

  @override
  void dispose() {
    _horizontalScrollCtrl.dispose();
    _verticalScrollCtrl.dispose();
    super.dispose();
  }

  Map<String, int> _buildLeaderCounts(Map<String, String> outLabels) {
    final tree = widget.tree;
    if (tree == null) return {};
    final userIds = <String>{
      for (final u in widget.users) (u['id'] ?? u['uid']).toString(),
    };
    final leaders = tree.entries.values
        .where((e) => (tree.subtreeSizes[e.id] ?? 1) > 1 && userIds.contains(e.id))
        .toList()
      ..sort(
        (a, b) => (tree.subtreeSizes[b.id] ?? 1)
            .compareTo(tree.subtreeSizes[a.id] ?? 1),
      );
    final counts = <String, int>{};
    for (final l in leaders) {
      counts[l.id] = tree.subtreeSizes[l.id] ?? 1;
      outLabels[l.id] =
          l.subtitle.isNotEmpty ? '${l.label} (${l.subtitle})' : l.label;
    }
    return counts;
  }

  @override
  Widget build(BuildContext context) {
    final leaderLabels = <String, String>{};
    final leaderCounts = _buildLeaderCounts(leaderLabels);

    final orderedColumns = PersonnelTableColumn.values
        .where(_selectedColumns.contains)
        .toList();

    final availableSortOptions = PersonnelSortOption.values
        .where((o) => o != PersonnelSortOption.hierarchy || widget.tree != null)
        .toList();

    final sorted = PersonnelTableSorter.sortUsers(
      users: widget.users,
      sortOption: _sortOption,
      tree: widget.tree,
      branchRootId: widget.branchRootId,
    );

    final displayedUsers = PersonnelTableFilterEngine.applyFilters(
      sortedUsers: sorted,
      state: _filterState,
      tree: widget.tree,
    );

    final filterSummary = PersonnelTableFilterEngine.buildActiveFilterSummary(
      _filterState,
      widget.tree,
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF0E121B),
        appBar: AppBar(
          backgroundColor: const Color(0xFF141926),
          leading: IconButton(
            tooltip: 'رجوع',
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.reportTitle,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'المعروض والجاهز للطباعة: ${displayedUsers.length} من أصل ${widget.users.length} • الترتيب: ${_sortOption.label}',
                style: const TextStyle(
                  color: Color(0xFF52D9BE),
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: _showControlsPanel ? 'طي لوحة الفلاتر' : 'إظهار الفلاتر',
              icon: Icon(
                _showControlsPanel
                    ? Icons.expand_less_rounded
                    : Icons.tune_rounded,
                color: Colors.amber,
              ),
              onPressed: () =>
                  setState(() => _showControlsPanel = !_showControlsPanel),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF52D9BE),
                  foregroundColor: Colors.black,
                ),
                icon: const Icon(Icons.print_rounded, size: 19),
                label: Text(
                  'طباعة / PDF (${displayedUsers.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: () => Printing.layoutPdf(
                  name: 'personnel-comprehensive-table',
                  format: PdfPageFormat.a4.landscape,
                  onLayout: (_) => PersonnelPdfBuilder.buildTablePdfBytes(
                    users: displayedUsers,
                    columns: orderedColumns,
                    reportTitle: widget.reportTitle,
                    subtitle: widget.subtitle,
                    filterSummary: filterSummary,
                    sortLabel: _sortOption.label,
                    includeStatsSummary: _includeStatsInPdf,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            if (_showControlsPanel)
              PersonnelTableControlsPanel(
                filterState: _filterState,
                sortOption: _sortOption,
                availableSortOptions: availableSortOptions,
                selectedColumns: _selectedColumns,
                includeStatsInPdf: _includeStatsInPdf,
                alwiyaCounts: PersonnelTableFilterEngine.buildOptionCounts(
                  widget.users,
                  PersonnelTableExtractor.extractBrigadeLabel,
                  customComparator: (a, b) =>
                      PersonnelTableSorter.brigadeRank(a)
                          .compareTo(PersonnelTableSorter.brigadeRank(b)),
                ),
                sarayaCounts: PersonnelTableFilterEngine.buildOptionCounts(
                  widget.users,
                  PersonnelTableExtractor.extractSariyaLabel,
                  customComparator: (a, b) =>
                      PersonnelTableSorter.sariyaRank(a)
                          .compareTo(PersonnelTableSorter.sariyaRank(b)),
                ),
                levelCounts: PersonnelTableFilterEngine.buildOptionCounts(
                  widget.users,
                  (_, e) => e.level,
                  customComparator: (a, b) => b.compareTo(a),
                ),
                leaderCounts: leaderCounts,
                leaderLabels: leaderLabels,
                unitCounts: PersonnelTableFilterEngine.buildOptionCounts(
                  widget.users,
                  (_, e) => e.unit,
                ),
                groupCounts: PersonnelTableFilterEngine.buildOptionCounts(
                  widget.users,
                  (u, _) => (u['groupName'] ?? '').toString(),
                ),
                specCounts: PersonnelTableFilterEngine.buildOptionCounts(
                  widget.users,
                  (u, _) => (u['specialization'] ?? '').toString(),
                ),
                attrCounts: PersonnelTableFilterEngine.buildOptionCounts(
                  widget.users,
                  (u, _) => (u['attribute'] ?? '').toString(),
                ),
                jobCounts: PersonnelTableFilterEngine.buildOptionCounts(
                  widget.users,
                  (u, _) => (u['job'] ?? '').toString(),
                ),
                roleCounts: PersonnelTableFilterEngine.buildOptionCounts(
                  widget.users,
                  (_, e) => e.role,
                ),
                onChanged: () => setState(() {}),
                onResetFilters: () => setState(() => _filterState.clearAll()),
                onSortChanged: (opt) => setState(() {
                  _sortOption = opt;
                  if (opt == PersonnelSortOption.oldestFirst ||
                      opt == PersonnelSortOption.newestFirst) {
                    _selectedColumns.add(PersonnelTableColumn.joinDate);
                  }
                }),
                onStatsToggleChanged: (v) =>
                    setState(() => _includeStatsInPdf = v),
              ),
            PersonnelTableGrid(
              displayedUsers: displayedUsers,
              orderedColumns: orderedColumns,
              activeFilterSummary: filterSummary,
              sortLabel: _sortOption.label,
              horizontalScrollCtrl: _horizontalScrollCtrl,
              verticalScrollCtrl: _verticalScrollCtrl,
              onResetFilters: () => setState(() => _filterState.clearAll()),
            ),
          ],
        ),
      ),
    );
  }
}