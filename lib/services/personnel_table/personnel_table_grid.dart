import 'package:flutter/material.dart';
import 'personnel_table_extractor.dart';
import 'personnel_table_models.dart';

class PersonnelTableGrid extends StatelessWidget {
  final List<UserMap> displayedUsers;
  final List<PersonnelTableColumn> orderedColumns;
  final String activeFilterSummary;
  final String sortLabel;
  final ScrollController horizontalScrollCtrl;
  final ScrollController verticalScrollCtrl;
  final VoidCallback onResetFilters;

  const PersonnelTableGrid({
    super.key,
    required this.displayedUsers,
    required this.orderedColumns,
    required this.activeFilterSummary,
    required this.sortLabel,
    required this.horizontalScrollCtrl,
    required this.verticalScrollCtrl,
    required this.onResetFilters,
  });

  void _scrollHorizontalBy(double delta) {
    if (!horizontalScrollCtrl.hasClients) return;
    final maxExtent = horizontalScrollCtrl.position.maxScrollExtent;
    final target = (horizontalScrollCtrl.offset + delta).clamp(0.0, maxExtent);
    horizontalScrollCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: const Color(0xFF192030),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    activeFilterSummary.isEmpty
                        ? 'الترتيب الحالي: $sortLabel • اسحب أفقياً أو استخدم الأسهم لاستعراض الأعمدة'
                        : 'الفلاتر المفعّلة: $activeFilterSummary',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: activeFilterSummary.isEmpty
                          ? Colors.white54
                          : const Color(0xFF52D9BE),
                      fontSize: 11.5,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'تمرير لليمين',
                  icon: const Icon(Icons.arrow_forward_ios_rounded,
                      size: 15, color: Colors.white70),
                  onPressed: () => _scrollHorizontalBy(-320),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'تمرير لليسار',
                  icon: const Icon(Icons.arrow_back_ios_new_rounded,
                      size: 15, color: Colors.white70),
                  onPressed: () => _scrollHorizontalBy(320),
                ),
              ],
            ),
          ),
          Expanded(
            child: displayedUsers.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.search_off_rounded,
                            color: Colors.white38, size: 46),
                        const SizedBox(height: 8),
                        const Text(
                          'لا توجد سجلات مطابقة للفلاتر المحددة',
                          style: TextStyle(color: Colors.white70, fontSize: 14),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: onResetFilters,
                          icon: const Icon(Icons.refresh, size: 16),
                          label: const Text('إعادة ضبط الفلاتر'),
                        ),
                      ],
                    ),
                  )
                : Scrollbar(
                    controller: horizontalScrollCtrl,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      controller: horizontalScrollCtrl,
                      scrollDirection: Axis.horizontal,
                      child: Scrollbar(
                        controller: verticalScrollCtrl,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: verticalScrollCtrl,
                          scrollDirection: Axis.vertical,
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(
                              const Color(0xFF1B365D),
                            ),
                            headingRowHeight: 44,
                            dataRowMinHeight: 38,
                            dataRowMaxHeight: 46,
                            columnSpacing: 22,
                            horizontalMargin: 16,
                            columns: [
                              const DataColumn(
                                label: Text(
                                  'م',
                                  style: TextStyle(
                                    color: Colors.amber,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                              ...orderedColumns.map(
                                (col) => DataColumn(
                                  label: Text(
                                    col.label,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                            rows: List<DataRow>.generate(
                              displayedUsers.length,
                              (idx) {
                                final u = displayedUsers[idx];
                                return DataRow(
                                  color: WidgetStateProperty.all(
                                    idx.isEven
                                        ? const Color(0xFF131824)
                                        : const Color(0xFF181F2E),
                                  ),
                                  cells: [
                                    DataCell(
                                      Text(
                                        '${idx + 1}',
                                        style: const TextStyle(
                                          color: Colors.amber,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    ...orderedColumns.map(
                                      (col) => DataCell(
                                        Text(
                                          PersonnelTableExtractor.cellValue(
                                            u,
                                            col,
                                          ),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}