import 'package:isar/isar.dart';

part 'local_training.g.dart'; // هذا الملف سيتم توليده تلقائياً

@collection
class LocalTraining {
  Id id = Isar.autoIncrement;

  @Index(unique: true)
  late String firestoreId;

  late String title;
  late String description;
  late int level;
  late int order;

  List<LocalStep>? steps;
}

@embedded
class LocalStep {
  late String title;
  late String description;
  late int order;
}
