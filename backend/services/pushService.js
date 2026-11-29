/**
 * Phone push notifications with Firebase Cloud Messaging (FCM).
 *
 * The Android app registers its Firebase Installation ID, FID
 * (POST /notifications/devices; stored in device_tokens.token).
 * Every in-app notification (notificationService.notify) is then also sent
 * to the user's phones, so it shows in the notification bar even when the
 * app is closed. Tokens that Google reports as dead are removed.
 *
 * Set FIREBASE_SERVICE_ACCOUNT (the service-account JSON from Firebase
 * Console -> Project settings -> Service accounts, as one line or base64).
 * Without it, push is off and nothing else changes.
 */
const db = require("../config/db");
const { config } = require("../config/env");

const BATCH = 500; // FCM multicast limit
const DEAD_TOKEN_CODES = new Set([
  "messaging/installation-id-not-registered", // FID of an uninstalled/reset app
  "messaging/registration-token-not-registered",
  "messaging/invalid-registration-token",
  "messaging/invalid-argument"
]);

let messaging = null;
let initError = null;

function isConfigured() {
  return Boolean(config.firebase.serviceAccount);
}

/** Firebase Admin is loaded only when push is configured. */
function getMessaging() {
  if (messaging || initError || !isConfigured()) return messaging;
  try {
    const raw = config.firebase.serviceAccount;
    const json = JSON.parse(raw.startsWith("{") ? raw : Buffer.from(raw, "base64").toString("utf8"));
    // firebase-admin v12+ modular API (the old admin.credential/admin.messaging() is gone in v14).
    const { initializeApp, getApps, cert } = require("firebase-admin/app");
    const { getMessaging: messagingFor } = require("firebase-admin/messaging");
    const app = getApps()[0] || initializeApp({ credential: cert(json) });
    messaging = messagingFor(app);
  } catch (error) {
    initError = error;
    console.error("[push] FIREBASE_SERVICE_ACCOUNT is not valid:", error.message);
  }
  return messaging;
}

/** Saves (or moves) a phone's token for this user. */
async function registerDevice(userId, token, platform = "android") {
  await db.query(
    `INSERT INTO device_tokens (user_id, token, platform, last_seen_at) VALUES (?, ?, ?, NOW())
     ON DUPLICATE KEY UPDATE user_id = VALUES(user_id), platform = VALUES(platform), last_seen_at = NOW()`,
    [userId, token, platform]
  );
}

async function unregisterDevice(userId, token) {
  await db.query("DELETE FROM device_tokens WHERE user_id = ? AND token = ?", [userId, token]);
}

/**
 * Sends one message to many tokens; removes tokens that no longer work.
 * @param {string[]} tokens
 * @param {{ title: string, body?: string, link?: string, type?: string }} message
 */
async function sendToTokens(tokens, { title, body, link, type }) {
  const fcm = getMessaging();
  if (!fcm || !tokens.length) return 0;
  let sent = 0;
  for (let i = 0; i < tokens.length; i += BATCH) {
    const batch = tokens.slice(i, i + BATCH);
    const result = await fcm.sendEachForMulticast({
      fids: batch,
      notification: { title: String(title).slice(0, 200), body: body ? String(body).slice(0, 500) : undefined },
      data: { link: link || "", type: type || "" },
      android: {
        priority: "high",
        notification: { channelId: "krishi_roth_alerts", sound: "default", icon: "ic_stat_notify", color: "#078d49" }
      }
    });
    sent += result.successCount;
    const dead = result.responses
      .map((r, j) => (!r.success && DEAD_TOKEN_CODES.has(r.error?.code) ? batch[j] : null))
      .filter(Boolean);
    if (dead.length) await db.query("DELETE FROM device_tokens WHERE token IN (?)", [dead]);
  }
  return sent;
}

/** Pushes one saved notification row to all of its user's phones. */
async function pushNotification(notificationId) {
  if (!isConfigured()) return 0;
  const [[n]] = await db.query("SELECT user_id, type, title, body, link FROM notifications WHERE id = ?", [notificationId]);
  if (!n) return 0;
  const [rows] = await db.query("SELECT token FROM device_tokens WHERE user_id = ?", [n.user_id]);
  return sendToTokens(rows.map((r) => r.token), n);
}

/** Pushes an admin announcement to everyone who received it. */
async function pushAnnouncementToPhones(announcementId) {
  if (!isConfigured()) return 0;
  const [[n]] = await db.query(
    "SELECT type, title, body, link FROM notifications WHERE announcement_id = ? LIMIT 1",
    [announcementId]
  );
  if (!n) return 0;
  const [rows] = await db.query(
    `SELECT DISTINCT d.token FROM device_tokens d
     JOIN notifications n ON n.user_id = d.user_id AND n.announcement_id = ?`,
    [announcementId]
  );
  return sendToTokens(rows.map((r) => r.token), n);
}

module.exports = { isConfigured, registerDevice, unregisterDevice, pushNotification, pushAnnouncementToPhones, sendToTokens };
