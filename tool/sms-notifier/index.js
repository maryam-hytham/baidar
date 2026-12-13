// Baidar SMS notifier: reads pending messages from Firestore (collection `smsQueue`) and sends them.
// Runs on your own computer. See README.md for setup. Starts in DRY RUN mode: it only prints messages
// until you set DRY_RUN=0 and your SMS provider settings.
import { readFileSync } from 'node:fs';
import { initializeApp, cert } from 'firebase-admin/app';
import { getFirestore, FieldValue } from 'firebase-admin/firestore';

const DRY_RUN = process.env.DRY_RUN !== '0';
const MAX_PER_DAY = Number(process.env.MAX_PER_DAY ?? 4); // messages per account per UTC day
const MAX_AGE_MS = Number(process.env.MAX_AGE_MINUTES ?? 120) * 60_000; // older messages are dropped
const KEY_FILE = process.env.SERVICE_ACCOUNT_FILE ?? './serviceAccountKey.json';
const PHONE = /^\+[1-9]\d{7,14}$/;

initializeApp({ credential: cert(JSON.parse(readFileSync(KEY_FILE, 'utf8'))) });
const db = getFirestore();

/** Sends one SMS through Twilio's REST API. Replace this function to use another provider. */
async function sendSms(to, text) {
  if (DRY_RUN) {
    console.log(`[dry run] SMS to ${to}: ${text}`);
    return 'dry-run';
  }
  const { TWILIO_ACCOUNT_SID: sid, TWILIO_AUTH_TOKEN: token, TWILIO_FROM: from } = process.env;
  if (!sid || !token || !from) throw new Error('Set TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN and TWILIO_FROM');
  const res = await fetch(`https://api.twilio.com/2010-04-01/Accounts/${sid}/Messages.json`, {
    method: 'POST',
    headers: {
      Authorization: 'Basic ' + Buffer.from(`${sid}:${token}`).toString('base64'),
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: new URLSearchParams({ To: to, From: from, Body: text }),
  });
  const json = await res.json();
  if (!res.ok) throw new Error(json.message ?? `HTTP ${res.status}`);
  return json.sid;
}

/** pending -> sending, exactly once even if two copies of this program run. */
const claim = (ref) =>
  db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists || snap.get('status') !== 'pending') return null;
    tx.update(ref, { status: 'sending' });
    return snap.data();
  });

/** Counts messages per account per UTC day; false when the limit is reached. */
const underLimit = (ownerId) =>
  db.runTransaction(async (tx) => {
    const ref = db.collection('smsStats').doc(ownerId);
    const snap = await tx.get(ref);
    const day = new Date().toISOString().slice(0, 10);
    const count = snap.exists && snap.get('day') === day ? snap.get('count') : 0;
    if (count >= MAX_PER_DAY) return false;
    tx.set(ref, { day, count: count + 1 });
    return true;
  });

async function finish(ref, status, extra = {}) {
  await ref.update({ status, finishedAt: FieldValue.serverTimestamp(), ...extra });
  console.log(`${ref.id}: ${status}${extra.reason ? ` (${extra.reason})` : ''}`);
}

async function handle(doc) {
  const d = await claim(doc.ref);
  if (!d) return;
  try {
    if (!PHONE.test(d.phone ?? '')) return finish(doc.ref, 'rejected', { reason: 'invalid phone' });
    const created = d.createdAt?.toMillis?.() ?? 0;
    if (Date.now() - created > MAX_AGE_MS) return finish(doc.ref, 'expired', { reason: 'too old to be useful' });
    // The owner must still have this number saved with SMS alerts on.
    const prof = await db.collection('users').doc(d.ownerId).get();
    if (prof.get('phone') !== d.phone || prof.get('smsAlerts') !== true) {
      return finish(doc.ref, 'rejected', { reason: 'number changed or SMS turned off' });
    }
    if (!(await underLimit(d.ownerId))) return finish(doc.ref, 'rejected', { reason: `daily limit of ${MAX_PER_DAY}` });
    const providerId = await sendSms(d.phone, d.text);
    await finish(doc.ref, 'sent', { providerId });
  } catch (e) {
    await finish(doc.ref, 'failed', { reason: String(e.message ?? e).slice(0, 200) });
  }
}

console.log(`Baidar SMS notifier started (${DRY_RUN ? 'DRY RUN: nothing is really sent' : 'LIVE'}). Press Ctrl+C to stop.`);
db.collection('smsQueue')
  .where('status', '==', 'pending')
  .onSnapshot(
    (snap) => snap.docChanges().filter((c) => c.type === 'added').forEach((c) => handle(c.doc)),
    (err) => console.error('Listener error:', err.message),
  );
