import 'package:flutter/material.dart';

class AdministrationTool {
  const AdministrationTool(this.route, this.title, this.description, this.icon);
  final String route, title, description;
  final IconData icon;
}

class AdministrationGroup {
  const AdministrationGroup(this.title, this.description, this.tools);
  final String title, description;
  final List<AdministrationTool> tools;
}

class AdministrationCatalog {
  static const owner =
      [
        AdministrationGroup(
          'الأمان وإدارة الوصول',
          'الأدوار الحساسة ومنح الصلاحيات وحماية الحسابات',
          [
            AdministrationTool(
              '/manage_access',
              'الأدوار وصلاحيات الحسابات',
              'إنشاء حسابات الإدارة وتحديد أدوار المستخدمين وصلاحياتهم',
              Icons.manage_accounts_outlined,
            ),
            AdministrationTool(
              '/advanced_permissions',
              'الصلاحيات الجماعية',
              'تطبيق أذونات محددة على لواء أو مجموعة مستهدفة',
              Icons.security_outlined,
            ),
            AdministrationTool(
              '/admin_progress_access',
              'تصاريح التقدم والاختبارات',
              'منح أو إيقاف الوصول إلى سجلات التدريب والاختبارات',
              Icons.rule_outlined,
            ),
            AdministrationTool(
              '/user_blocking',
              'حظر الحسابات والأجهزة',
              'إدارة الحظر ومتابعة الحسابات الموقوفة',
              Icons.gpp_bad_outlined,
            ),
          ],
        ),
        AdministrationGroup(
          'تخطيط التدريب المدني',
          'اختيار المواد وإعداد البرامج اليومية وحفظها وطباعتها',
          [
            AdministrationTool(
              '/civil_training_planner',
              'مخطط البرامج التدريبية المدنية',
              'توزيع المستويات والمواد المختارة على أسبوع أو شهر أو مدة مخصصة',
              Icons.event_note_outlined,
            ),
          ],
        ),
        AdministrationGroup(
          'النظام والبيانات',
          'إعدادات المنظومة والرقابة والنسخ الاحتياطية الكاملة',
          [
            AdministrationTool(
              '/owner_control',
              'نظرة عامة على النظام',
              'إحصاءات المستخدمين والاختبارات وسجلات الأخطاء',
              Icons.monitor_heart_outlined,
            ),
            AdministrationTool(
              '/admin_app_control',
              'حالة التطبيق والتحديثات',
              'الصيانة والإصدارات وسياسة التحديث الإلزامي',
              Icons.settings_applications_outlined,
            ),
            AdministrationTool(
              '/data_operations',
              'غرفة عمليات البيانات',
              'تصدير جميع الأقسام ومعاينة الملفات واستعادتها',
              Icons.storage_outlined,
            ),
            AdministrationTool(
              '/system_errors',
              'سجل أخطاء النظام',
              'مراجعة الأخطاء وتفاصيلها ومعالجة السجلات',
              Icons.bug_report_outlined,
            ),
          ],
        ),
        AdministrationGroup(
          'الهيكل والتواصل',
          'تنظيم التبعيات وإرسال التعميمات العامة',
          [
            AdministrationTool(
              '/org_chart',
              'الخريطة الهيكلية للوحدات',
              'خريطة تفاعلية بالسحب والإفلات والتنسيق البصري',
              Icons.account_tree_outlined,
            ),
            AdministrationTool(
              '/user_org_chart',
              'الخريطة الهيكلية للأفراد',
              'بطاقات الأفراد ومسارات الإشراف ونقل الفروع بأمان',
              Icons.groups_outlined,
            ),
            AdministrationTool(
              '/broadcast_control',
              'التعميمات والإشعارات',
              'إعداد البث العام أو الموجه قبل إرساله',
              Icons.campaign_outlined,
            ),
          ],
        ),
        AdministrationGroup(
          'رقابة التحديات',
          'الإعدادات العامة ونتائج تحدي المصطلحات',
          [
            AdministrationTool(
              '/owner_challenge_settings',
              'إعدادات التحدي السريع',
              'الزمن وعدد الأسئلة والتصنيفات ولوحة الصدارة',
              Icons.timer_outlined,
            ),
            AdministrationTool(
              '/owner_challenge_reports',
              'تقارير التحديات',
              'الجولات الحالية والمؤرشفة ونتائج المشاركين',
              Icons.assessment_outlined,
            ),
          ],
        ),
        AdministrationGroup(
          'أدوات الذكاء الاصطناعي',
          'تحليل آمن عبر Google Gemini ومسودات للمراجعة',
          [
            AdministrationTool(
              '/ai_admin_query',
              'المساعد الإداري',
              'استعلامات وتقارير وتوصيات مع نطاق بيانات واضح',
              Icons.psychology_outlined,
            ),
            AdministrationTool(
              '/ai_history',
              'سجل الاستعلامات',
              'استعراض السجل المحلي السابق للاستعلامات',
              Icons.history_outlined,
            ),
          ],
        ),
      ];
  static const admin = [
    AdministrationGroup(
      'التدريب والتقييم',
      'إدارة المحتوى والاختبارات ونتائج المتدربين',
      [
        AdministrationTool(
          '/manage_trainings',
          'المناهج والتدريبات',
          'إدارة المستويات والخطوات وتسلسل التدريب',
          Icons.school_outlined,
        ),
        AdministrationTool(
          '/admin_quizzes',
          'بنك الاختبارات',
          'إعداد الاختبارات والأسئلة ومراجعة النماذج',
          Icons.quiz_outlined,
        ),
        AdministrationTool(
          '/admin_review_results',
          'النتائج والتصحيح',
          'مراجعة الإجابات والتقييمات وإصدار التقارير',
          Icons.rate_review_outlined,
        ),
        AdministrationTool(
          '/manage_competitions',
          'المسابقات الميدانية',
          'إعداد المسابقات ومتابعة المشاركين والنتائج',
          Icons.emoji_events_outlined,
        ),
      ],
    ),
    AdministrationGroup(
      'الجداول والتكليفات',
      'تنسيق البرنامج اليومي ومتابعة الواجبات',
      [
        AdministrationTool(
          '/admin-schedule',
          'البرنامج اليومي والخدمات',
          'الحصص التدريبية والخدمات ونوبات الرباط',
          Icons.calendar_month_outlined,
        ),
        AdministrationTool(
          '/manage_tasks',
          'الواجبات والمهام',
          'إسناد الواجبات ومتابعة نسب الإنجاز',
          Icons.assignment_outlined,
        ),
        AdministrationTool(
          '/bulk_task_import',
          'استيراد الواجبات',
          'مراجعة مجموعة واجبات بصيغة JSON ثم استيرادها',
          Icons.upload_file_outlined,
        ),
      ],
    ),
    AdministrationGroup(
      'حسابات التدريب والموارد',
      'إدارة تشغيلية دون منح أدوار إدارية أو تغيير الصلاحيات',
      [
        AdministrationTool(
          '/manage_users',
          'المدربون والمتدربون',
          'إنشاء الحسابات وتحديث البيانات والتبعيات؛ منح الإدارة للمالك فقط',
          Icons.people_outline,
        ),
        AdministrationTool(
          '/manage_equipment',
          'المعدات والعهد',
          'حالة المعدات وسجلات الاستلام والتسليم',
          Icons.flight_outlined,
        ),
        AdministrationTool(
          '/manage_inventory',
          'المخزون والحركة',
          'الأصناف والكميات وسجلات الصرف والإرجاع',
          Icons.inventory_2_outlined,
        ),
      ],
    ),
    AdministrationGroup(
      'بيانات التشغيل',
      'نسخ الأقسام التشغيلية المتاحة لحساب الآدمن',
      [
        AdministrationTool(
          '/data_operations',
          'تصدير واستعادة بيانات التشغيل',
          'تُحجب أقسام الحسابات والصلاحيات والنظام الخاصة بالمالك',
          Icons.backup_outlined,
        ),
      ],
    ),
  ];
}
