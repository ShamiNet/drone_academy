import 'permission_audience.dart';

class ChatAudience {
  static String uid(Map<String, dynamic> user) =>
      (user['uid'] ?? user['id'] ?? '').toString();
  static bool eligible(Map<String, dynamic> user) =>
      uid(user).isNotEmpty &&
      user['isBlocked'] != true &&
      ['owner', 'admin', 'trainer', 'trainee'].contains(user['role']);
  static String value(Map<String, dynamic> user, String field) =>
      (field == 'rank' ? user['rank'] ?? user['attribute'] : user[field])
          ?.toString()
          .trim() ??
      '';
  static bool matches(
    Map<String, dynamic> user, {
    String scope = 'all',
    Map<String, String> filters = const {},
    String search = '',
  }) {
    if (!eligible(user) || !PermissionAudience.matches(user, scope)) {
      return false;
    }
    for (final entry in filters.entries) {
      if (entry.value.isNotEmpty && value(user, entry.key) != entry.value) {
        return false;
      }
    }
    final query = search.trim().toLowerCase();
    return query.isEmpty ||
        ['displayName', 'email', 'nickname'].any(
          (key) => (user[key] ?? '').toString().toLowerCase().contains(query),
        );
  }
}
