import 'package:cloud_firestore/cloud_firestore.dart';

enum OfflineSubmitStatus { synced, queued, failed }

abstract class ApiClientBase {
  String get baseUrl;
  Future<Map<String, dynamic>> invokeAcademyAi(
    Map<String, dynamic> payload,
  ) async => throw StateError('اتصال المساعد غير مهيأ.');
  FirebaseFirestore get firestore => FirebaseFirestore.instance;

  Map<String, String> get authHeaders => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  Uri buildUri(String endpoint, [Map<String, dynamic>? queryParams]) {
    final cleanEndpoint = endpoint.startsWith('/') ? endpoint : '/$endpoint';
    final fullUrl = '$baseUrl$cleanEndpoint';
    if (queryParams == null || queryParams.isEmpty) {
      return Uri.parse(fullUrl);
    }
    final uri = Uri.parse(fullUrl);
    return uri.replace(
      queryParameters: queryParams.map((k, v) => MapEntry(k, v.toString())),
    );
  }

  Map<String, dynamic>? get currentSessionUser;
  String createClientMutationId(String prefix);
  Future<Map<String, dynamic>> testServerConnectivity();
  void logApiError(String tag, dynamic error);
  Future<void> invalidateCacheKey(String key);
  Future<void> invalidateCompetitionEntriesCache({
    String? competitionId,
    String? traineeUid,
  });
  Map<String, dynamic> buildRequesterPayload();
  Map<String, dynamic> withRequester(Map<String, dynamic> data);
  String? normalizeDateValue(dynamic value);

  Future<List<dynamic>> fetchWithCache({
    required String cacheKey,
    required Future<List<dynamic>> Function() fetcher,
    bool forceRefresh = false,
  });

  Stream<List<dynamic>> createSmartStream({
    required Future<List<dynamic>> Function() fetcher,
    required String cacheKey,
    bool emitEmptyResults = false,
  });
}
