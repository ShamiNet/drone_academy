// 1. تغيير طريقة الاستيراد لتناسب V2
import {onDocumentCreated, onDocumentDeleted} from "firebase-functions/v2/firestore";
import {onCall, HttpsError} from "firebase-functions/v2/https";
import {onSchedule} from "firebase-functions/v2/scheduler";
import * as admin from "firebase-admin";
import * as logger from "firebase-functions/logger";

admin.initializeApp();

// =================================================================
// الدالة الأولى: إرسال إشعار عند انضمام متدرب جديد (بصيغة V2)
// =================================================================
export const onnewtraineesignup = onDocumentCreated("users/{userId}", async (event) => {
  // V2: البيانات موجودة داخل event.data
  const snapshot = event.data;
  if (!snapshot) {
    logger.log("No data associated with the event");
    return;
  }
  const newUser = snapshot.data();

  if (newUser.role === "trainee") {
    logger.log(`New trainee signed up: ${newUser.displayName}`);

    const trainersSnapshot = await admin.firestore().collection("users")
      .where("role", "==", "trainer").get();

    if (trainersSnapshot.empty) {
      logger.log("No trainers found to notify.");
      return;
    }

    const tokens: string[] = [];
    trainersSnapshot.forEach((doc) => {
      const trainer = doc.data();
      if (trainer.fcmToken) {
        tokens.push(trainer.fcmToken);
      }
    });

    if (tokens.length === 0) {
      logger.log("No trainers with FCM tokens found.");
      return;
    }

    const payload = {
      notification: {
        title: "متدرب جديد انضم للأكاديمية!",
        body: `المتدرب ${newUser.displayName} قد قام بإنشاء حساب.`,
      },
    };

    logger.log(`Sending notification to ${tokens.length} trainers.`);
    await admin.messaging().sendToDevice(tokens, payload);
  }
});

// =================================================================
// الدالة الثانية: حذف المستخدم من نظام المصادقة (بصيغة V2)
// =================================================================
export const onuserdeleted = onDocumentDeleted("users/{userId}", async (event) => {
  // V2: الـ ID موجود داخل event.params
  const userId = event.params.userId;
  logger.log(`Attempting to delete user from Auth: ${userId}`);

  try {
    await admin.auth().deleteUser(userId);
    logger.log(`Successfully deleted user ${userId} from Auth.`);
  } catch (error) {
    logger.error(`Error deleting user ${userId} from Auth:`, error);
  }
});


// =================================================================
// الدالة الثالثة: إنشاء مستخدم جديد بواسطة المدير (بصيغة V2)
// =================================================================
export const createnewuser = onCall(async (request) => {
  // V2: معلومات المصادقة والبيانات موجودة في "request"
  const callerUid = request.auth?.uid;
  if (!callerUid) {
    throw new HttpsError(
      "unauthenticated",
      "The function must be called while authenticated."
    );
  }

  const callerDoc = await admin.firestore().collection("users").doc(callerUid).get();
  if (callerDoc.data()?.role !== "admin") {
    throw new HttpsError(
      "permission-denied",
      "Only admins can create new users."
    );
  }

  const {email, password, displayName, role, parentId} = request.data;

  try {
    const userRecord = await admin.auth().createUser({
      email: email,
      password: password,
      displayName: displayName,
    });

    logger.log("Successfully created new user:", userRecord.uid);

    await admin.firestore().collection("users").doc(userRecord.uid).set({
      uid: userRecord.uid,
      email: email,
      displayName: displayName,
      role: role,
      parentId: parentId ?? "",
      photoUrl: "",
      fcmToken: "",
    });

    return {result: `User ${displayName} created successfully.`};
  } catch (error) {
    logger.error("Error creating new user:", error);
    throw new HttpsError(
      "internal",
      "An error occurred while creating the user."
    );
  }
});

// =================================================================
// نظام الواجبات اليومية: دوال الإشعارات (Daily Tasks Notifications)
// =================================================================

/**
 * يخزّن إشعاراً داخل التطبيق لكل مستخدم (يظهر في notifications_screen حتى لو
 * كان إذن الإشعارات مرفوضاً)، ثم يحاول إرسال إشعار Push عبر FCM.
 */
async function notifyUsers(
  uids: string[],
  title: string,
  body: string,
  data: Record<string, string> = {}
): Promise<void> {
  const uniqueUids = Array.from(new Set(uids.filter(Boolean)));
  if (uniqueUids.length === 0) return;

  const db = admin.firestore();
  const now = admin.firestore.Timestamp.now();

  // 1. تخزين نسخة داخل التطبيق (مجموعة user_notifications)
  const batch = db.batch();
  uniqueUids.forEach((uid) => {
    const ref = db.collection("user_notifications").doc();
    batch.set(ref, {uid, title, body, data, isRead: false, createdAt: now});
  });
  await batch.commit();

  // 2. جلب رموز FCM لهؤلاء المستخدمين وإرسال Push
  try {
    const userDocs = await db.getAll(
      ...uniqueUids.map((uid) => db.collection("users").doc(uid))
    );
    const tokens = userDocs
      .map((doc) => doc.data()?.fcmToken)
      .filter((token): token is string => !!token);

    if (tokens.length === 0) return;

    await admin.messaging().sendEachForMulticast({
      tokens,
      notification: {title, body},
      data,
    });
  } catch (error) {
    logger.error("notifyUsers: failed to send push notification", error);
  }
}

// =================================================================
// الدالة الرابعة: إشعار المستهدفين عند إنشاء واجب جديد
// =================================================================
export const ontaskcreated = onDocumentCreated(
  "tasks/{taskId}",
  async (event) => {
    const snapshot = event.data;
    if (!snapshot) return;
    const task = snapshot.data();
    const taskId = event.params.taskId;
    const db = admin.firestore();

    let targetUids: string[] = [];
    if (task.assignMode === "all") {
      const usersSnap = await db.collection("users").get();
      targetUids = usersSnap.docs.map((d) => d.id);
    } else if (task.assignMode === "role" && task.assignRole) {
      const usersSnap = await db
        .collection("users")
        .where("role", "==", task.assignRole)
        .get();
      targetUids = usersSnap.docs.map((d) => d.id);
    } else if (task.assignMode === "users" && Array.isArray(task.assignUserIds)) {
      targetUids = task.assignUserIds;
    }

    if (targetUids.length === 0) {
      logger.log(`Task ${taskId} has no resolved targets, skipping notify.`);
      return;
    }

    logger.log(`Task "${task.title}" (${taskId}): notifying ${targetUids.length} user(s).`);
    await notifyUsers(
      targetUids,
      "واجب جديد",
      `تم تكليفك بواجب جديد: ${task.title}`,
      {type: "new_task", taskId}
    );
  }
);

// =================================================================
// الدالة الخامسة: إشعار الأونر/منشئ الواجب عند كل تحديث تقدم
// =================================================================
export const ontaskprogressupdatecreated = onDocumentCreated(
  "task_progress/{progressId}/updates/{updateId}",
  async (event) => {
    const snapshot = event.data;
    if (!snapshot) return;
    const update = snapshot.data();
    const progressId = event.params.progressId;
    const db = admin.firestore();

    const progressDoc = await db.collection("task_progress").doc(progressId).get();
    if (!progressDoc.exists) return;
    const progress = progressDoc.data();
    if (!progress) return;

    const taskDoc = await db.collection("tasks").doc(progress.taskId).get();
    const ownerUid = taskDoc.exists ? taskDoc.data()?.createdBy : null;
    if (!ownerUid) return;

    const isCompleted = progress.status === "completed";
    const progressLabel = progress.type === "counter" ?
      `${update.value ?? progress.currentValue}/${progress.targetValue} ${progress.unit || ""}`.trim() :
      `${update.percent ?? progress.percent ?? 0}%`;

    const title = isCompleted ? "🎉 اكتمال واجب" : "تحديث تقدم واجب";
    const body = isCompleted ?
      `${progress.userName} أنهى واجب "${progress.taskTitle}" بالكامل!` :
      `${progress.userName} حقق ${progressLabel} في واجب "${progress.taskTitle}".`;

    await notifyUsers(
      [ownerUid],
      title,
      body,
      {
        type: isCompleted ? "task_completed" : "task_progress",
        taskId: progress.taskId,
        progressId,
      }
    );
  }
);

// =================================================================
// الدالة السادسة: فحص دوري للواجبات المتأخرة وتذكير المستخدم/الأونر
// ملاحظة: هذا الاستعلام يحتاج فهرساً مركباً (status in [...] + deadlineAt <=)،
// عند أول تشغيل ستحصل على رابط في السجلات (logs) لإنشائه تلقائياً من Firebase.
// =================================================================
export const checkoverduetasks = onSchedule("every 3 hours", async () => {
  const db = admin.firestore();
  const now = admin.firestore.Timestamp.now();

  const snapshot = await db
    .collection("task_progress")
    .where("status", "in", ["pending", "in_progress"])
    .where("deadlineAt", "<=", now)
    .get();

  if (snapshot.empty) {
    logger.log("checkOverdueTasks: no overdue tasks found.");
    return;
  }

  const taskOwnerCache = new Map<string, string | null>();

  for (const doc of snapshot.docs) {
    const progress = doc.data();
    await doc.ref.update({status: "overdue"});

    await notifyUsers(
      [progress.userId],
      "⏰ تأخرت في واجب!",
      `لم تُكمل واجب "${progress.taskTitle}" بعد الموعد المحدد. المنجز حتى الآن: ${progress.percent || 0}%.`,
      {type: "task_overdue", taskId: progress.taskId, progressId: doc.id}
    );

    let ownerUid = taskOwnerCache.get(progress.taskId);
    if (ownerUid === undefined) {
      const taskDoc = await db.collection("tasks").doc(progress.taskId).get();
      ownerUid = taskDoc.exists ? (taskDoc.data()?.createdBy || null) : null;
      taskOwnerCache.set(progress.taskId, ownerUid);
    }

    if (ownerUid) {
      const remaining = progress.type === "counter" ?
        `${Math.max(0, (progress.targetValue || 0) - (progress.currentValue || 0))} ${progress.unit || ""} متبقية`.trim() :
        `${Math.max(0, 100 - (progress.percent || 0))}% متبقي`;

      await notifyUsers(
        [ownerUid],
        "تأخر مستخدم في واجب",
        `المستخدم ${progress.userName} تأخر في واجب "${progress.taskTitle}". ${remaining}.`,
        {type: "user_overdue", taskId: progress.taskId, progressId: doc.id}
      );
    }
  }

  logger.log(`checkOverdueTasks: processed ${snapshot.size} overdue doc(s).`);
});