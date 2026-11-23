import {taskNoticeAllowed} from "./task_notification_guard.js";
import {academyDeviceBlocked} from "./device_access.js";
// 1. تغيير طريقة الاستيراد لتناسب V2
import {
  onDocumentCreated,
  onDocumentDeleted,
} from "firebase-functions/v2/firestore";
import {HttpsError, onCall} from "firebase-functions/v2/https";
import {onSchedule} from "firebase-functions/v2/scheduler";
import * as admin from "firebase-admin";
import {FieldValue, Timestamp} from "firebase-admin/firestore";
import * as logger from "firebase-functions/logger";

import {notifyUsers} from "./notifications.js";
export {
  onacademybroadcastcreated,
  onacademynotificationcreated,
} from "./notifications.js";

import {actorFromRecords, handleCreateUser} from "./user_creation.js";

admin.initializeApp();

// =================================================================
// الدالة الأولى: إرسال إشعار عند انضمام متدرب جديد (بصيغة V2)
// =================================================================
export const onnewtraineesignup = onDocumentCreated(
  {document: "academy_users/{userId}", retry: true},
  async (event) => {
    // V2: البيانات موجودة داخل event.data
    const snapshot = event.data;
    if (!snapshot) {
      logger.log("No data associated with the event");
      return;
    }
    const newUser = snapshot.data();

    if (newUser.role === "trainee") {
      logger.log(`New trainee signed up: ${newUser.displayName}`);

      const trainersSnapshot = await admin
        .firestore()
        .collection("academy_users")
        .where("role", "==", "trainer")
        .get();

      if (trainersSnapshot.empty) {
        logger.log("No trainers found to notify.");
        return;
      }

      await notifyUsers(
        trainersSnapshot.docs.map((doc) => doc.id),
        "متدرب جديد انضم للأكاديمية!",
        `المتدرب ${newUser.displayName || "الجديد"} قد قام بإنشاء حساب.`,
        {type: "new_trainee", eventId: event.id}
      );
    }
  }
);

// =================================================================
// الدالة الثانية: حذف المستخدم من نظام المصادقة (بصيغة V2)
// =================================================================
export const onuserdeleted = onDocumentDeleted(
  "academy_users/{userId}",
  async (event) => {
    // Firebase Auth identities are shared by other applications. Removing an
    // academy membership must never delete the shared login account.
    logger.info(
      "Academy membership removed; shared Auth identity retained",
      {
        uid: event.params.userId,
      }
    );
  }
);

// =================================================================
// الدالة الثالثة: إنشاء مستخدم جديد بواسطة المدير (بصيغة V2)
// =================================================================
export const createnewuser = onCall(async (request) =>
  handleCreateUser(request, {
    authorize: async (uid) => {
      const [identity, profile] = await Promise.all([
        admin.auth().getUser(uid),
        admin.firestore().collection("academy_users").doc(uid).get(),
      ]);
      const data = profile.data() ?? null;
      if (
        identity.email?.trim().toLowerCase() !== "kloklop8@gmail.com" &&
        data &&
        (await academyDeviceBlocked(data))
      ) {
        return actorFromRecords(uid, identity, {...data, isBlocked: true});
      }
      return actorFromRecords(uid, identity, data);
    },
    getProfile: async (uid) =>
      (
        await admin.firestore().collection("academy_users").doc(uid).get()
      ).data() ?? null,
    createAuth: async (data) => {
      await admin.auth().createUser(data);
    },
    createProfile: async (uid, data) => {
      await admin
        .firestore()
        .collection("academy_users")
        .doc(uid)
        .create(data);
    },
    deleteAuth: async (uid) => {
      await admin.auth().deleteUser(uid);
    },
    timestamp: () => FieldValue.serverTimestamp(),
    operationFailed: (uid, stage, code, trace) =>
      logger.error("User creation operation failed", {
        uid,
        stage,
        code,
        trace,
      }),
    cleanupFailed: (uid) =>
      logger.error("User creation cleanup required", {uid}),
  })
);

// =================================================================
// نظام الواجبات اليومية: دوال الإشعارات (Daily Tasks Notifications)
// =================================================================

/**
 * يخزّن إشعاراً داخل التطبيق لكل مستخدم (يظهر في notifications_screen حتى لو
 * كان إذن الإشعارات مرفوضاً)، ثم يحاول إرسال إشعار Push عبر FCM.
 * @param {string[]} uids Recipient user IDs.
 * @param {string} title Notification title.
 * @param {string} body Notification body.
 * @param {Record<string, string>} data Routing metadata.
 */
// =================================================================
// الدالة الرابعة: إشعار المستهدفين عند إنشاء واجب جديد
// =================================================================
export const ontaskcreated = onDocumentCreated(
  {document: "tasks/{taskId}", retry: true},
  async (event) => {
    const snapshot = event.data;
    if (!snapshot) return;
    const task = snapshot.data();
    if (task.isActive !== true) return;
    const taskId = event.params.taskId;
    const db = admin.firestore();

    let targetUids: string[] = [];
    if (task.assignMode === "all") {
      const usersSnap = await db.collection("academy_users").get();
      targetUids = usersSnap.docs.map((d) => d.id);
    } else if (task.assignMode === "role" && task.assignRole) {
      const usersSnap = await db
        .collection("academy_users")
        .where("role", "==", task.assignRole)
        .get();
      targetUids = usersSnap.docs.map((d) => d.id);
    } else if (
      task.assignMode === "users" &&
      Array.isArray(task.assignUserIds)
    ) {
      targetUids = task.assignUserIds;
    }

    if (targetUids.length === 0) {
      logger.log(
        `Task ${taskId} has no resolved targets, skipping notify.`
      );
      return;
    }

    logger.log(
      `Task "${task.title}" (${taskId}): notifying ${targetUids.length} user(s).`
    );
    await notifyUsers(
      targetUids,
      "واجب جديد",
      `تم تكليفك بواجب جديد: ${task.title}`,
      {type: "new_task", taskId, eventId: event.id}
    );
  }
);

// =================================================================
// الدالة الخامسة: إشعار الأونر/منشئ الواجب عند كل تحديث تقدم
// =================================================================
export const ontaskprogressupdatecreated = onDocumentCreated(
  {document: "task_progress/{progressId}/updates/{updateId}", retry: true},
  async (event) => {
    const snapshot = event.data;
    if (!snapshot) return;
    const update = snapshot.data();
    const progressId = event.params.progressId;
    const db = admin.firestore();

    const progressDoc = await db
      .collection("task_progress")
      .doc(progressId)
      .get();
    if (!progressDoc.exists) return;
    const progress = progressDoc.data();
    if (!progress) return;

    const taskDoc = await db
      .collection("tasks")
      .doc(progress.taskId)
      .get();
    const ownerUid = taskDoc.exists ? taskDoc.data()?.createdBy : null;
    if (!ownerUid) return;

    const isCompleted = progress.status === "completed";
    const progressLabel =
      progress.type === "counter" ?
        `${update.value ?? progress.currentValue}/${progress.targetValue} ${progress.unit || ""}`.trim() :
        `${update.percent ?? progress.percent ?? 0}%`;

    const title = isCompleted ? "🎉 اكتمال واجب" : "تحديث تقدم واجب";
    const body = isCompleted ?
      `${progress.userName} أنهى واجب "${progress.taskTitle}" بالكامل!` :
      `${progress.userName} حقق ${progressLabel} في واجب "${progress.taskTitle}".`;

    await notifyUsers([ownerUid], title, body, {
      type: isCompleted ? "task_completed" : "task_progress",
      taskId: progress.taskId,
      progressId,
      eventId: event.id,
    });
  }
);

// =================================================================
// الدالة السادسة: فحص دوري للواجبات المتأخرة وتذكير المستخدم/الأونر
// ملاحظة: هذا الاستعلام يحتاج فهرساً مركباً (status in [...] + deadlineAt <=)،
// عند أول تشغيل ستحصل على رابط في السجلات (logs) لإنشائه تلقائياً من Firebase.
// =================================================================
export const checkoverduetasks = onSchedule("every 3 hours", async () => {
  const db = admin.firestore();
  const now = Timestamp.now();

  const snapshot = await db
    .collection("task_progress")
    .where("status", "in", ["pending", "in_progress"])
    .where("deadlineAt", "<=", now)
    .get();

  if (snapshot.empty) {
    logger.log("checkOverdueTasks: no overdue tasks found.");
    return;
  }

  for (const doc of snapshot.docs) {
    const progress = doc.data();
    if (
      !(await taskNoticeAllowed(
        {
          type: "task_overdue",
          taskId: progress.taskId,
          progressId: doc.id,
        },
        async (path) => (await db.doc(path).get()).data()
      ))
    ) {
      continue;
    }
    // Never mutate historical learner progress when suppressing a notice.

    await notifyUsers(
      [progress.userId],
      "⏰ تأخرت في واجب!",
      `لم تُكمل واجب "${progress.taskTitle}" بعد الموعد المحدد. المنجز حتى الآن: ${progress.percent || 0}%.`,
      {
        type: "task_overdue",
        taskId: progress.taskId,
        progressId: doc.id,
        eventId: `overdue-${doc.id}`,
      }
    );

    const taskDoc = await db
      .collection("tasks")
      .doc(progress.taskId)
      .get();
    const ownerUid = taskDoc.exists ? taskDoc.data()?.createdBy : null;

    if (ownerUid) {
      const remaining =
        progress.type === "counter" ?
          `${Math.max(0, (progress.targetValue || 0) - (progress.currentValue || 0))} ${progress.unit || ""} متبقية`.trim() :
          `${Math.max(0, 100 - (progress.percent || 0))}% متبقي`;

      await notifyUsers(
        [ownerUid],
        "تأخر مستخدم في واجب",
        `المستخدم ${progress.userName} تأخر في واجب "${progress.taskTitle}". ${remaining}.`,
        {
          type: "user_overdue",
          taskId: progress.taskId,
          progressId: doc.id,
          eventId: `overdue-${doc.id}`,
        }
      );
    }
  }

  logger.log(
    `checkOverdueTasks: processed ${snapshot.size} overdue doc(s).`
  );
});

export {academyai} from "./academy_ai.js";

export {
  academywebpush,
  onacademywebnotificationcreated,
} from "./academy_web_push.js";

export const academychangeuserpassword = onCall(async (request) => {
  const actorUid = request.auth?.uid;
  if (!actorUid) throw new HttpsError("unauthenticated", "Sign in first.");
  const auth = admin.auth();
  const profiles = admin.firestore().collection("academy_users");
  const [actor, profile] = await Promise.all([
    auth.getUser(actorUid),
    profiles.doc(actorUid).get(),
  ]);
  const validAfter = Date.parse(actor.tokensValidAfterTime ?? "") / 1000;
  const signedInAt = request.auth?.token.auth_time;
  if (
    typeof signedInAt !== "number" ||
    (Number.isFinite(validAfter) && signedInAt < validAfter)
  ) {
    throw new HttpsError("unauthenticated", "Sign in again.");
  }
  const owner = actorFromRecords(actorUid, actor, profile.data() ?? null);
  const isRoot =
    actor.email?.trim().toLowerCase() === "kloklop8@gmail.com";
  if (
    !owner.owner ||
    (!isRoot && (await academyDeviceBlocked(profile.data() ?? {})))
  ) {
    throw new HttpsError("permission-denied", "Owner access required.");
  }

  const {uid, password} = request.data ?? {};
  if (
    typeof uid !== "string" ||
    !uid ||
    uid.length > 128 ||
    uid.includes("/") ||
    typeof password !== "string" ||
    password.length < 8 ||
    password.length > 128 ||
    !password.trim()
  ) {
    throw new HttpsError(
      "invalid-argument",
      "Invalid account or password."
    );
  }
  const targetProfile = await profiles.doc(uid).get();
  if (!targetProfile.exists) {
    throw new HttpsError("not-found", "Academy account not found.");
  }
  try {
    const target = await auth.getUser(uid);
    if (
      !isRoot &&
      (target.email?.trim().toLowerCase() === "kloklop8@gmail.com" ||
        (uid !== actorUid && targetProfile.data()?.role === "owner"))
    ) {
      throw new HttpsError(
        "permission-denied",
        "Protected owner account."
      );
    }
    await auth.updateUser(uid, {password});
  } catch (error) {
    if (error instanceof HttpsError) throw error;
    const code = (error as {code?: string}).code;
    if (code === "auth/user-not-found") {
      throw new HttpsError("not-found", "Academy account not found.");
    }
    if (code === "auth/invalid-password") {
      throw new HttpsError("invalid-argument", "Invalid password.");
    }
    throw new HttpsError("internal", "Could not change password.");
  }
  return {ok: true};
});

export {
  onacademychatmessagecreated,
  academyurgentcall,
  academycreatedirectchat,
} from "./academy_chat.js";
