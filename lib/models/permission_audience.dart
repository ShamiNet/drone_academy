import '../utils/admin_access.dart';
import '../utils/app_permissions.dart';
import '../utils/organization_mapping.dart';

class PermissionAudience {
  static const scopes = <String, String>{
    'all': 'جميع الوحدات',
    'liwa:first': 'اللواء الأول',
    'liwa:second': 'اللواء الثاني',
    'liwa:third': 'اللواء الثالث',
    'liwa:fourth': 'اللواء الرابع',
    'liwa:artillery': 'المدفعية',
    'markazia': 'المركزية بكل أقسامها',
    'markazia:first': 'المركزية / السرية الأولى',
    'markazia:second': 'المركزية / السرية الثانية',
    'markazia:third': 'المركزية / السرية الثالثة',
    'markazia:fourth': 'المركزية / السرية الرابعة',
    'markazia:administrative': 'المركزية / إداري',
    'unknown': 'غير محدد',
  };

  static String unitKey(Map<String, dynamic> user) {
    final type = normalizeOrganizationValue(user['unitType']).toLowerCase();
    final division = normalizeOrganizationValue(user['division']);
    final mapped = affiliationFromDivision(division);
    final rawAffiliation = normalizeOrganizationValue(
      user['affiliation'],
    ).toLowerCase();
    final affiliation =
        mapped.isNotEmpty && !(type == 'markazia' && mapped == 'central')
        ? mapped
        : rawAffiliation;
    if (type == 'markazia') {
      return [
            'first',
            'second',
            'third',
            'fourth',
            'administrative',
          ].contains(affiliation)
          ? 'markazia:$affiliation'
          : 'markazia';
    }
    if (affiliation == 'central') return 'markazia';
    if ([
      'first',
      'second',
      'third',
      'fourth',
      'artillery',
    ].contains(affiliation)) {
      return 'liwa:$affiliation';
    }
    return 'unknown';
  }

  static bool matches(Map<String, dynamic> user, String scope) {
    if (!scopes.containsKey(scope)) return false;
    final unit = unitKey(user);
    return scope == 'all' ||
        scope == unit ||
        (scope == 'markazia' && unit.startsWith('markazia:'));
  }

  static bool eligible(
    Map<String, dynamic> user, {
    required bool includeAdmins,
  }) {
    if (AdminAccess.isOwner(user)) return false;
    final role = user['role']?.toString().toLowerCase();
    return role == 'trainee' ||
        role == 'trainer' ||
        (includeAdmins && role == 'admin');
  }

  static bool enabled(Map<String, dynamic> user, String key) =>
      AppPermissions.hasForUser(user, key);

  /// Seed legacy flags only when there is no permission map. A new map must not
  /// accidentally revoke the user's unrelated legacy permissions.
  static Map<String, dynamic> merge(
    Map<String, dynamic> user,
    Map<String, bool> changes,
  ) => {
    if (user['permissions'] is Map)
      ...Map<String, dynamic>.from(user['permissions'] as Map)
    else
      for (final item in AppPermissions.allPermissions)
        if (user.containsKey(item.key)) item.key: user[item.key] == true,
    ...changes,
  };
}
