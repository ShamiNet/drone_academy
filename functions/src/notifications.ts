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
    Array.from(new Set(uids.filter((id) => typeof id === "string" && !!id)))
  )) {
    const profiles = await db.getAll(
      ...group.map((id) => db.collection("academy_users").doc(id))
    );
    await db.runTransaction(async (tx) => {
      const refs = profiles
        .filter(
          (p) => p.exists && (p.data()?.isBlocked !== true || p.id === root)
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
    if (!snapshot || !request || request.source !== "drone-academy") return;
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
    const ref = admin
      .firestore()
      .collection("academy_users")
      .doc(notification.uid);
    const profile = await ref.get();
    if (
      !profile.exists ||
      (profile.data()?.isBlocked === true && profile.id !== (await rootUid()))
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
          notification: {
            channelId: urgent ? URGENT_CHANNEL : DEFAULT_CHANNEL,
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
