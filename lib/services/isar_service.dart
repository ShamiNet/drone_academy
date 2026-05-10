import 'package:drone_academy/models/local_training.dart';
import 'package:drone_academy/models/offline_request.dart';
import 'package:isar/isar.dart';
import 'package:path_provider/path_provider.dart';

class IsarService {
  late Isar isar;

  static final IsarService _instance = IsarService._internal();
  factory IsarService() => _instance;
  IsarService._internal();

  Future<void> init() async {
    final dir = await getApplicationDocumentsDirectory();
    isar = await Isar.open([
      LocalTrainingSchema,
      OfflineRequestSchema,
    ], directory: dir.path);
  }

  // حفظ التمارين
  Future<void> saveTrainings(List<LocalTraining> trainings) async {
    await isar.writeTxn(() => isar.localTrainings.putAll(trainings));
  }
}
