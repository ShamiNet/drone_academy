class ErrorLogPresentation {
  static String time(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    return '${date.year}/${two(date.month)}/${two(date.day)} $hour:${two(date.minute)} ${date.hour < 12 ? 'ص' : 'م'}';
  }

  static String name(Map<String, dynamic> log) {
    final value = (log['userName'] ?? '').toString().trim();
    if (value.isNotEmpty &&
        !['unknown', 'anonymous', 'user'].contains(value.toLowerCase())) {
      return value;
    }
    final uid = (log['userId'] ?? '').toString();
    return uid.isEmpty || uid == 'Anonymous'
        ? 'قبل تحميل بيانات الحساب'
        : 'حساب دون اسم مسجل';
  }

  static String title(String error) {
    final value = error.toLowerCase();
    if (value.contains('sessionrestoreunavailable')) {
      return 'تعذّر التحقق من جلسة الدخول';
    }
    if (value.contains('request for permissions is already running')) {
      return 'تداخل طلب إذن الإشعارات';
    }
    if (value.contains('permission-denied')) {
      return 'رفض الوصول إلى بيانات محمية';
    }
    return error;
  }

  static String? explanation(String error) {
    final value = error.toLowerCase();
    if (value.contains('sessionrestoreunavailable') ||
        value.contains('تعذّر التحقق من جلسة الدخول')) {
      return 'تعذّر التحقق من جلسة الدخول مؤقتًا. هذا لا يعني حذف الجلسة؛ تحقّق من الاتصال ثم أعد المحاولة.';
    }
    if (value.contains('request for permissions is already running')) {
      return 'تداخل طلبان لإذن الإشعارات. النسخة الحالية توحّد تهيئة الإشعارات لمنع الطلب المتزامن.';
    }
    if (value.contains('permission-denied') ||
        value.contains('insufficient permissions')) {
      return 'رفض Firestore العملية بسبب صلاحيات الحساب أو حالة جلسته وقت الطلب. لا يعني ذلك فقدان البيانات.';
    }
    return null;
  }
}
