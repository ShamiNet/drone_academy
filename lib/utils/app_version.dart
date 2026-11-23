class AppVersion {
  static List<int>? _parts(String value) {
    final match = RegExp(
      r'^v?(\d+)\.(\d+)\.(\d+)(?:\+\d+)?$',
    ).firstMatch(value.trim());
    return match == null
        ? null
        : [for (var i = 1; i <= 3; i++) int.parse(match.group(i)!)];
  }

  static int compare(String first, String second) {
    final a = _parts(first), b = _parts(second);
    if (a == null || b == null) return 0;
    for (var i = 0; i < 3; i++) {
      final result = a[i].compareTo(b[i]);
      if (result != 0) return result;
    }
    return 0;
  }

  static bool below(
    String current,
    String build,
    String target,
    dynamic targetBuild,
  ) {
    if (_parts(current) == null || _parts(target) == null) return false;
    final comparison = compare(current, target);
    return comparison < 0 ||
        (comparison == 0 &&
            (int.tryParse(build) ?? 0) <
                (int.tryParse(targetBuild?.toString() ?? '') ?? 0));
  }
}
