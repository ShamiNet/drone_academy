const assert = require("node:assert/strict");
const test = require("node:test");
const {validateSubscription} = require("../lib/academy_web_push.js");

const keys = {p256dh: "A".repeat(87), auth: "B".repeat(22)};
test("validates and canonicalizes a browser push destination", () => {
  const endpoint = "https://fcm.googleapis.com/fcm/send/test-token";
  assert.deepEqual(validateSubscription({endpoint, keys}), {endpoint, keys});
  assert.throws(() => validateSubscription({endpoint, keys: {...keys, auth: ""}}));
});

test("blocks URLs outside the supported browser push services", () => {
  for (const endpoint of [
    "http://fcm.googleapis.com/fcm/send/token",
    "https://fcm.googleapis.com@localhost/fcm/send/token",
    "https://fcm.googleapis.com.evil.invalid/fcm/send/token",
    "https://fcm.googleapis.com:8443/fcm/send/token",
    "https://fcm.googleapis.com/fcm/send/token?next=https://localhost",
    "https://fcm.googleapis.com/metadata/",
    "https://127.0.0.1/fcm/send/token",
  ]) {
    assert.throws(() => validateSubscription({endpoint, keys}));
  }
});
const fs = require("node:fs");
const vm = require("node:vm");
const path = require("node:path");

test("the push worker shows a generic alert and opens only the academy inbox", async () => {
  const listeners = {};
  const alerts = [];
  const opened = [];
  const worker = {
    addEventListener: (name, callback) => { listeners[name] = callback; },
    registration: {showNotification: async (title, opts) => alerts.push({title, ...opts})},
    clients: {openWindow: async (url) => opened.push(url)},
  };
  const code = fs.readFileSync(path.join(__dirname, "../../web/academy-push-worker.js"), "utf8");
  vm.runInNewContext(code, {self: worker});
  let task;
  listeners.push({
    data: {json: () => ({id: "event_123", body: "Private body", url: "https://example.com"})},
    waitUntil: (promise) => { task = promise; },
  });
  await task;
  assert.equal(alerts.length, 1);
  assert.equal(alerts[0].tag, "academy-event_123");
  assert.equal(alerts[0].lang, "ar");
  assert.ok(!alerts[0].body.includes("Private body"));
  listeners.notificationclick({
    notification: {close() {}},
    waitUntil: (promise) => { task = promise; },
  });
  await task;
  assert.deepEqual(opened, ["/?academyInbox=1"]);
});
