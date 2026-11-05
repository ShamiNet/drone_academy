import 'package:cloud_firestore/cloud_firestore.dart';
import 'api_client_base.dart';

mixin TerminologyApiMixin on ApiClientBase {
  FirebaseFirestore get _firestore => firestore;

  // جلب المصطلحات التكتيكية
  Future<List<dynamic>> getTerminology({
    String category = 'all',
    bool forceRefresh = false,
  }) async {
    return fetchWithCache(
      cacheKey: 'CACHE_TERMINOLOGY_$category',
      forceRefresh: forceRefresh,
      fetcher: () async {
        try {
          Query query = _firestore.collection('terminology');
          if (category.isNotEmpty && category != 'all') {
            query = query.where('category', isEqualTo: category);
          }
          final snapshot = await query.get();
          return snapshot.docs.map((doc) {
            final data = Map<String, dynamic>.from(doc.data() as Map);
            data['id'] = doc.id;
            return data;
          }).toList();
        } catch (e) {
          logApiError("GET_TERMINOLOGY_FIRESTORE", e.toString());
          rethrow;
        }
      },
    );
  }

  // اسم بديل متوافق مع الاستدعاءات
  Future<List<dynamic>> fetchTerminology({String? category}) async {
    return getTerminology(category: category ?? 'all');
  }

  // إرسال نتيجة التحدي
  Future<bool> submitChallengeResult(Map<String, dynamic> challengeData) async {
    try {
      final payload = Map<String, dynamic>.from(challengeData);
      final uid =
          payload['traineeUid'] ??
          payload['userId'] ??
          currentSessionUser?['uid'];
      final int score = (payload['score'] as num?)?.toInt() ?? 0;

      payload['createdAt'] = FieldValue.serverTimestamp();
      if (uid != null) {
        payload['traineeUid'] = uid;
      }

      // 1. تسجيل نتيجة التحدي في جدول التحديات
      await _firestore.collection('terminology_challenges').add(payload);

      // 2. تحديث أفضل نتيجة وإجمالي الجولات في الملف الشخصي للمستخدم
      if (uid != null && uid.toString().isNotEmpty) {
        final userRef = _firestore
            .collection('academy_users')
            .doc(uid.toString());
        await _firestore.runTransaction((transaction) async {
          final userDoc = await transaction.get(userRef);
          if (userDoc.exists) {
            final userData = userDoc.data() ?? {};
            final currentBest =
                (userData['bestChallengeScore'] as num?)?.toInt() ?? 0;
            final currentPlayed =
                (userData['totalChallengesPlayed'] as num?)?.toInt() ?? 0;

            final updates = <String, dynamic>{
              'totalChallengesPlayed': currentPlayed + 1,
              'lastChallengeDate': DateTime.now().toIso8601String(),
            };

            if (score > currentBest) {
              updates['bestChallengeScore'] = score;
            }

            transaction.update(userRef, updates);
          }
        });
        await invalidateCacheKey('CACHE_ACADEMY_USERS_V1');
      }

      await invalidateCacheKey('CACHE_TERMINOLOGY_LEADERBOARD');
      return true;
    } catch (e) {
      logApiError("SUBMIT_CHALLENGE_FIRESTORE", e.toString());
      return false;
    }
  }

  // جلب لوحة الصدارة للجولة النشطة
  Future<List<dynamic>> fetchChallengeLeaderboard() async {
    return fetchWithCache(
      cacheKey: 'CACHE_TERMINOLOGY_LEADERBOARD',
      fetcher: () async {
        try {
          final snapshot = await _firestore
              .collection('academy_users')
              .where('bestChallengeScore', isGreaterThan: 0)
              .orderBy('bestChallengeScore', descending: true)
              .limit(50)
              .get();

          return snapshot.docs.map((doc) {
            final data = Map<String, dynamic>.from(doc.data());
            data['id'] = doc.id;
            data['uid'] = doc.id;
            return data;
          }).toList();
        } catch (e) {
          logApiError("FETCH_CHALLENGE_LEADERBOARD_FIRESTORE", e.toString());
          rethrow;
        }
      },
    );
  }

  // جلب كافة تقارير التحدي (المالك)
  Future<List<dynamic>> fetchOwnerAllChallenges() async {
    try {
      final snapshot = await _firestore
          .collection('terminology_challenges')
          .orderBy('createdAt', descending: true)
          .limit(200)
          .get();

      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_OWNER_CHALLENGES_FIRESTORE", e.toString());
      return [];
    }
  }

  // جلب إعدادات التحدي
  Future<Map<String, dynamic>> fetchChallengeConfig() async {
    try {
      final doc = await _firestore
          .collection('app_config')
          .doc('terminology_challenge')
          .get();

      if (doc.exists && doc.data() != null) {
        return Map<String, dynamic>.from(doc.data()!);
      }

      return {
        'isEnabled': true,
        'secondsPerQuestion': 10,
        'questionCount': 10,
        'targetCategory': 'all',
        'enableCombo': true,
        'pointsPerQuestion': 100,
      };
    } catch (e) {
      logApiError("FETCH_CHALLENGE_CONFIG_FIRESTORE", e.toString());
      return {};
    }
  }

  // تحديث إعدادات التحدي
  Future<bool> updateChallengeConfig(Map<String, dynamic> config) async {
    try {
      await _firestore
          .collection('app_config')
          .doc('terminology_challenge')
          .set(config, SetOptions(merge: true));
      return true;
    } catch (e) {
      logApiError("UPDATE_CHALLENGE_CONFIG_FIRESTORE", e.toString());
      return false;
    }
  }

  // تصفير لوحة الصدارة
  Future<bool> resetChallengeLeaderboard() async {
    try {
      final usersSnap = await _firestore
          .collection('academy_users')
          .where('bestChallengeScore', isGreaterThan: 0)
          .get();

      final batch = _firestore.batch();
      for (var doc in usersSnap.docs) {
        batch.update(doc.reference, {
          'bestChallengeScore': 0,
          'totalChallengesPlayed': 0,
        });
      }
      await batch.commit();
      await invalidateCacheKey('CACHE_TERMINOLOGY_LEADERBOARD');
      await invalidateCacheKey('CACHE_ACADEMY_USERS_V1');
      return true;
    } catch (e) {
      logApiError("RESET_LEADERBOARD_FIRESTORE", e.toString());
      return false;
    }
  }

  // حذف نتيجة فردية
  Future<bool> deleteTerminologyChallenge(String id) async {
    try {
      await _firestore.collection('terminology_challenges').doc(id).delete();
      return true;
    } catch (e) {
      logApiError("DELETE_CHALLENGE_FIRESTORE", e.toString());
      return false;
    }
  }

  // الجلسة الحالية
  Future<Map<String, dynamic>?> getCurrentChallengeSession() async {
    try {
      final snapshot = await _firestore
          .collection('terminology_sessions')
          .where('isActive', isEqualTo: true)
          .limit(1)
          .get();

      if (snapshot.docs.isNotEmpty) {
        final data = Map<String, dynamic>.from(snapshot.docs.first.data());
        data['id'] = snapshot.docs.first.id;
        return data;
      }
      return null;
    } catch (e) {
      logApiError("GET_CURRENT_SESSION_FIRESTORE", e.toString());
      return null;
    }
  }

  // بدء جلسة جديدة (أرشفة السابقة)
  Future<bool> startNewChallengeSession([String? sessionName]) async {
    try {
      // إغلاق أي جلسات مفتوحة
      final activeSessions = await _firestore
          .collection('terminology_sessions')
          .where('isActive', isEqualTo: true)
          .get();

      final batch = _firestore.batch();
      for (var doc in activeSessions.docs) {
        batch.update(doc.reference, {
          'isActive': false,
          'endedAt': FieldValue.serverTimestamp(),
        });
      }

      // إنشاء الجلسة الجديدة
      final newDocRef = _firestore.collection('terminology_sessions').doc();
      batch.set(newDocRef, {
        'sessionName': sessionName ?? 'جولة تحدي جديدة',
        'isActive': true,
        'startedAt': FieldValue.serverTimestamp(),
        'createdBy': currentSessionUser?['uid'],
      });

      await batch.commit();
      return true;
    } catch (e) {
      logApiError("START_SESSION_FIRESTORE", e.toString());
      return false;
    }
  }

  // إقفال الجلسة الحالية
  Future<bool> closeChallengeSession() async {
    try {
      final activeSessions = await _firestore
          .collection('terminology_sessions')
          .where('isActive', isEqualTo: true)
          .get();

      final batch = _firestore.batch();
      for (var doc in activeSessions.docs) {
        batch.update(doc.reference, {
          'isActive': false,
          'endedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
      return true;
    } catch (e) {
      logApiError("CLOSE_SESSION_FIRESTORE", e.toString());
      return false;
    }
  }

  // تفريغ الأرشيف
  Future<bool> clearArchivedChallenges() async {
    try {
      final snapshot = await _firestore
          .collection('terminology_challenges')
          .limit(500)
          .get();

      final batch = _firestore.batch();
      for (var doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      return true;
    } catch (e) {
      logApiError("CLEAR_ARCHIVE_FIRESTORE", e.toString());
      return false;
    }
  }

  // تفريغ سجلات الجلسة الحالية
  Future<bool> clearCurrentSessionChallenges() async {
    return clearArchivedChallenges();
  }

  // سجل تحديات المتدرب الفردي
  Future<List<dynamic>> getTraineeChallengeHistory({
    String? traineeUid,
    bool forceRefresh = false,
  }) async {
    final uid = traineeUid ?? currentSessionUser?['uid'] ?? '';
    if (uid.isEmpty) return [];

    return fetchWithCache(
      cacheKey: 'CACHE_TRAINEE_CHALLENGES_$uid',
      forceRefresh: forceRefresh,
      fetcher: () async {
        try {
          final snapshot = await _firestore
              .collection('terminology_challenges')
              .where('traineeUid', isEqualTo: uid)
              .orderBy('createdAt', descending: true)
              .get();

          return snapshot.docs.map((doc) {
            final data = Map<String, dynamic>.from(doc.data());
            data['id'] = doc.id;
            return data;
          }).toList();
        } catch (e) {
          logApiError("GET_TRAINEE_CHALLENGE_HISTORY_FIRESTORE", e.toString());
          return [];
        }
      },
    );
  }
}
