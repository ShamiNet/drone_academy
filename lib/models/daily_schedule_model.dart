class DailyScheduleItem {
  final String id;
  final String title;
  final String category;
  final String date;
  final String startTime;
  final String endTime;
  final String location;
  final String targetType;
  final String targetValue;
  final String instructorName;
  final String traineeNotes;
  final String? trainerNotes;
  final int remindMinutesBefore;
  final String repeatDuration;

  DailyScheduleItem({
    required this.id,
    required this.title,
    required this.category,
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.location,
    required this.targetType,
    required this.targetValue,
    required this.instructorName,
    required this.traineeNotes,
    this.trainerNotes,
    required this.remindMinutesBefore,
    this.repeatDuration = 'day',
  });

  factory DailyScheduleItem.fromJson(Map<String, dynamic> json) {
    return DailyScheduleItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      category: json['category']?.toString() ?? 'lesson',
      date: json['date']?.toString() ?? '',
      startTime: formatTo12Hour(json['startTime']?.toString() ?? '08:00'),
      endTime: formatTo12Hour(json['endTime']?.toString() ?? '09:30'),
      location: json['location']?.toString() ?? 'المقر الرئيسي',
      targetType: json['targetType']?.toString() ?? 'all',
      targetValue: json['targetValue']?.toString() ?? '',
      instructorName: json['instructorName']?.toString() ?? '',
      traineeNotes: json['traineeNotes']?.toString() ?? '',
      trainerNotes: json['trainerNotes']?.toString(),
      remindMinutesBefore:
          int.tryParse(json['remindMinutesBefore']?.toString() ?? '10') ?? 10,
      repeatDuration: json['repeatDuration']?.toString() ?? 'day',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'category': category,
    'date': date,
    'startTime': startTime,
    'endTime': endTime,
    'location': location,
    'targetType': targetType,
    'targetValue': targetValue,
    'instructorName': instructorName,
    'traineeNotes': traineeNotes,
    'trainerNotes': trainerNotes,
    'remindMinutesBefore': remindMinutesBefore,
    'repeatDuration': repeatDuration,
  };

  static String formatTo12Hour(String rawTime) {
    if (rawTime.contains('ص') ||
        rawTime.contains('م') ||
        rawTime.contains('AM') ||
        rawTime.contains('PM')) {
      return rawTime;
    }
    final clean = rawTime.trim();
    final parts = clean.split(':');
    if (parts.length < 2) return rawTime;
    int hour = int.tryParse(parts[0]) ?? 0;
    int min = int.tryParse(parts[1].split(' ')[0]) ?? 0;
    final period = hour >= 12 ? 'م' : 'ص';
    int h12 = hour % 12;
    if (h12 == 0) h12 = 12;
    final minStr = min.toString().padLeft(2, '0');
    return '$h12:$minStr $period';
  }

  static int parseTimeToMinutes(String time12) {
    try {
      final isPM = time12.contains('م') || time12.toUpperCase().contains('PM');
      final isAM = time12.contains('ص') || time12.toUpperCase().contains('AM');
      final clean = time12.replaceAll(RegExp(r'[^\d:]'), '').trim();
      final parts = clean.split(':');
      if (parts.length < 2) return 0;
      int hour = int.tryParse(parts[0]) ?? 0;
      int min = int.tryParse(parts[1]) ?? 0;
      if (isPM && hour < 12) hour += 12;
      if (isAM && hour == 12) hour = 0;
      return hour * 60 + min;
    } catch (_) {
      return 0;
    }
  }

  DateTime? get startDateTime {
    try {
      if (date.isEmpty) return null;
      final dateParts = date.split('-').map(int.parse).toList();
      if (dateParts.length < 3) return null;
      final mins = parseTimeToMinutes(startTime);
      final hour = mins ~/ 60;
      final minute = mins % 60;
      return DateTime(dateParts[0], dateParts[1], dateParts[2], hour, minute);
    } catch (_) {
      return null;
    }
  }

  DateTime? get endDateTime {
    try {
      if (date.isEmpty) return null;
      final dateParts = date.split('-').map(int.parse).toList();
      if (dateParts.length < 3) return null;
      final mins = parseTimeToMinutes(endTime);
      final hour = mins ~/ 60;
      final minute = mins % 60;
      return DateTime(dateParts[0], dateParts[1], dateParts[2], hour, minute);
    } catch (_) {
      return null;
    }
  }

  bool get isActiveNow {
    try {
      final now = DateTime.now();
      final todayStr =
          "${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";
      if (date != todayStr) return false;

      final currentMins = now.hour * 60 + now.minute;
      final startMins = parseTimeToMinutes(startTime);
      final endMins = parseTimeToMinutes(endTime);

      if (endMins >= startMins) {
        return currentMins >= startMins && currentMins <= endMins;
      } else {
        return currentMins >= startMins || currentMins <= endMins;
      }
    } catch (_) {
      return false;
    }
  }
}
