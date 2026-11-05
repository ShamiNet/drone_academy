import 'package:flutter_test/flutter_test.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/services/api/terminology_api_mixin.dart';
import 'package:drone_academy/services/api/auth_users_api_mixin.dart';
import 'package:drone_academy/services/api/trainings_api_mixin.dart';
import 'package:drone_academy/services/api/tasks_competitions_api_mixin.dart';
import 'package:drone_academy/services/api/equipment_inventory_api_mixin.dart';
import 'package:drone_academy/services/api/system_schedule_ai_api_mixin.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('التحقق من تكامل جميع الـ Mixins داخل ApiService دون انقطاع', () {
    final api = ApiService();

    // 1. فحص البنية الأساسية
    expect(api, isA<ApiClientBase>());

    // 2. فحص الوحدات الست المنفصلة
    expect(api, isA<TerminologyApiMixin>());
    expect(api, isA<AuthUsersApiMixin>());
    expect(api, isA<TrainingsApiMixin>());
    expect(api, isA<TasksCompetitionsApiMixin>());
    expect(api, isA<EquipmentInventoryApiMixin>());
    expect(api, isA<SystemScheduleAiApiMixin>());

    // 3. فحص استجابة الدوال الأساسية من كل Mixin
    expect(
      api.baseUrl,
      isEmpty,
    ); // Direct Firestore backend has no HTTP base URL.
    expect(api.getDefaultAppConfig(), isNotNull);
    expect(api.buildUri('/ping').toString(), contains('/ping'));
    expect(api.createClientMutationId('test'), startsWith('test_'));
  });
}
