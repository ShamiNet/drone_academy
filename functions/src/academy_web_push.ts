import {chatNoticeMembers, urgentNoticeExpired} from "./notifications.js";
import {taskNoticeAllowed} from "./task_notification_guard.js";
import {createHash} from "node:crypto";
import * as admin from "firebase-admin";
import {Timestamp} from "firebase-admin/firestore";
import {defineSecret} from "firebase-functions/params";
import {onDocumentCreated} from "firebase-functions/v2/firestore";
import {HttpsError, onCall} from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";
import * as webPush from "web-push";

const vapid = defineSecret("ACADEMY_WEB_PUSH_VAPID");
const origin = "https://sh-da.web.app";
const collection = "academy_web_push";
const ownerEmail = "kloklop8@gmail.com";
const allowedHosts = new Set([
  "fcm.googleapis.com",
  "updates.push.services.mozilla.com",
  "web.push.apple.com",
]);

/** Validate a browser-provided subscription before making network requests.
 * @param {unknown} value Browser subscription.
 * @return {webPush.PushSubscription} Canonical subscription.
 */
export function validateSubscription(
  value: unknown
): webPush.PushSubscription {
  const item = value as Partial<webPush.PushSubscription> | null;
  const endpoint = item?.endpoint;
  const keys = item?.keys;
  const p256dh = keys?.p256dh;
  const auth = keys?.auth;
  if (
    typeof endpoint !== "string" ||
    endpoint.length > 2048 ||
    typeof p256dh !== "string" ||
    !/^[\w-]{87}$/.test(p256dh) ||
    typeof auth !== "string" ||
    !/^[\w-]{22}$/.test(auth)
  ) {
    throw new HttpsError("invalid-argument", "Invalid push subscription.");
  }
  let url: URL;
  try {
    url = new URL(endpoint);
  } catch {
    throw new HttpsError("invalid-argument", "Invalid push endpoint.");
  }
  if (
    url.protocol !== "https:" ||
    url.port ||
    url.username ||
    url.password ||
    url.search ||
    url.hash ||
    !allowedHosts.has(url.hostname) ||
    url.pathname.length < 5 ||
    (url.hostname === "fcm.googleapis.com" &&
      !url.pathname.startsWith("/fcm/send/"))
  ) {
    throw new HttpsError("invalid-argument", "Unsupported push endpoint.");
  }
  return {endpoint: url.href, keys: {p256dh, auth}};
}

/** Verify account and the specific browser installation.
 * @param {string} uid Account ID.
 * @param {string} deviceId Scoped browser identifier.
 * @return {Promise<boolean>} Whether push is allowed.
 */
async function canReceive(
  uid: string,
  deviceId: string
): Promise<boolean> {
  const db = admin.firestore();
  const profile = await db.collection("academy_users").doc(uid).get();
  if (!profile.exists) return false;
  const user = await admin.auth().getUser(uid);
  if (user.disabled) return false;
  if (user.email?.trim().toLowerCase() === ownerEmail) return true;
  if (profile.data()?.isBlocked === true) return false;
  return !(await db.collection("blocked_devices").doc(deviceId).get())
    .exists;
}

/** Send generic notification metadata without exposing inbox content.
 * @param {webPush.PushSubscription} subscription Destination.
 * @param {string} id Notification identifier.
 * @param {boolean} urgent Summons notification.
 */
async function send(
  subscription: webPush.PushSubscription,
  id: string,
  urgent = false
) {
  const vapidDetails = JSON.parse(vapid.value()) as NonNullable<
    webPush.RequestOptions["vapidDetails"]
  >;
  await webPush.sendNotification(
    subscription,
    JSON.stringify({id, urgent}),
    {
      TTL: urgent ? 120 : 300,
      timeout: 10000,
      vapidDetails,
    }
  );
}

export const academywebpush = onCall(
  {cors: [origin], secrets: [vapid]},
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError("unauthenticated", "Sign in first.");
    const action = request.data?.action;
    if (!["enable", "disable", "test"].includes(action)) {
      throw new HttpsError("invalid-argument", "Invalid action.");
    }
    const subscription = validateSubscription(request.data?.subscription);
    const id = createHash("sha256")
      .update(subscription.endpoint)
      .digest("hex");
    const db = admin.firestore();
    const ref = db.collection(collection).doc(id);
    if (action === "disable") {
      await db.runTransaction(async (tx) => {
        if ((await tx.get(ref)).data()?.uid === uid) tx.delete(ref);
      });
      return {ok: true};
    }
    const deviceId = request.data?.deviceId;
    if (
      typeof deviceId !== "string" ||
      !/^academy_web_[a-f0-9]{64}$/.test(deviceId) ||
      !(await canReceive(uid, deviceId))
    ) {
      throw new HttpsError(
        "permission-denied",
        "Academy access required."
      );
    }
    if (action === "enable") {
      await db.runTransaction(async (tx) => {
        const existing = (await tx.get(ref)).data();
        tx.set(ref, {
          uid,
          deviceId,
          subscription,
          updatedAt: Timestamp.now(),
          ...(existing?.lastTestAt ?
            {lastTestAt: existing.lastTestAt} :
            {}),
        });
      });
      return {ok: true};
    }
    await db.runTransaction(async (tx) => {
      const existing = (await tx.get(ref)).data();
      if (existing?.uid !== uid || existing?.deviceId !== deviceId) {
        throw new HttpsError(
          "permission-denied",
          "Enable notifications first."
        );
      }
      if (Date.now() - (existing.lastTestAt?.toMillis() ?? 0) < 60000) {
        throw new HttpsError(
          "resource-exhausted",
          "Try again in a minute."
        );
      }
      tx.update(ref, {lastTestAt: Timestamp.now()});
    });
    try {
      await send(subscription, "test-" + Date.now());
    } catch (error) {
      logger.warn("Academy web push test failed", {
        status: (error as {statusCode?: number}).statusCode,
      });
      throw new HttpsError("unavailable", "Push delivery is unavailable.");
    }
    return {ok: true};
  }
);

export const onacademywebnotificationcreated = onDocumentCreated(
  {document: "user_notifications/{id}", secrets: [vapid]},
  async (event) => {
    const notification = event.data?.data();
    if (
      notification?.source !== "drone-academy" ||
      typeof notification.uid !== "string" ||
      !notification.uid
    ) {
      return;
    }
    const db = admin.firestore();
    if (urgentNoticeExpired(notification)) return;
    if (
      !(await taskNoticeAllowed(notification.data ?? {}, async (path) =>
        (await db.doc(path).get()).data()
      ))
    ) {
      return;
    }
    const chatMembers = await chatNoticeMembers(
      notification.data ?? {},
      async (path) => (await db.doc(path).get()).data()
    );
    if (chatMembers !== null && !chatMembers.includes(notification.uid)) {
      return;
    }
    const subscriptions = await db
      .collection(collection)
      .where("uid", "==", notification.uid)
      .limit(50)
      .get();
    await Promise.all(
      subscriptions.docs.map(async (doc) => {
        const data = doc.data();
        if (
          typeof data.deviceId !== "string" ||
          !/^academy_web_[a-f0-9]{64}$/.test(data.deviceId) ||
          !(await canReceive(notification.uid, data.deviceId))
        ) {
          return;
        }
        try {
          await send(
            validateSubscription(data.subscription),
            event.params.id,
            notification.data?.type === "academy_call"
          );
        } catch (error) {
          const status = (error as {statusCode?: number}).statusCode;
          if (status === 404 || status === 410) {
            await db.runTransaction(async (tx) => {
              const current = (await tx.get(doc.ref)).data();
              if (current?.updatedAt?.isEqual(data.updatedAt)) {
                tx.delete(doc.ref);
              }
            });
          } else {
            logger.warn("Academy web push delivery failed", {status});
          }
        }
      })
    );
  }
);
