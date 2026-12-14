// ============================================================
// UniHub Cloud Functions
// ------------------------------------------------------------
// notifyCircleMessage : mesej baru dalam circle (group chat)
//   circles/{circleId}/messages/{messageId}
//   -> notif kepada semua ahli circle KECUALI penghantar
//
// notifyChatMessage   : mesej peribadi (A -> B), termasuk chat
//   dari Marketplace / Lost & Found
//   chats/{chatId}/messages/{messageId}
//   -> notif kepada participant lain
//
// Token phone disimpan oleh app dalam users/{uid}.fcmTokens
//
// deleteExpiredAnnouncements : setiap jam, padam announcement /
//   poster yang validUntil dah lepas (termasuk gambar di Storage)
// ============================================================

const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { setGlobalOptions, logger } = require("firebase-functions/v2");
const { initializeApp } = require("firebase-admin/app");
const {
  getFirestore,
  FieldValue,
  Timestamp,
} = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const { getStorage } = require("firebase-admin/storage");

// MESTI sama dengan lokasi database Firestore (asia-southeast1)
const REGION = "asia-southeast1";

// maxInstances: had keselamatan supaya kos tak boleh melonjak
setGlobalOptions({ region: REGION, maxInstances: 10 });

initializeApp();

const CHANNEL_ID = "mycircle_messages"; // sama dengan app (push_notifications.dart)
const MAX_BODY = 120;

function shorten(text) {
  const t = (text || "").toString();
  return t.length > MAX_BODY ? t.slice(0, MAX_BODY - 3) + "..." : t;
}

/**
 * Hantar notif kepada senarai user (ikut fcmTokens mereka).
 * @param {string[]} uids  penerima
 * @param {{title: string, body: string, tag: string, data: Object}} msg
 * @param {string} label   untuk log
 */
async function sendToUsers(uids, msg, label) {
  const db = getFirestore();
  if (uids.length === 0) {
    logger.info(`${label}: tiada penerima`);
    return;
  }

  // 1. Kumpul token phone setiap penerima
  const userSnaps = await db.getAll(
    ...uids.map((uid) => db.collection("users").doc(uid))
  );
  const tokenOwner = new Map(); // token -> uid
  for (const snap of userSnaps) {
    if (!snap.exists) continue;
    for (const token of snap.get("fcmTokens") || []) {
      if (typeof token === "string" && token) tokenOwner.set(token, snap.id);
    }
  }
  const tokens = [...tokenOwner.keys()];
  if (tokens.length === 0) {
    logger.warn(`${label}: penerima ${uids.join(",")} tiada fcmTokens`);
    return;
  }

  const baseMessage = {
    notification: { title: msg.title, body: msg.body },
    data: msg.data,
    android: {
      priority: "high",
      collapseKey: msg.tag,
      notification: {
        channelId: CHANNEL_ID,
        tag: msg.tag, // satu notif untuk setiap chat (yang terbaru)
        icon: "ic_stat_unihub",
        color: "#0288D1",
      },
    },
  };

  // 2. Hantar (maksimum 500 token setiap kali)
  const deadTokens = [];
  for (let i = 0; i < tokens.length; i += 500) {
    const batch = tokens.slice(i, i + 500);
    const res = await getMessaging().sendEachForMulticast({
      ...baseMessage,
      tokens: batch,
    });
    res.responses.forEach((r, idx) => {
      const code = r.error?.code;
      if (r.error) logger.warn(`${label}: token gagal (${code})`);
      if (
        code === "messaging/registration-token-not-registered" ||
        code === "messaging/invalid-registration-token"
      ) {
        deadTokens.push(batch[idx]);
      }
    });
    logger.info(
      `${label}: ${res.successCount} sent, ${res.failureCount} failed`
    );
  }

  // 3. Buang token yang dah tak sah (app uninstall, dll.)
  await Promise.all(
    deadTokens.map((token) =>
      db
        .collection("users")
        .doc(tokenOwner.get(token))
        .update({ fcmTokens: FieldValue.arrayRemove(token) })
        .catch(() => {})
    )
  );
}

// ==================== CIRCLE (GROUP CHAT) ====================
exports.notifyCircleMessage = onDocumentCreated(
  "circles/{circleId}/messages/{messageId}",
  async (event) => {
    const msg = event.data?.data();
    if (!msg) return;
    const { circleId } = event.params;

    const circleSnap = await getFirestore()
      .collection("circles")
      .doc(circleId)
      .get();
    if (!circleSnap.exists) return;
    const circle = circleSnap.data();

    const recipients = (circle.memberIds || []).filter(
      (uid) => typeof uid === "string" && uid && uid !== msg.senderId
    );
    const circleName = (circle.name || "MyCircle").toString();
    const senderName = (msg.senderName || "Someone").toString();

    await sendToUsers(
      recipients,
      {
        title: circleName,
        body: `${senderName}: ${shorten(msg.text)}`,
        tag: circleId,
        data: { type: "circle_message", circleId, circleName },
      },
      `Circle ${circleId}`
    );
  }
);

// ==================== MESEJ PERIBADI (A -> B) ====================
exports.notifyChatMessage = onDocumentCreated(
  "chats/{chatId}/messages/{messageId}",
  async (event) => {
    const msg = event.data?.data();
    if (!msg) return;
    const { chatId } = event.params;

    const chatSnap = await getFirestore().collection("chats").doc(chatId).get();
    if (!chatSnap.exists) return;
    const chat = chatSnap.data();

    const senderId = (msg.senderId || "").toString();
    const recipients = (chat.participants || []).filter(
      (uid) => typeof uid === "string" && uid && uid !== senderId
    );
    const senderName = (
      msg.senderName ||
      chat.participantNames?.[senderId] ||
      "Someone"
    ).toString();

    await sendToUsers(
      recipients,
      {
        title: senderName,
        body: shorten(msg.text) || "Sent you a message",
        tag: chatId,
        data: {
          type: "private_message",
          chatId,
          senderId,
          senderName,
          senderPhoto: (chat.participantPhotos?.[senderId] || "").toString(),
          productId: (chat.productId || "").toString(),
        },
      },
      `Chat ${chatId}`
    );
  }
);

// ==================== AUTO-DELETE ANNOUNCEMENT / POSTER ====================

/**
 * Padam fail Storage dari download URL Firebase
 * (https://firebasestorage.googleapis.com/v0/b/<bucket>/o/<path>?...).
 */
async function deleteStorageFileFromUrl(url) {
  const match = /\/b\/([^/]+)\/o\/([^?]+)/.exec(url || "");
  if (!match) return;
  const bucket = match[1];
  const filePath = decodeURIComponent(match[2]);
  try {
    await getStorage().bucket(bucket).file(filePath).delete({
      ignoreNotFound: true,
    });
  } catch (e) {
    logger.warn(`Gagal padam gambar ${filePath}: ${e.message}`);
  }
}

exports.deleteExpiredAnnouncements = onSchedule(
  {
    schedule: "every 60 minutes",
    timeZone: "Asia/Kuala_Lumpur",
  },
  async () => {
    const db = getFirestore();
    const expired = await db
      .collection("announcements")
      .where("validUntil", "<=", Timestamp.now())
      .get();

    if (expired.empty) {
      logger.info("Tiada announcement/poster tamat");
      return;
    }

    for (const doc of expired.docs) {
      const data = doc.data();
      if (data.imageUrl) await deleteStorageFileFromUrl(data.imageUrl);
      await doc.ref.delete();
      logger.info(
        `Dipadam (${data.target || "?"}): "${data.title || doc.id}"`
      );
    }
    logger.info(`Jumlah dipadam: ${expired.size}`);
  }
);

// ==================== REPORT: KIRAAN & AUTO-LOCK ====================
// Dibuat di server: app tak dibenarkan ubah akaun user lain.
// Kunci bila 3 orang BERLAINAN ada report yang masih pending.
const LOCK_THRESHOLD = 3;

exports.handleReportCreated = onDocumentCreated(
  "reports/{reportId}",
  async (event) => {
    const sellerId = event.data?.data()?.sellerId;
    if (typeof sellerId !== "string" || !sellerId) return;

    const db = getFirestore();
    const sellerRef = db.collection("users").doc(sellerId);

    await db.runTransaction(async (tx) => {
      const seller = await tx.get(sellerRef);
      const reports = await tx.get(
        db.collection("reports").where("sellerId", "==", sellerId)
      );
      if (!seller.exists) return;

      const reporters = new Set(
        reports.docs
          .filter((d) => d.get("status") === "pending")
          .map((d) => d.get("reporterId"))
      );
      const update = { reportCount: reports.size };
      if (
        reporters.size >= LOCK_THRESHOLD &&
        seller.get("status") !== "locked"
      ) {
        update.status = "locked";
        update.lockedAt = FieldValue.serverTimestamp();
        update.lockedReason = "Auto-locked: 3+ reports received";
      }
      tx.update(sellerRef, update);
    });
  }
);

// ==================== MASUK CIRCLE GUNA KOD JEMPUTAN ====================
// Dibuat di server supaya room private tak perlu dibuka untuk dibaca semua.
exports.joinCircleByCode = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid || request.auth.token.email_verified !== true) {
    throw new HttpsError("unauthenticated", "Please login first");
  }
  const code = (request.data?.code ?? "").toString().trim().toUpperCase();
  if (!/^[A-Z0-9]{6}$/.test(code)) return { status: "invalid" };

  const db = getFirestore();
  return db.runTransaction(async (tx) => {
    const me = await tx.get(db.collection("users").doc(uid));
    if (me.get("status") === "locked") {
      throw new HttpsError("permission-denied", "Account is locked");
    }

    const found = await tx.get(
      db.collection("circles").where("inviteCode", "==", code).limit(1)
    );
    if (found.empty) return { status: "invalid" };

    const room = found.docs[0];
    const members = room.get("memberIds") || [];
    const max = room.get("maxMembers") || 0;
    const name = (room.get("name") || "Room").toString();

    if (members.includes(uid)) return { status: "already", name };
    if (max > 0 && members.length >= max) return { status: "full", name, max };

    tx.update(room.ref, {
      memberIds: FieldValue.arrayUnion(uid),
      memberCount: members.length + 1,
    });
    return { status: "joined", name };
  });
});
