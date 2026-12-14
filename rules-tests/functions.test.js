// Ujian Cloud Functions handleReportCreated & joinCircleByCode. Run:
//   firebase emulators:exec --only functions,firestore --project demo-unihub "npm --prefix rules-tests run test:functions"
const { test, before, after } = require("node:test");
const assert = require("node:assert");
const { initializeTestEnvironment } = require("@firebase/rules-unit-testing");
const { doc, getDoc, setDoc, addDoc, collection, Timestamp } = require("firebase/firestore");

const PROJECT = "demo-unihub";
const URL = `http://127.0.0.1:5001/${PROJECT}/asia-southeast1/joinCircleByCode`;
let env;
const raw = (fn) => env.withSecurityRulesDisabled((c) => fn(c.firestore()));
const read = async (p) => {
  let d;
  await raw(async (f) => { d = (await getDoc(doc(f, p))).data(); });
  return d;
};

// Token tanpa tandatangan: cuma diterima oleh emulator
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString("base64url");
const token = (uid, verified = true) => {
  const now = Math.floor(Date.now() / 1000);
  return `${b64({ alg: "none", typ: "JWT" })}.${b64({
    sub: uid, user_id: uid, uid, email: `${uid}@x.my`, email_verified: verified,
    aud: PROJECT, iss: `https://securetoken.google.com/${PROJECT}`,
    iat: now, exp: now + 3600, auth_time: now,
    firebase: { sign_in_provider: "password", identities: {} },
  })}.`;
};
const join = async (code, uid, verified) => {
  const res = await fetch(URL, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      ...(uid ? { Authorization: `Bearer ${token(uid, verified)}` } : {}),
    },
    body: JSON.stringify({ data: { code } }),
  });
  return res.json();
};

before(async () => {
  env = await initializeTestEnvironment({ projectId: PROJECT });
  await env.clearFirestore();
  await raw(async (f) => {
    await setDoc(doc(f, "users/seller"), { status: "active", reportCount: 0 });
    await setDoc(doc(f, "users/siti"), { status: "active" });
    await setDoc(doc(f, "users/jahat"), { status: "locked" });
    await setDoc(doc(f, "circles/a"), {
      name: "Room A", inviteCode: "ABC123", isPublic: false,
      memberIds: ["ali"], memberCount: 1, maxMembers: 2,
    });
  });
});
after(() => env.cleanup());

const report = (reporterId) =>
  raw((f) => addDoc(collection(f, "reports"), {
    sellerId: "seller", reporterId, status: "pending", createdAt: Timestamp.now(),
  }));
const waitFor = async (check) => {
  for (let i = 0; i < 60; i++) {
    const s = await read("users/seller");
    if (check(s)) return s;
    await new Promise((r) => setTimeout(r, 500));
  }
  assert.fail(`timeout: ${JSON.stringify(await read("users/seller"))}`);
};

test("report: orang sama 3 kali tak kunci, 3 orang berlainan kunci", async () => {
  for (let i = 0; i < 3; i++) await report("ali");
  assert.equal((await waitFor((s) => s.reportCount === 3)).status, "active");
  await report("abu");
  await report("siti");
  const s = await waitFor((x) => x.status === "locked");
  assert.match(s.lockedReason, /Auto-locked/);
});

test("kod jemputan: salah, betul, dah ahli, penuh, terkunci, tanpa login", async () => {
  assert.equal((await join("ZZZ999", "siti")).result.status, "invalid");
  assert.ok((await join("ABC123")).error);
  assert.ok((await join("ABC123", "baru", false)).error);
  assert.ok((await join("ABC123", "jahat")).error);
  const r = await join("abc123", "siti");
  assert.deepEqual(r.result, { status: "joined", name: "Room A" });
  const room = await read("circles/a");
  assert.deepEqual(room.memberIds, ["ali", "siti"]);
  assert.equal(room.memberCount, 2);
  assert.equal((await join("ABC123", "siti")).result.status, "already");
  assert.equal((await join("ABC123", "abu")).result.status, "full");
});
