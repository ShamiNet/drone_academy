import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

double organizationCaptureRatio(Size size) {
  if (size.width <= 0 ||
      size.height <= 0 ||
      !size.width.isFinite ||
      !size.height.isFinite) {
    throw StateError('مساحة الرسم غير جاهزة');
  }
  return math.min(
    2.0,
    math.min(
      math.sqrt(12000000 / (size.width * size.height)),
      16000 / math.max(size.width, size.height),
    ),
  );
}

Future<Uint8List> captureOrganizationChart(GlobalKey key) async {
  await WidgetsBinding.instance.endOfFrame;
  final boundary = key.currentContext?.findRenderObject();
  if (boundary is! RenderRepaintBoundary) {
    throw StateError('انتظر اكتمال تحميل الرسم ثم أعد المحاولة.');
  }
  final image = await boundary.toImage(
    pixelRatio: organizationCaptureRatio(boundary.size),
  );
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) throw StateError('تعذر التقاط الرسم');
    return bytes.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
