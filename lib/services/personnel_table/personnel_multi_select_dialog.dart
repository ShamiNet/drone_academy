import 'package:flutter/material.dart';

Future<void> openPersonnelMultiSelectDialog({
  required BuildContext context,
  required String title,
  required Map<String, int> optionsWithCounts,
  required Set<String> currentSelection,
  required ValueChanged<Set<String>> onApply,
  Map<String, String>? customLabels,
}) async {
  final tempSelected = Set<String>.from(currentSelection);
  String dialogSearch = '';

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        final keys = optionsWithCounts.keys.where((k) {
          if (dialogSearch.trim().isEmpty) return true;
          final label = (customLabels?[k] ?? k).toLowerCase();
          return label.contains(dialogSearch.trim().toLowerCase());
        }).toList();

        return Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: const Color(0xFF1A2030),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                const Icon(
                  Icons.filter_alt_rounded,
                  color: Color(0xFF52D9BE),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 440,
              height: 430,
              child: Column(
                children: [
                  TextField(
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'بحث داخل الخيارات...',
                      hintStyle: const TextStyle(color: Colors.grey),
                      prefixIcon: const Icon(
                        Icons.search,
                        color: Colors.grey,
                        size: 18,
                      ),
                      filled: true,
                      fillColor: const Color(0xFF111622),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (v) => setDialogState(() => dialogSearch = v),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'المحدد: ${tempSelected.length} من ${optionsWithCounts.length}',
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                      Row(
                        children: [
                          TextButton(
                            onPressed: () =>
                                setDialogState(() => tempSelected.addAll(keys)),
                            child: const Text(
                              'تحديد الكل',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                setDialogState(() => tempSelected.clear()),
                            child: const Text(
                              'مسح',
                              style: TextStyle(
                                color: Colors.redAccent,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const Divider(color: Colors.white12, height: 1),
                  Expanded(
                    child: ListView.builder(
                      itemCount: keys.length,
                      itemBuilder: (_, idx) {
                        final key = keys[idx];
                        final count = optionsWithCounts[key] ?? 0;
                        final label = customLabels?[key] ?? key;
                        final isChecked = tempSelected.contains(key);

                        return CheckboxListTile(
                          dense: true,
                          value: isChecked,
                          activeColor: const Color(0xFF52D9BE),
                          checkColor: Colors.black,
                          title: Text(
                            label,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                          ),
                          secondary: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF26334D),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '$count',
                              style: const TextStyle(
                                color: Color(0xFF52D9BE),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          onChanged: (val) {
                            setDialogState(() {
                              if (val == true) {
                                tempSelected.add(key);
                              } else {
                                tempSelected.remove(key);
                              }
                            });
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF52D9BE),
                  foregroundColor: Colors.black,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text(
                  'تطبيق الفلتر',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );

  if (confirmed == true) onApply(tempSelected);
}