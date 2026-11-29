/**
 * Deleting your own account (required by Google Play for apps with sign-up).
 *
 *   GET  /profile/delete         what would stop the deletion, and where the code goes
 *   POST /profile/delete/code    sends a 6-digit confirmation code (email, or SMS)
 *   POST /profile/delete         { code } deletes the account
 *
 * The account row is anonymised instead of removed, because finished trades,
 * reviews, messages and the wallet ledger of OTHER people point at it and
 * financial records must be kept. Everything personal is erased: name,
 * email, phone, photo, address, bio, social sign-in links, verification
 * documents, notifications, chatbot history, farm notebooks and harvests.
 * Listings, machines and vehicles are taken down and every session ends.
 */
const bcrypt = require("bcryptjs");
const crypto = require("crypto");
const db = require("../config/db");
const v = require("../utils/validator");
const ApiError = require("../utils/ApiError");
const { send } = require("../utils/response");
const { BCRYPT_ROUNDS } = require("../utils/password");
const { withTransaction } = require("../services/transaction");
const { removePublicFile } = require("../services/storageService");
const { logActivity } = require("../services/activityService");
const twoFactor = require("../services/twoFactorService");

const PURPOSE = "delete_account";
const DELETED_REASON = "account_deleted";

const schemas = { confirm: { code: v.string().required().max(6) } };

/** Reasons the account cannot be deleted yet (money or open deals). */
async function findBlockers(user, conn = db) {
  const id = user.id;
  const blockers = [];
  if (user.role === "admin") {
    blockers.push({ key: "admin", bn: "অ্যাডমিন অ্যাকাউন্ট এখান থেকে মোছা যায় না।", en: "Admin accounts cannot be deleted here." });
    return blockers;
  }

  const [[wallet]] = await conn.query("SELECT available, escrow, pending_withdrawal FROM wallets WHERE user_id = ?", [id]);
  if (wallet && Number(wallet.available) > 0) {
    blockers.push({ key: "balance", bn: `ওয়ালেটে ৳${wallet.available} আছে। আগে টাকা তুলে নিন।`, en: `Your wallet has ৳${wallet.available}. Withdraw it first.` });
  }
  if (wallet && Number(wallet.escrow) > 0) {
    blockers.push({ key: "escrow", bn: "সেফ ট্রেডে টাকা আটকে আছে। ট্রেড শেষ হওয়া পর্যন্ত অপেক্ষা করুন।", en: "Money is held in a Safe Trade. Wait until the trade is finished." });
  }
  if (wallet && Number(wallet.pending_withdrawal) > 0) {
    blockers.push({ key: "withdrawal", bn: "টাকা তোলার অনুরোধ এখনো বাকি আছে।", en: "A withdrawal is still being paid out." });
  }

  const [[counts]] = await conn.query(
    `SELECT
       (SELECT COUNT(*) FROM wallet_deposits WHERE user_id = ? AND status = 'pending') AS deposits,
       (SELECT COUNT(*) FROM trade_records WHERE (buyer_id = ? OR farmer_id = ?)
          AND status IN ('payment_pending','payment_confirmed','delivery_pending','disputed')) AS trades,
       (SELECT COUNT(*) FROM bookings WHERE (requester_id = ? OR provider_id = ?)
          AND status IN ('pending','accepted','in_progress')) AS bookings`,
    [id, id, id, id, id]
  );
  if (Number(counts.deposits)) {
    blockers.push({ key: "deposit", bn: "ব্যালেন্স যোগের অনুরোধ এখনো যাচাই হয়নি।", en: "A balance top-up is still waiting for approval." });
  }
  if (Number(counts.trades)) {
    blockers.push({ key: "trades", bn: `${counts.trades}টি ট্রেড এখনো চলছে। শেষ বা বাতিল করুন।`, en: `${counts.trades} trade(s) are still open. Finish or cancel them.` });
  }
  if (Number(counts.bookings)) {
    blockers.push({ key: "bookings", bn: `${counts.bookings}টি বুকিং এখনো চলছে। শেষ বা বাতিল করুন।`, en: `${counts.bookings} booking(s) are still open. Finish or cancel them.` });
  }
  return blockers;
}

function blockedError(blockers) {
  return ApiError.badRequest(
    `অ্যাকাউন্ট এখন মোছা যাবে না: ${blockers.map((b) => b.bn).join(" ")}`,
    `The account cannot be deleted yet: ${blockers.map((b) => b.en).join(" ")}`
  );
}

async function status(req, res) {
  const blockers = await findBlockers(req.user);
  const settings = await twoFactor.getSettings(req.user.id);
  let channel = null;
  try { channel = twoFactor.pickChannel(settings); } catch { channel = null; }
  send(req, res, { data: { can_delete: blockers.length === 0, blockers, code_destination: channel } });
}

async function sendCode(req, res) {
  const blockers = await findBlockers(req.user);
  if (blockers.length) throw blockedError(blockers);
  const channel = await twoFactor.sendCode(req.user.id, PURPOSE);
  send(req, res, {
    message: [`যাচাই কোড পাঠানো হয়েছে: ${channel.destination}`, `Confirmation code sent to ${channel.destination}`],
    data: channel
  });
}

async function confirm(req, res) {
  const userId = req.user.id;
  await twoFactor.verifyCode(userId, PURPOSE, req.body.code);

  const randomHash = await bcrypt.hash(crypto.randomBytes(32).toString("hex"), BCRYPT_ROUNDS);
  const oldPhoto = await withTransaction(async (conn) => {
    const [[user]] = await conn.query("SELECT id, role, profile_photo FROM users WHERE id = ? FOR UPDATE", [userId]);
    // Checked again inside the transaction, so nothing can start in between.
    const blockers = await findBlockers(user, conn);
    if (blockers.length) throw blockedError(blockers);

    // Take everything public down.
    await conn.query("UPDATE crop_listings SET status = 'removed' WHERE farmer_id = ? AND status IN ('active','reserved','expired')", [userId]);
    await conn.query("UPDATE machinery SET status = 'removed', is_available = 0 WHERE owner_id = ?", [userId]);
    await conn.query("UPDATE transport_vehicles SET status = 'removed', is_available = 0 WHERE owner_id = ?", [userId]);
    await conn.query("UPDATE purchase_offers SET status = 'withdrawn' WHERE buyer_id = ? AND status = 'pending'", [userId]);
    await conn.query("UPDATE purchase_offers SET status = 'rejected' WHERE farmer_id = ? AND status = 'pending'", [userId]);

    // Erase personal data that nobody else depends on.
    await conn.query("DELETE FROM labour_profiles WHERE user_id = ?", [userId]);
    await conn.query("DELETE FROM provider_service_areas WHERE user_id = ?", [userId]);
    await conn.query("DELETE FROM user_verifications WHERE user_id = ?", [userId]);
    await conn.query("DELETE FROM notifications WHERE user_id = ?", [userId]);
    await conn.query("DELETE FROM chatbot_conversations WHERE user_id = ?", [userId]);
    await conn.query(
      "DELETE e FROM expenses e JOIN expense_notebooks n ON n.id = e.notebook_id WHERE n.farmer_id = ?",
      [userId]
    );
    await conn.query("DELETE FROM expense_notebooks WHERE farmer_id = ?", [userId]);
    await conn.query("DELETE FROM harvests WHERE farmer_id = ?", [userId]);
    await conn.query("DELETE FROM trusted_devices WHERE user_id = ?", [userId]);
    await conn.query("DELETE FROM device_tokens WHERE user_id = ?", [userId]);
    await conn.query("DELETE FROM auth_codes WHERE user_id = ?", [userId]);
    await conn.query("DELETE FROM user_sessions WHERE user_id = ?", [userId]);

    // Anonymise the account itself. A placeholder email keeps the
    // "email or phone" rule; .invalid addresses can never receive mail.
    await conn.query(
      `UPDATE users SET name = 'মুছে ফেলা অ্যাকাউন্ট', email = ?, phone = NULL, password_hash = ?,
              profile_photo = NULL, district_id = NULL, upazila = NULL, address = NULL, bio = NULL,
              google_id = NULL, apple_id = NULL, two_factor_enabled = 0,
              is_blocked = 1, blocked_reason = ?, blocked_at = NOW()
       WHERE id = ?`,
      [`deleted-${userId}@deleted.invalid`, randomHash, DELETED_REASON, userId]
    );
    return user.profile_photo;
  });

  await removePublicFile(oldPhoto).catch((error) => console.error("Could not remove photo:", error.message));
  await logActivity(req, "user.delete_account", "user", userId);
  send(req, res, { message: ["আপনার অ্যাকাউন্ট মুছে ফেলা হয়েছে।", "Your account has been deleted."] });
}

module.exports = { schemas, status, sendCode, confirm, findBlockers, DELETED_REASON };
