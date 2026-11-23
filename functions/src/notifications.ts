import {taskNoticeAllowed} from "./task_notification_guard.js";
import {academyDeviceBlocked} from "./device_access.js";
import * as admin from "firebase-admin";
import {Timestamp, FieldValue} from "firebase-admin/firestore";
import {onDocumentCreated} from "firebase-functions/v2/firestore";
import {createHash} from "node:crypto";

/**
 * Limits payload text by UTF-8 bytes without splitting Unicode code points.
 * @param {string} value Text.
 * @param {number} limit Byte budget.
 * @return {string} Safe display text.
 */
export function pushText(value: string, limit: number): string {
  let result = "";
  let bytes = 0;
  for (const character of value) {
    bytes += Buffer.byteLength(character, "utf8");
    if (bytes > limit) break;
    result += character;
  }
  return result;
}

/** Whether a summons is too old to alert a device.
 * @param {Object} notification Stored notification.
 * @param {number} now Current milliseconds.
 * @return {boolean} Expired summons.
 */
export function urgentNoticeExpired(
  notification: Record<string, unknown>,
  now = Date.now()
): boolean {
  const data = notification.data as Record<string, unknown> | undefined;
  const stamp = notification.createdAt as Timestamp | undefined;
  return (
    data?.type === "academy_call" &&
    typeof stamp?.toMillis === "function" &&
    now - stamp.toMillis() > 120000
  );
}

export const CALL_CHANNEL = "academy_summon_v1";
export const DEFAULT_CHANNEL = "high_importance_channel_v2";
export const URGENT_CHANNEL = "urgent_tactical_channel_v4";
/**
 * Partitions recipients below Firestore write limits.
 * @param {Array} items Recipients.
 * @param {number} size Maximum batch size.
 * @return {Array} Ordered groups.
 */
export function chunks<T>(items: T[], size = 400): T[][] {
  const result: T[][] = [];
  for (let i = 0; i < items.length; i += size) {
    result.push(items.slice(i, i + size));
  }
  return result;
}
/**
 * Produces an unambiguous retry-safe inbox key.
 * @param {string} eventId Source event.
 * @param {string} uid Recipient.
 * @return {string} Inbox key.
 */
export function notificationId(eventId: string, uid: string): string {
  return createHash("sha256")
    .update(JSON.stringify([eventId, uid]))
    .digest("hex");
}
/**
 * Resolves an audience within protected academy memberships only.
 * @param {Array} users Academy memberships.
 * @param {Object} request Audience selection.
 * @param {string} rootUid Native owner identity.
 * @return {string[]} Recipient identities.
 */
export function broadcastTargets(
  users: Array<{id: string; data: Record<string, unknown>}>,
  request: Record<string, unknown>,
  rootUid: string
): string[] {
  return users
    .filter(({id, data}) => {
      if (data.isBlocked === true && id !== rootUid) return false;
      if (
        !["owner", "admin", "trainer", "trainee"].includes(
          String(data.role)
        ) &&
        id !== rootUid
      ) {
        return false;
      }
      switch (request.targetType) {
      case "all":
        return true;
      case "role":
        return data.role === request.targetValue;
      case "affiliation":
        return data.affiliation === request.targetValue;
      case "users":
        return (
          Array.isArray(request.targetValue) &&
            request.targetValue.includes(id)
        );
      default:
        return false;
      }
    })
    .map(({id}) => id);
}
/** Resolve current chat members for retry-safe delivery.
 * @param {Object} data Notification metadata.
 * @param {Function} load Current document loader.
 * @return {Promise<string[]|null>} Allowed members, or null for other types.
 */
export async function chatNoticeMembers(
  data: Record<string, unknown>,
  load: (path: string) => Promise<Record<string, unknown> | undefined>
): Promise<string[] | null> {
  if (data.type !== "academy_chat") return null;
  if (
    typeof data.chatId !== "string" ||
    !data.chatId ||
    data.chatId.includes("/")
  ) {
    return [];
  }
  const chat = await load(`academy_chats/${data.chatId}`);
  if (typeof data.messageId === "string") {
    if (!data.messageId || data.messageId.includes("/")) return [];
    const message = await load(
      `academy_chats/${data.chatId}/messages/${data.messageId}`
    );
    if (!message || message.kind === "deleted") return [];
  }
  return Array.isArray(chat?.members) ?
    chat.members.filter((id): id is string => typeof id === "string") :
    [];
}

/** @return {Promise<string>} Native owner identity. */
async function rootUid(): Promise<string> {
  return (await admin.auth().getUserByEmail("kloklop8@gmail.com")).uid;
}

/**
 * Writes a stable inbox entry once; push delivery is handled independently.
 * @param {string[]} uids Requested academy recipients.
 * @param {string} title Display title.
 * @param {string} body Display body.
 * @param {Object} data Metadata including source event identity.
 */
export async function notifyUsers(
  uids: string[],
  title: string,
  body: string,
  data: Record<string, string> = {}
): Promise<void> {
  const db = admin.firestore();
  const root = await rootUid();
  const eventId = data.eventId;
  if (!eventId) throw new Error("Notification event ID is required");
  const metadata = {...data};
  delete metadata.eventId;
  for (const group of chunks(
    Array.from(
      new Set(uids.filter((id) => typeof id === "string" && !!id && id.length <= 128 && !id.includes("/")))
    )
  )) {
    const profiles = await db.getAll(
      ...group.map((id) => db.collection("academy_users").doc(id))
    );
    await db.runTransaction(async (tx) => {
      if (
        !(await taskNoticeAllowed(metadata, async (path) =>
          (await tx.get(db.doc(path))).data()
        ))
      ) {
        return;
      }
      const chatMembers = await chatNoticeMembers(metadata, async (path) =>
        (await tx.get(db.doc(path))).data()
      );
      const refs = profiles
        .filter(
          (p) =>
            p.exists &&
            (p.data()?.isBlocked !== true || p.id === root) &&
            (chatMembers === null || chatMembers.includes(p.id))
        )
        .map((p) => ({
          uid: p.id,
          ref: db
            .collection("user_notifications")
            .doc(notificationId(eventId, p.id)),
        }));
      if (!refs.length) return;
      const existing = await tx.getAll(...refs.map((r) => r.ref));
      refs.forEach((r, i) => {
        if (!existing[i].exists) {
          tx.create(r.ref, {
            uid: r.uid,
            title,
            body,
            data: metadata,
            isRead: false,
            createdAt: Timestamp.now(),
            source: "drone-academy",
          });
        }
      });
    });
  }
}

export const onacademybroadcastcreated = onDocumentCreated(
  {document: "notifications/{id}", retry: true},
  async (event) => {
    const snapshot = event.data;
    const request = snapshot?.data();
    if (!snapshot || !request || request.source !== "drone-academy") {
      return;
    }
    if (
      typeof request.title !== "string" ||
      !request.title.trim() ||
      typeof request.body !== "string" ||
      !request.body.trim()
    ) {
      return;
    }
    const db = admin.firestore();
    const users = await db.collection("academy_users").get();
    const ids = broadcastTargets(
      users.docs.map((d) => ({id: d.id, data: d.data()})),
      request,
      await rootUid()
    );
    await notifyUsers(
      ids,
      request.title.slice(0, 200),
      request.body.slice(0, 4000),
      {
        type: "broadcast",
        priority: request.priority === "urgent" ? "urgent" : "high",
        actionRoute:
          typeof request.actionRoute === "string" ?
            request.actionRoute :
            "/notifications",
        eventId: event.id,
      }
    );
    await snapshot.ref.update({
      deliveryStatus: "queued",
      targetedUsers: ids.length,
    });
  }
);

export const onacademynotificationcreated = onDocumentCreated(
  {document: "user_notifications/{id}", retry: true},
  async (event) => {
    const snapshot = event.data;
    const notification = snapshot?.data();
    if (
      !snapshot ||
      !notification ||
      notification.source !== "drone-academy"
    ) {
      return;
    }
    if (
      !(await taskNoticeAllowed(notification.data ?? {}, async (path) =>
        (await admin.firestore().doc(path).get()).data()
      ))
    ) {
      return;
    }
    if (urgentNoticeExpired(notification)) {
      await snapshot.ref.update({pushStatus: "expired"});
      return;
    }
    const chatMembers = await chatNoticeMembers(
      notification.data ?? {},
      async (path) => (await admin.firestore().doc(path).get()).data()
    );
    if (chatMembers !== null && !chatMembers.includes(notification.uid)) {
      return;
    }
    const ref = admin
      .firestore()
      .collection("academy_users")
      .doc(notification.uid);
    const profile = await ref.get();
    if (
      !profile.exists ||
      (profile.data()?.isBlocked === true &&
        profile.id !== (await rootUid()))
    ) {
      return;
    }
    if (
      (await academyDeviceBlocked(profile.data() ?? {})) &&
      profile.id !== (await rootUid())
    ) {
      return;
    }
    const token = profile.data()?.fcmToken;
    if (typeof token !== "string" || !token) return;
    const data: Record<string, string> = {};
    for (const [key, value] of Object.entries(notification.data ?? {})) {
      if (typeof value === "string") data[key] = value;
    }
    if (
      ![
        "/notifications",
        "/my_tasks",
        "/chats",
        "/manage_tasks",
        "/terminology",
        "/daily-schedule",
      ].includes(data.actionRoute)
    ) {
      data.actionRoute = "/notifications";
    }
    data.notificationId = event.params.id;
    data.recipientUid = notification.uid;
    const urgent = data.priority === "urgent";
    try {
      const messageId = await admin.messaging().send({
        token,
        notification: {
          title: pushText(String(notification.title ?? ""), 200),
          body: pushText(String(notification.body ?? ""), 1800),
        },
        data,
        android: {
          priority: "high",
          ...(data.type === "academy_call" ? {ttl: 120000} : {}),
          notification: {
            channelId:
              data.type === "academy_call" ?
                CALL_CHANNEL :
                urgent ?
                  URGENT_CHANNEL :
                  DEFAULT_CHANNEL,
            sound: urgent ? "tactical_alarm" : "default",
            tag: event.params.id,
          },
        },
      });
      await snapshot.ref.update({
        pushStatus: "accepted",
        pushAcceptedAt: Timestamp.now(),
        pushMessageId: messageId,
      });
    } catch (error) {
      const code = (error as {code?: string}).code;
      if (
        code === "messaging/registration-token-not-registered" ||
        code === "messaging/invalid-registration-token"
      ) {
        await admin.firestore().runTransaction(async (tx) => {
          const current = await tx.get(ref);
          if (current.data()?.fcmToken === token) {
            tx.update(ref, {fcmToken: FieldValue.delete()});
          }
        });
        await snapshot.ref.update({pushStatus: "invalid-token"});
        return;
      }
      if (code === "messaging/invalid-argument") {
        await snapshot.ref.update({pushStatus: "invalid-payload"});
        return;
      }
      throw error;
    }
  }
);
