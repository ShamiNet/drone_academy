import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AdminAccess {
  static const ownerEmail = 'kloklop8@gmail.com';
  static bool isOwner(Map<String, dynamic>? user) =>
      user != null &&
      (user['role'] == 'owner' ||
          user['email']?.toString().trim().toLowerCase() == ownerEmail);
  static bool isAdmin(Map<String, dynamic>? user) =>
      isOwner(user) || user?['role'] == 'admin';

  static List<String> assignableRoles(Map<String, dynamic>? actor) =>
      isOwner(actor)
      ? const ['trainee', 'trainer', 'admin', 'owner']
      : isAdmin(actor)
      ? const ['trainee', 'trainer']
      : const [];
  static bool canManageAccount(
    Map<String, dynamic>? actor,
    Map<String, dynamic> target,
  ) =>
      isOwner(actor) ||
      (isAdmin(actor) &&
          !isOwner(target) &&
          ['trainee', 'trainer'].contains(target['role']));

  static const ownerRoutes = {
    '/drawer_settings',
    '/urgent_call',
    '/civil_training_planner',
    '/owner_hub',
    '/owner_control',
    '/user_blocking',
    '/advanced_permissions',
    '/owner_challenge_settings',
    '/owner_challenge_reports',
    '/admin_app_control',
    '/system_errors',
    '/manage_access',
    '/admin_progress_access',
    '/broadcast_control',
    '/organization_workspace',
    '/org_chart',
    '/user_org_chart',
    '/ai_admin_query',
    '/ai_history',
  };
  static const adminRoutes = {
    '/admin_hub',
    '/admin-schedule',
    '/admin_quizzes',
    '/admin_review_results',
    '/manage_users',
    '/manage_trainings',
    '/manage_equipment',
    '/manage_inventory',
    '/bulk_task_import',
    '/manage_competitions',
    '/manage_tasks',
    '/data_operations',
  };

  /// Never authorize a sensitive operation from an editable local profile.
  static Future<Map<String, dynamic>> verify({
    bool ownerOnly = false,
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) async {
    final session = auth ?? FirebaseAuth.instance;
    final authUser = session.currentUser;
    if (authUser == null) throw StateError('سجّل الدخول أولًا.');
    final doc = await (firestore ?? FirebaseFirestore.instance)
        .collection('academy_users')
        .doc(authUser.uid)
        .get(const GetOptions(source: Source.server));
    if (authUser.email?.trim().toLowerCase() != ownerEmail &&
        (!doc.exists || doc.data()?['isBlocked'] == true)) {
      throw StateError('الحساب غير متاح أو محظور.');
    }
    if (session.currentUser?.uid != authUser.uid) {
      throw StateError('تغيّرت الجلسة؛ أعد المحاولة.');
    }
    final user = {
      ...?doc.data(), 'uid': authUser.uid, 'id': authUser.uid,
      // The owner email must come from Firebase Auth, not a profile field.
      'email': authUser.email ?? '',
    };
    if (!(ownerOnly ? isOwner(user) : isAdmin(user))) {
      throw StateError(
        ownerOnly ? 'هذه الأداة مخصصة للمالك.' : 'هذه الأداة مخصصة للإدارة.',
      );
    }
    return user;
  }
}
