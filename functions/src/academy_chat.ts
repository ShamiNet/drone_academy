import {createHash} from "node:crypto";
import * as admin from "firebase-admin";
import {onDocumentCreated} from "firebase-functions/v2/firestore";
import {onCall, HttpsError} from "firebase-functions/v2/https";
import {Timestamp} from "firebase-admin/firestore";
import {academyDeviceBlocked} from "./device_access.js";
import {notifyUsers} from "./notifications.js";

/** Bound transient retry work to a single invocation.
 * @param {Function} send Idempotent delivery operation.
 * @return {Promise<void>} Completion or final failure.
 */
export async function deliverChatNotification(
  send: () => Promise<void>
): Promise<void> {
  for (let attempt = 0; attempt < 3; attempt++) {
    try {
      await send();
      return;
    } catch (error) {
      if (attempt === 2) throw error;
      await new Promise((resolve) => setTimeout(resolve, 250));
    }
  }
}

export const onacademychatmessagecreated = onDocumentCreated(
  {
    document: "academy_chats/{chatId}/messages/{messageId}",
    region: "europe-west3",
    retry: false,
    timeoutSeconds: 60,
  },
  async (event) => {
    await deliverChatNotification(async () => {
      const message = event.data?.data();
      if (!message) return;
      const chat = (
        await admin
          .firestore()
          .doc(`academy_chats/${event.params.chatId}`)
          .get()
      ).data();
      if (
        !chat ||
        !Array.isArray(chat.members) ||
        !chat.members.includes(message.senderId)
      ) {
        return;
      }
      const recipients = chat.members.filter(
        (id: string) => id !== message.senderId
      );
      // Lock-screen payloads never include private message text or coordinates.
      await notifyUsers(
        recipients,
        "رسالة جديدة في الأكاديمية",
        "لديك رسالة جديدة. افتح الدردشة للاطلاع عليها.",
        {
          type: "academy_chat",
          chatId: event.params.chatId,
          messageId: event.params.messageId,
          actionRoute: "/chats",
          eventId: event.id,
        }
      );
    });
  }
);

/** Validate the fixed-size owner request before any fanout.
 * @param {Object} input Raw callable payload.
 * @return {Object} Canonical request.
 */
export function validateUrgentCall(input: Record<string, unknown>) {
  if (
    typeof input.requestId !== "string" ||
    !/^call_[a-zA-Z0-9_-]{8,80}$/.test(input.requestId) ||
    typeof input.message !== "string" ||
    !input.message.trim() ||
    input.message.length > 400 ||
    !Array.isArray(input.recipientIds) ||
    input.recipientIds.length < 1 ||
    input.recipientIds.length > 500 ||
    input.recipientIds.some(
      (id) =>
        typeof id !== "string" ||
        !id ||
        id.length > 128 ||
        id.includes("/")
    )
  ) {
    throw new HttpsError(
      "invalid-argument",
      "اختر مستلمين ونص نداء صالحًا."
    );
  }
  return {
    requestId: input.requestId,
    message: input.message.trim(),
    recipients: [...new Set(input.recipientIds as string[])],
  };
}

export const academyurgentcall = onCall(
  {region: "us-central1", timeoutSeconds: 120},
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError("unauthenticated", "سجل الدخول أولًا.");
    const db = admin.firestore();
    const [native, profile] = await Promise.all([
      admin.auth().getUser(uid),
      db.doc(`academy_users/${uid}`).get(),
    ]);
    const fixedOwner =
      native.email?.toLowerCase() === "kloklop8@gmail.com";
    if (
      !fixedOwner &&
      (!profile.exists ||
        profile.data()?.role !== "owner" ||
        profile.data()?.isBlocked === true ||
        (await academyDeviceBlocked(profile.data() ?? {})))
    ) {
      throw new HttpsError(
        "permission-denied",
        "النداء العاجل للمشرف العام فقط."
      );
    }
    const input = validateUrgentCall(request.data ?? {});
    const rootUid = (
      await admin.auth().getUserByEmail("kloklop8@gmail.com")
    ).uid;
    const profiles = await db.getAll(
      ...input.recipients.map((id) => db.doc(`academy_users/${id}`))
    );
    const candidates = await Promise.all(
      profiles.map(async (doc) => {
        const data = doc.data();
        if (
          !data ||
          !["owner", "admin", "trainer", "trainee"].includes(data.role)
        ) {
          return null;
        }
        if (
          doc.id !== rootUid &&
          (data.isBlocked === true || (await academyDeviceBlocked(data)))
        ) {
          return null;
        }
        return doc.id;
      })
    );
    const recipients = candidates.filter(
      (id): id is string => id !== null
    );
    if (!recipients.length) {
      throw new HttpsError(
        "failed-precondition",
        "لا يوجد مستلمون متاحون."
      );
    }
    const ref = db.doc(`academy_call_requests/${input.requestId}`);
    const limit = db.doc(`academy_chat_limits/${uid}`);
    const now = Timestamp.now();
    const payload = await db.runTransaction(async (tx) => {
      const existing = await tx.get(ref);
      if (existing.exists) {
        const previousRequest = existing.data();
        if (!previousRequest || previousRequest.createdBy !== uid) {
          throw new HttpsError("permission-denied", "الطلب غير متاح.");
        }
        return previousRequest;
      }
      const previous = (await tx.get(limit)).data()?.lastCallAt as
        Timestamp | undefined;
      if (previous && now.toMillis() - previous.toMillis() < 60000) {
        throw new HttpsError(
          "resource-exhausted",
          "انتظر دقيقة بين النداءات العاجلة."
        );
      }
      const data = {
        createdBy: uid,
        createdAt: now,
        recipients,
        message: input.message,
        state: "pending",
      };
      tx.create(ref, data);
      tx.set(limit, {lastCallAt: now});
      return data;
    });
    await notifyUsers(
      payload.recipients,
      "📣 نداء من المشرف العام",
      payload.message,
      {
        type: "academy_call",
        priority: "urgent",
        actionRoute: "/chats",
        eventId: input.requestId,
      }
    );
    await ref.update({state: "queued"});
    return {recipients: payload.recipients.length};
  }
);

export const academycreatedirectchat = onCall(
  {region: "us-central1"},
  async (request) => {
    const uid = request.auth?.uid;
    const peer = request.data?.peerId;
    if (!uid) throw new HttpsError("unauthenticated", "سجل الدخول أولًا.");
    if (
      typeof peer !== "string" ||
      !peer ||
      peer.length > 128 ||
      peer.includes("/") ||
      peer === uid
    ) {
      throw new HttpsError("invalid-argument", "اختر مستخدمًا آخر.");
    }
    const db = admin.firestore();
    const root = (await admin.auth().getUserByEmail("kloklop8@gmail.com"))
      .uid;
    const profiles = await db.getAll(
      db.doc(`academy_users/${uid}`),
      db.doc(`academy_users/${peer}`)
    );
    for (let i = 0; i < profiles.length; i++) {
      const profile = profiles[i];
      const data = profile.data();
      if (profile.id === root) continue;
      if (
        !data ||
        !["owner", "admin", "trainer", "trainee"].includes(data.role) ||
        data.isBlocked === true ||
        (await academyDeviceBlocked(data))
      ) {
        throw new HttpsError(
          "permission-denied",
          "أحد الحسابين غير متاح للدردشة."
        );
      }
    }
    const memberNames = Object.fromEntries(
      profiles.map((profile) => {
        const label =
          profile.data()?.displayName ||
          profile.data()?.email ||
          (profile.id === root ? "المشرف العام" : "مستخدم");
        return [profile.id, String(label)];
      })
    );
    const members = [uid, peer].sort();
    const id =
      "dm_" +
      createHash("sha256").update(JSON.stringify(members)).digest("hex");
    const ref = db.doc(`academy_chats/${id}`);
    await db.runTransaction(async (tx) => {
      const existing = await tx.get(ref);
      if (existing.exists) return;
      tx.create(ref, {
        type: "direct",
        title: "محادثة فردية",
        members,
        memberMap: Object.fromEntries(members.map((id) => [id, true])),
        memberNames,
        moderators: [],
        createdBy: uid,
        createdAt: Timestamp.now(),
        updatedAt: Timestamp.now(),
      });
    });
    return {chatId: id};
  }
);
