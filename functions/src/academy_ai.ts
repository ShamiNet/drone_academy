import * as admin from "firebase-admin";
import * as logger from "firebase-functions/logger";
import {defineSecret} from "firebase-functions/params";
import {HttpsError, onCall} from "firebase-functions/v2/https";
import {actorFromRecords} from "./user_creation.js";
import {academyDeviceBlocked} from "./device_access.js";
import {createGoogleGenerator} from "./ai_provider.js";
import {AI_SCOPES, handleAcademyAi} from "./ai_core.js";

const keys = [
  defineSecret("ACADEMY_GEMINI_API_KEY"),
  defineSecret("ACADEMY_GEMINI_BACKUP_1"),
  defineSecret("ACADEMY_GEMINI_BACKUP_2"),
];
const generate = createGoogleGenerator(() => keys.map((key) => key.value()), {
  log: (event, data) => logger.warn(event, data),
});
export const academyai = onCall(
  {
    region: "us-central1",
    secrets: keys,
    timeoutSeconds: 90,
    memory: "256MiB",
    maxInstances: 3,
    concurrency: 8,
  },
  async (request) => {
    const db = admin.firestore();
    return handleAcademyAi(request.auth?.uid, request.data, {
      authorize: async (uid) => {
        const identity = await admin.auth().getUser(uid);
        const profile =
          (await db.collection("academy_users").doc(uid).get()).data() ??
          null;
        const actor = actorFromRecords(uid, identity, profile);
        if (!actor.owner) {
          throw new HttpsError(
            "permission-denied",
            "المساعد الذكي متاح للمالك فقط."
          );
        }
        if (
          identity.email?.trim().toLowerCase() !== "kloklop8@gmail.com" &&
          profile &&
          (await academyDeviceBlocked(profile))
        ) {
          throw new HttpsError("permission-denied", "الجهاز محظور.");
        }
        if (
          request.auth?.token.auth_time &&
          Number(request.auth.token.auth_time) * 1000 <
            new Date(identity.tokensValidAfterTime ?? 0).getTime()
        ) {
          throw new HttpsError(
            "unauthenticated",
            "انتهت الجلسة. سجّل الدخول مجددًا."
          );
        }
      },
      reserve: async (uid) => {
        const ref = db.collection("academy_ai_usage").doc(uid);
        await db.runTransaction(async (tx) => {
          const now = Date.now();
          const old = (await tx.get(ref)).data() ?? {};
          const minute =
            now - Number(old.minuteAt ?? 0) < 60000 ?
              Number(old.minuteCount ?? 0) :
              0;
          const day = new Date(now).toISOString().slice(0, 10);
          const daily = old.day === day ? Number(old.dayCount ?? 0) : 0;
          if (minute >= 8 || daily >= 100) {
            throw new HttpsError(
              "resource-exhausted",
              "بلغ حد الاستخدام: 8 طلبات في الدقيقة و100 في اليوم. أعد المحاولة لاحقًا."
            );
          }
          tx.set(ref, {
            minuteAt: minute ? old.minuteAt : now,
            minuteCount: minute + 1,
            day,
            dayCount: daily + 1,
          });
        });
      },
      read: async (scope, limit) => {
        const ref = db.collection(AI_SCOPES[scope].collection);
        const [sample, count] = await Promise.all([
          ref
            .orderBy(admin.firestore.FieldPath.documentId())
            .limit(limit)
            .get(),
          ref.count().get(),
        ]);
        return {
          records: sample.docs.map((doc) => doc.data()),
          total: count.data().count,
        };
      },
      generate,
    });
  }
);
