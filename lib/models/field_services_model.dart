import 'package:drone_academy/models/daily_schedule_model.dart';

class DutyScheduleDay {
  final String id;
  final String date;
  final String dayName;
  final String weekStart;
  final List<String> dishwashing;
  final List<String> bathrooms;
  final List<String> kitchenFridge;
  final List<String> hallwayPrayer;
  final String generalNotes;

  DutyScheduleDay({
    required this.id,
    required this.date,
    required this.dayName,
    required this.weekStart,
    required this.dishwashing,
    required this.bathrooms,
    required this.kitchenFridge,
    required this.hallwayPrayer,
    required this.generalNotes,
  });

  factory DutyScheduleDay.fromJson(Map<String, dynamic> json) {
    return DutyScheduleDay(
      id: json['id']?.toString() ?? '',
      date: json['date']?.toString() ?? '',
      dayName: json['dayName']?.toString() ?? '',
      weekStart: json['weekStart']?.toString() ?? '',
      dishwashing: List<String>.from(json['dishwashing'] ?? []),
      bathrooms: List<String>.from(json['bathrooms'] ?? []),
      kitchenFridge: List<String>.from(json['kitchenFridge'] ?? []),
      hallwayPrayer: List<String>.from(json['hallwayPrayer'] ?? []),
      generalNotes:
          json['generalNotes']?.toString() ??
          'المحافظة على نظافة المكان بشكل عام',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date,
    'dayName': dayName,
    'weekStart': weekStart,
    'dishwashing': dishwashing,
    'bathrooms': bathrooms,
    'kitchenFridge': kitchenFridge,
    'hallwayPrayer': hallwayPrayer,
    'generalNotes': generalNotes,
  };
}

class GuardShift {
  final int shiftIndex;
  final String startTime;
  final String endTime;
  final List<String> guards;

  GuardShift({
    required this.shiftIndex,
    required this.startTime,
    required this.endTime,
    required this.guards,
  });

  factory GuardShift.fromJson(Map<String, dynamic> json) {
    return GuardShift(
      shiftIndex: int.tryParse(json['shiftIndex']?.toString() ?? '1') ?? 1,
      startTime: DailyScheduleItem.formatTo12Hour(
        json['startTime']?.toString() ?? '12:00 ص',
      ),
      endTime: DailyScheduleItem.formatTo12Hour(
        json['endTime']?.toString() ?? '01:30 ص',
      ),
      guards: List<String>.from(json['guards'] ?? []),
    );
  }

  Map<String, dynamic> toJson() => {
    'shiftIndex': shiftIndex,
    'startTime': startTime,
    'endTime': endTime,
    'guards': guards,
  };
}

class GuardScheduleDay {
  final String id;
  final String date;
  final String dayName;
  final List<GuardShift> shifts;
  final String generalNotes;

  GuardScheduleDay({
    required this.id,
    required this.date,
    required this.dayName,
    required this.shifts,
    required this.generalNotes,
  });

  factory GuardScheduleDay.fromJson(Map<String, dynamic> json) {
    return GuardScheduleDay(
      id: json['id']?.toString() ?? '',
      date: json['date']?.toString() ?? '',
      dayName: json['dayName']?.toString() ?? '',
      shifts:
          (json['shifts'] as List<dynamic>?)
              ?.map(
                (s) => GuardShift.fromJson(Map<String, dynamic>.from(s as Map)),
              )
              .toList() ??
          [],
      generalNotes:
          json['generalNotes']?.toString() ??
          'الرباط بالسلاح الكامل، وعدم الجلوس أثناء الرباط.',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date,
    'dayName': dayName,
    'shifts': shifts.map((s) => s.toJson()).toList(),
    'generalNotes': generalNotes,
  };
}
