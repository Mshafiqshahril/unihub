// Ujian security rules. Run dari folder projek:
//   firebase emulators:exec --only firestore,storage --project demo-unihub "npm --prefix rules-tests test"
// Guna emulator tempatan sahaja: tak menyentuh data Firebase sebenar.
const { test, before, beforeEach, after } = require("node:test");
const fs = require("node:fs");
const path = require("node:path");
const {
  initializeTestEnvironment,
  assertSucceeds: ok,
  assertFails: no,
} = require("@firebase/rules-unit-testing");
const {
  doc, getDoc, getDocs, setDoc, updateDoc, deleteDoc, addDoc, collection,
  query, where, orderBy, limit, arrayUnion, arrayRemove, increment,
  deleteField, serverTimestamp, Timestamp,
} = require("firebase/firestore");
const { ref, uploadBytes, deleteObject } = require("firebase/storage");

const root = path.resolve(__dirname, "..");
const SOLD = "This item has been sold! Thank you for your interest.";
let env;

const user = (uid, extra = {}) =>
  env.authenticatedContext(uid, {
    email: `${uid}@siswa.ukm.edu.my`, email_verified: true, ...extra,
  });
const db = (uid, extra) => user(uid, extra).firestore();
const admin = () =>
  env.authenticatedContext("adm", {
    email: "admin@unihub.com", email_verified: false,
  });

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-unihub",
    firestore: { rules: fs.readFileSync(path.join(root, "firestore.rules"), "utf8") },
    storage: { rules: fs.readFileSync(path.join(root, "storage.rules"), "utf8") },
  });
});
after(() => env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (c) => {
    const d = c.firestore();
    for (const u of ["ali", "abu", "siti"]) {
      await setDoc(doc(d, "users", u), {
        uid: u, email: `${u}@siswa.ukm.edu.my`, status: "active", reportCount: 0,
      });
    }
    await setDoc(doc(d, "users/jahat"), { uid: "jahat", status: "locked", reportCount: 3 });
    await setDoc(doc(d, "chats/abu_ali"), {
      chatId: "abu_ali", participants: ["ali", "abu"], productId: "p1",
      unreadCount: { ali: 0, abu: 1 },
    });
    await setDoc(doc(d, "chats/abu_ali/messages/m1"), {
      senderId: "ali", text: "rahsia", type: "text", createdAt: Timestamp.now(),
    });
    const circle = {
      creatorId: "ali", adminIds: ["ali"], memberIds: ["ali", "abu"],
      memberCount: 2, maxMembers: 0, inviteCode: "ABC123",
      unreadCount: {}, lastReadTimestamp: {},
    };
    await setDoc(doc(d, "circles/priv"), { ...circle, isPublic: false });
    await setDoc(doc(d, "circles/pub"), { ...circle, isPublic: true });
    await setDoc(doc(d, "circles/penuh"), { ...circle, isPublic: true, maxMembers: 2 });
    await setDoc(doc(d, "circles/lama"), {
      creatorId: "ali", memberIds: ["ali", "abu"], isPublic: false,
    });
    await setDoc(doc(d, "circles/priv/messages/m1"), {
      senderId: "ali", text: "rahsia", createdAt: Timestamp.now(),
    });
    await setDoc(doc(d, "products/p1"), { sellerId: "ali", title: "Buku" });
    await setDoc(doc(d, "lost_items/l1"), { userId: "ali", status: "active" });
    await setDoc(doc(d, "activities/a1"), { userId: "ali", createdAt: Timestamp.now() });
    await setDoc(doc(d, "reports/r1"), { sellerId: "ali", reporterId: "abu", status: "pending" });
    await setDoc(doc(d, "announcements/n1"), {
      active: true, target: "poster", createdAt: Timestamp.now(),
      validUntil: Timestamp.fromMillis(Date.now() + 1e8),
    });
  });
});

// ---------- USERS ----------
test("signup sebelum email disahkan (termasuk huruf besar)", async () => {
  const d = env.authenticatedContext("baru", {
    email: "baru@siswa.ukm.edu.my", email_verified: false,
  }).firestore();
  await ok(setDoc(doc(d, "users/baru"), {
    uid: "baru", name: "Baru", email: "BARU@siswa.ukm.edu.my", photoUrl: null,
    bio: "", emailVerified: false, status: "active", reportCount: 0,
    createdAt: serverTimestamp(),
  }));
  await ok(getDoc(doc(d, "users/baru")));
  await no(getDoc(doc(d, "users/ali")));
  await no(getDocs(collection(d, "products")));
});
test("user urus profil sendiri sahaja", async () => {
  await ok(setDoc(doc(db("ali"), "users/ali"), { photoUrl: "x" }, { merge: true }));
  await ok(setDoc(doc(db("ali"), "users/ali"), { fcmTokens: arrayUnion("t") }, { merge: true }));
  await ok(updateDoc(doc(db("ali"), "users/ali"), { photoUrl: null }));
  await no(updateDoc(doc(db("ali"), "users/abu"), { name: "hack" }));
  await ok(getDocs(query(collection(db("ali"), "users"), limit(50))));
  await ok(deleteDoc(doc(db("ali"), "users/ali")));
});
test("akaun terkunci tak boleh unlock diri atau menulis", async () => {
  const d = db("jahat");
  await no(updateDoc(doc(d, "users/jahat"), { status: "active" }));
  await no(updateDoc(doc(d, "users/jahat"), { reportCount: 0 }));
  await no(deleteDoc(doc(d, "users/jahat")));
  await no(addDoc(collection(d, "products"), { sellerId: "jahat" }));
});
test("admin kunci dan buka akaun", async () => {
  const d = admin().firestore();
  await ok(getDocs(query(collection(d, "users"), where("status", "==", "locked"))));
  await ok(updateDoc(doc(d, "users/jahat"), { status: "active", lockedAt: null, lockedReason: null }));
});

// ---------- FEED / MARKET / LOST ----------
test("announcement: semua baca, admin sahaja tulis", async () => {
  await ok(getDocs(query(collection(db("abu"), "announcements"),
    where("active", "==", true), where("target", "==", "poster"),
    where("validUntil", ">", Timestamp.now()), orderBy("validUntil"))));
  await no(addDoc(collection(db("abu"), "announcements"), { title: "x" }));
  await ok(addDoc(collection(admin().firestore(), "announcements"), { title: "x" }));
  await ok(deleteDoc(doc(admin().firestore(), "announcements/n1")));
});
test("market: pemilik sahaja ubah", async () => {
  await ok(getDocs(collection(db("abu"), "products")));
  await ok(setDoc(doc(db("abu"), "products/p2"), { sellerId: "abu", title: "Pen" }));
  await no(setDoc(doc(db("abu"), "products/p3"), { sellerId: "ali", title: "Palsu" }));
  await no(updateDoc(doc(db("abu"), "products/p1"), { price: "1" }));
  await no(deleteDoc(doc(db("abu"), "products/p1")));
  await ok(updateDoc(doc(db("ali"), "products/p1"), { price: "1" }));
  await ok(deleteDoc(doc(db("ali"), "products/p1")));
});
test("lost & found dan recent feed", async () => {
  await ok(addDoc(collection(db("abu"), "lost_items"), { userId: "abu", type: "lost" }));
  await no(updateDoc(doc(db("abu"), "lost_items/l1"), { status: "resolved" }));
  await ok(updateDoc(doc(db("ali"), "lost_items/l1"), { status: "resolved" }));
  await ok(getDocs(query(collection(db("abu"), "activities"), orderBy("createdAt", "desc"), limit(20))));
  await ok(addDoc(collection(db("abu"), "activities"), { userId: "abu", type: "lost" }));
  await no(addDoc(collection(db("abu"), "activities"), { userId: "ali", type: "lost" }));
});
test("report: user hantar, admin sahaja baca", async () => {
  const r = { sellerId: "ali", reporterId: "siti", status: "pending" };
  await ok(addDoc(collection(db("siti"), "reports"), r));
  await no(addDoc(collection(db("siti"), "reports"), { ...r, reporterId: "abu" }));
  await no(addDoc(collection(db("siti"), "reports"), { ...r, sellerId: "siti" }));
  await no(getDocs(collection(db("ali"), "reports")));
  await ok(getDocs(collection(admin().firestore(), "reports")));
  await ok(updateDoc(doc(admin().firestore(), "reports/r1"), { status: "resolved" }));
});

// ---------- CHAT ----------
test("chat: orang luar tak boleh baca atau tulis", async () => {
  const d = db("siti");
  await no(getDoc(doc(d, "chats/abu_ali")));
  await no(getDocs(collection(d, "chats")));
  await no(getDocs(collection(d, "chats/abu_ali/messages")));
  await no(addDoc(collection(d, "chats/abu_ali/messages"), { senderId: "siti", text: "x" }));
  await no(addDoc(collection(d, "chats/abu_ali/messages"), { senderId: "system", type: "system", text: SOLD }));
  await no(updateDoc(doc(d, "chats/abu_ali"), { lastMessage: "x" }));
});
test("chat: ahli guna seperti biasa", async () => {
  const d = db("ali");
  await ok(getDocs(query(collection(d, "chats"), where("participants", "array-contains", "ali"))));
  await ok(getDocs(query(collection(d, "chats/abu_ali/messages"), orderBy("createdAt"))));
  await ok(getDocs(query(collection(d, "chats/abu_ali/messages"), where("type", "==", "system"), limit(1))));
  await ok(addDoc(collection(d, "chats/abu_ali/messages"), { senderId: "ali", text: "hi", type: "text" }));
  await no(addDoc(collection(d, "chats/abu_ali/messages"), { senderId: "abu", text: "palsu", type: "text" }));
  await ok(addDoc(collection(d, "chats/abu_ali/messages"), { senderId: "system", type: "system", text: SOLD }));
  await no(addDoc(collection(d, "chats/abu_ali/messages"), { senderId: "system", type: "system", text: "Hantar duit" }));
  await ok(updateDoc(doc(d, "chats/abu_ali"), { lastMessage: "hi", "unreadCount.abu": increment(1), "unreadCount.ali": 0 }));
  await no(updateDoc(doc(d, "chats/abu_ali"), { participants: ["ali", "siti"] }));
  await ok(deleteDoc(doc(d, "chats/abu_ali")));
});
test("chat baru: semak wujud, cipta, hantar mesej", async () => {
  const d = db("siti");
  await ok(getDoc(doc(d, "chats/ali_siti")));
  await ok(setDoc(doc(d, "chats/ali_siti"), { participants: ["siti", "ali"], lastSenderId: "siti" }));
  await ok(addDoc(collection(d, "chats/ali_siti/messages"), { senderId: "siti", text: "hi", type: "product_inquiry" }));
  await no(setDoc(doc(d, "chats/abu_x"), { participants: ["abu", "x"] }));
});

// ---------- CIRCLES ----------
test("room private tertutup kepada bukan ahli", async () => {
  const d = db("siti");
  await no(getDoc(doc(d, "circles/priv")));
  await no(getDocs(query(collection(d, "circles"), where("inviteCode", "==", "ABC123"), limit(1))));
  await no(getDocs(collection(d, "circles/priv/messages")));
  await no(getDocs(collection(d, "circles/pub/messages")));
  await no(updateDoc(doc(d, "circles/priv"), { memberIds: arrayUnion("siti"), memberCount: increment(1) }));
});
test("room public: cari, masuk, had ahli", async () => {
  const d = db("siti");
  const join = { memberIds: arrayUnion("siti"), memberCount: increment(1) };
  await ok(getDocs(query(collection(d, "circles"), where("isPublic", "==", true))));
  await ok(getDoc(doc(d, "circles/pub")));
  await no(updateDoc(doc(d, "circles/pub"), { memberIds: arrayUnion("siti", "jahat") }));
  await no(updateDoc(doc(d, "circles/pub"), { ...join, adminIds: arrayUnion("siti") }));
  await ok(updateDoc(doc(d, "circles/pub"), join));
  await no(updateDoc(doc(d, "circles/penuh"), join));
});
test("circle: ahli hantar mesej, baca, keluar", async () => {
  const d = db("abu");
  await ok(getDocs(query(collection(d, "circles"), where("memberIds", "array-contains", "abu"))));
  await ok(getDocs(query(collection(d, "circles/priv/messages"), orderBy("createdAt"))));
  await ok(addDoc(collection(d, "circles/priv/messages"), { senderId: "abu", text: "hi" }));
  await ok(updateDoc(doc(d, "circles/priv"), {
    lastMessage: "hi", lastMessageAt: serverTimestamp(), lastSenderId: "abu",
    "lastReadTimestamp.abu": serverTimestamp(), "unreadCount.abu": 0, "unreadCount.ali": increment(1),
  }));
  await ok(updateDoc(doc(d, "circles/lama"), { "unreadCount.abu": 0, "lastReadTimestamp.abu": serverTimestamp() }));
  await no(updateDoc(doc(d, "circles/priv"), { name: "hack" }));
  await no(updateDoc(doc(d, "circles/priv"), { adminIds: arrayUnion("abu") }));
  await no(updateDoc(doc(d, "circles/priv"), { memberIds: arrayRemove("ali"), memberCount: increment(-1) }));
  await no(deleteDoc(doc(d, "circles/priv")));
  await ok(updateDoc(doc(d, "circles/priv"), {
    memberIds: arrayRemove("abu"), memberCount: increment(-1),
    "unreadCount.abu": deleteField(), "lastReadTimestamp.abu": deleteField(),
  }));
});
test("circle: cipta, edit, lantik admin, padam", async () => {
  const d = db("ali");
  await ok(addDoc(collection(d, "circles"), {
    creatorId: "ali", adminIds: ["ali"], memberIds: ["ali", "siti"], isPublic: false, inviteCode: "XYZ789",
  }));
  await ok(updateDoc(doc(d, "circles/priv"), { name: "Baru", description: "", coverUrl: null, isPublic: true, maxMembers: 5 }));
  await ok(updateDoc(doc(d, "circles/priv"), { adminIds: arrayUnion("abu") }));
  await ok(updateDoc(doc(d, "circles/priv"), { adminIds: arrayRemove("abu") }));
  await no(updateDoc(doc(d, "circles/priv"), { creatorId: "abu" }));
  await ok(deleteDoc(doc(d, "circles/priv")));
});
test("tanpa login: semua ditolak", async () => {
  const d = env.unauthenticatedContext().firestore();
  for (const c of ["users", "products", "chats", "circles", "reports", "announcements"]) {
    await no(getDocs(collection(d, c)));
  }
  await no(getDocs(collection(db("ali"), "lain_lain")));
});

// ---------- STORAGE ----------
const put = (ctx, p, size = 10) => uploadBytes(ref(ctx.storage(), p), new Uint8Array(size));
test("storage: fail sendiri sahaja", async () => {
  await ok(put(user("ali"), "profile_images/ali.jpg"));
  await no(put(user("abu"), "profile_images/ali.jpg"));
  await no(deleteObject(ref(user("abu").storage(), "profile_images/ali.jpg")));
  await ok(put(user("ali"), "product_images/ali_123.jpg"));
  await no(put(user("abu"), "product_images/ali_124.jpg"));
  await ok(deleteObject(ref(admin().storage(), "product_images/ali_123.jpg")));
  await ok(put(user("ali"), "lost_items/ali/1.jpg"));
  await no(put(user("abu"), "lost_items/ali/2.jpg"));
  await ok(put(user("ali"), "circles/ali/1.jpg"));
  await no(put(user("ali"), "announcements/1.jpg"));
  await ok(put(admin(), "announcements/1.jpg"));
  await no(put(user("ali"), "lain/1.jpg"));
  await no(put(user("ali"), "lost_items/ali/besar.jpg", 11 * 1024 * 1024));
});
