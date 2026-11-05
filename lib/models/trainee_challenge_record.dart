class TraineeChallengeRecord {
  final String id;
  final String traineeUid;
  final String traineeName;
  final int totalQuestions;
  final int correctAnswers;
  final int score;
  final int timeSpentSeconds;
  final String category;
  final DateTime createdAt;

  const TraineeChallengeRecord({
    required this.id,
    required this.traineeUid,
    required this.traineeName,
    required this.totalQuestions,
    required this.correctAnswers,
    required this.score,
    required this.timeSpentSeconds,
    required this.category,
    required this.createdAt,
  });

  factory TraineeChallengeRecord.fromJson(Map<String, dynamic> json) {
    return TraineeChallengeRecord(
      id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
      traineeUid: json['traineeUid']?.toString() ?? '',
      traineeName: json['traineeName']?.toString() ?? 'متدرب مجهول',
      totalQuestions:
          int.tryParse(json['totalQuestions']?.toString() ?? '0') ?? 0,
      correctAnswers:
          int.tryParse(json['correctAnswers']?.toString() ?? '0') ?? 0,
      score: int.tryParse(json['score']?.toString() ?? '0') ?? 0,
      timeSpentSeconds:
          num.tryParse(
            (json['totalTimeSeconds'] ?? json['timeSpentSeconds'] ?? '0')
                .toString(),
          )?.round() ??
          0,
      category: json['category']?.toString() ?? 'all',
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'traineeUid': traineeUid,
      'traineeName': traineeName,
      'totalQuestions': totalQuestions,
      'correctAnswers': correctAnswers,
      'score': score,
      'timeSpentSeconds': timeSpentSeconds,
      'category': category,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  double get accuracyRate =>
      totalQuestions > 0 ? (correctAnswers / totalQuestions) * 100 : 0.0;
}
