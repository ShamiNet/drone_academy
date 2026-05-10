import 'package:isar/isar.dart';

part 'offline_request.g.dart';

@collection
class OfflineRequest {
  Id id = Isar.autoIncrement;
  late String endpoint;
  late String jsonData;
  late DateTime createdAt;
}
