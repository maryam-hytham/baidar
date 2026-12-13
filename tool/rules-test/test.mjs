// Security-rules tests, run against the local Firestore emulator (never the real database):
//   cd tool/rules-test && npm install && firebase emulators:exec --only firestore "npm test"
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc, deleteField, collection, query, where, getDocs, Timestamp, serverTimestamp, writeBatch } from 'firebase/firestore';

const env = await initializeTestEnvironment({
  projectId: 'baidar-rules-test',
  firestore: { rules: readFileSync('../../firestore.rules', 'utf8'), host: '127.0.0.1', port: 8080 },
});

let passed = 0, failed = 0;
async function t(name, fn) {
  try { await fn(); passed++; console.log('  ✓', name); }
  catch (e) { failed++; console.log('  ✗', name, '\n     ', e.message.split('\n')[0]); }
}

// Admin seeds the device registry (console-only in real life).
await env.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'stations/BDR-0001'), { channelId: '3590411', readKey: 'SECRETKEY' });
  await setDoc(doc(db, 'stations/DEMO-001'), { note: 'demo' });
  await setDoc(doc(db, 'admins/boss@oxia.test'), { note: 'admin' });
  await setDoc(doc(db, 'users/carol'), { name: 'Carol', phone: '+96891234567', smsAlerts: true });
  await setDoc(doc(db, 'devices/OLD-1'), { ownerId: 'alice', name: 'Old', fieldId: 'f1', channelId: '1', readKey: 'LEGACY' });
});

const alice = env.authenticatedContext('alice').firestore();
const bob = env.authenticatedContext('bob').firestore();
const anon = env.unauthenticatedContext().firestore();

const field = {
  name: 'North', lat: 24.3, lng: 56.7, area: 2, crop: 'wheat', soil: 'sandy',
  seasonStart: Timestamp.now(), seasonDays: 120, deviceId: null, createdAt: serverTimestamp(),
};
const reading = { ts: Timestamp.now(), ph: 7, ec: 1, n: 40, p: 50, k: 30, moisture: 40, om: 1.5, temp: 28, humidity: 60, source: 'thingspeak' };

console.log('Profile & fields');
await t('owner creates profile', () => assertSucceeds(setDoc(doc(alice, 'users/alice'), { name: 'A', email: 'a@x.com', urgentAlerts: true, dailyRecs: true, createdAt: serverTimestamp() })));
const boss = env.authenticatedContext('boss', { email: 'Boss@Oxia.test' }).firestore();
await t('an admin can read their own admins document', () => assertSucceeds(getDoc(doc(boss, 'admins/boss@oxia.test'))));
await t('others cannot read an admins document', () => assertFails(getDoc(doc(bob, 'admins/boss@oxia.test'))));
await t('nobody can list admins', () => assertFails(getDocs(collection(boss, 'admins'))));
await t('nobody can write admins', () => assertFails(setDoc(doc(boss, 'admins/me@x.com'), { note: 'x' })));

const carol = env.authenticatedContext('carol').firestore();
const sms = (over = {}) => ({ ownerId: 'carol', phone: '+96891234567', text: 'Baidar URGENT: test', kind: 'urgent', status: 'pending', createdAt: serverTimestamp(), ...over });
await t('profile accepts a phone number and SMS settings', () => assertSucceeds(setDoc(doc(carol, 'users/carol'), { name: 'Carol', phone: '+96891234567', smsAlerts: true, smsLang: 'ar' })));
await t('profile rejects a badly formed phone number', () => assertFails(setDoc(doc(carol, 'users/carol'), { name: 'Carol', phone: '12 abc' })));
await t('owner can queue an SMS to the number in their profile', () => assertSucceeds(setDoc(doc(carol, 'smsQueue/carol_f1_1'), sms())));
await t('an SMS cannot be queued to a different number', () => assertFails(setDoc(doc(carol, 'smsQueue/carol_f1_2'), sms({ phone: '+96899999999' }))));
await t('an SMS cannot be queued in someone else\'s name', () => assertFails(setDoc(doc(carol, 'smsQueue/bob_f1_1'), sms({ ownerId: 'bob' }))));
await t('a queued SMS must start as pending', () => assertFails(setDoc(doc(carol, 'smsQueue/carol_f1_3'), sms({ status: 'sent' }))));
await t('a queued SMS cannot be edited', () => assertFails(setDoc(doc(carol, 'smsQueue/carol_f1_1'), sms({ text: 'changed' }))));
await t('only the owner can read a queued SMS', () => assertFails(getDoc(doc(bob, 'smsQueue/carol_f1_1'))));
await t('others cannot read a profile', () => assertFails(getDoc(doc(bob, 'users/alice'))));
await t('signed-out users read nothing', () => assertFails(getDoc(doc(anon, 'users/alice'))));
await t('profile rejects unknown fields', () => assertFails(setDoc(doc(alice, 'users/alice'), { name: 'A', isAdmin: true })));
await t('owner creates a valid field', () => assertSucceeds(setDoc(doc(alice, 'users/alice/fields/f1'), field)));
await t('field rejects unknown fields', () => assertFails(setDoc(doc(alice, 'users/alice/fields/f2'), { ...field, hack: 1 })));
await t('field rejects a 5000-char name', () => assertFails(setDoc(doc(alice, 'users/alice/fields/f3'), { ...field, name: 'x'.repeat(5000) })));
await t('field rejects a bad latitude', () => assertFails(setDoc(doc(alice, 'users/alice/fields/f4'), { ...field, lat: 500 })));
await t('others cannot write my fields', () => assertFails(setDoc(doc(bob, 'users/alice/fields/f9'), field)));
await t('owner edits crop and soil', () => assertSucceeds(updateDoc(doc(alice, 'users/alice/fields/f1'), { crop: 'barley', soil: 'loamy' })));

console.log('Readings & history');
await t('valid reading', () => assertSucceeds(setDoc(doc(alice, 'users/alice/fields/f1/readings/ts_1'), reading)));
await t('reading rejects a bad source', () => assertFails(setDoc(doc(alice, 'users/alice/fields/f1/readings/x'), { ...reading, source: 'hacker' })));
await t('reading rejects text values', () => assertFails(setDoc(doc(alice, 'users/alice/fields/f1/readings/y'), { ...reading, n: 'lots' })));
await t('valid history entry', () => assertSucceeds(setDoc(doc(alice, 'users/alice/history/h1'), { fieldId: 'f1', fieldName: 'North', type: 'irrigation', resultKey: 'irr_medium', model: 'lightgbm-1', ts: Timestamp.now() })));
await t('valid soil and crop history entries', async () => {
  await assertSucceeds(setDoc(doc(alice, 'users/alice/history/h2'), { fieldId: 'f1', fieldName: 'North', type: 'soil', resultKey: 'sh_healthy', model: 'lightgbm-1', ts: Timestamp.now() }));
  await assertSucceeds(setDoc(doc(alice, 'users/alice/history/h3'), { fieldId: 'f1', fieldName: 'North', type: 'crop', resultKey: 'rc_date_palm', model: 'lightgbm-1', ts: Timestamp.now() }));
});

console.log('Devices & registry');
await t('cannot pair an unregistered device', () => assertFails(setDoc(doc(alice, 'devices/FAKE-9'), { ownerId: 'alice', name: 'x', fieldId: 'f1', pairedAt: serverTimestamp(), lastSeen: null, channelId: null })));
await t('anyone signed in can read an unpaired station (to pair it)', () => assertSucceeds(getDoc(doc(bob, 'stations/BDR-0001'))));
await t('signed-out users cannot read stations', () => assertFails(getDoc(doc(anon, 'stations/BDR-0001'))));
await t('nobody can list stations', () => assertFails(getDocs(collection(alice, 'stations'))));
await t('nobody can write stations', () => assertFails(setDoc(doc(alice, 'stations/BDR-0001'), { channelId: '1' })));
await t('owner pairs a registered device', () => assertSucceeds(setDoc(doc(alice, 'devices/BDR-0001'), { ownerId: 'alice', name: 'Station', fieldId: 'f1', pairedAt: serverTimestamp(), lastSeen: null, channelId: '3590411' })));
await t('device rejects a copied read key', () => assertFails(setDoc(doc(alice, 'devices/DEMO-001'), { ownerId: 'alice', name: 'x', fieldId: 'f1', readKey: 'K' })));
await t('cannot create a device for someone else', () => assertFails(setDoc(doc(bob, 'devices/DEMO-001'), { ownerId: 'alice', name: 'x', fieldId: null })));
await t('after pairing, others cannot read its read key', () => assertFails(getDoc(doc(bob, 'stations/BDR-0001'))));
await t('the owner still can', () => assertSucceeds(getDoc(doc(alice, 'stations/BDR-0001'))));
await t('others cannot take a paired device', () => assertFails(setDoc(doc(bob, 'devices/BDR-0001'), { ownerId: 'bob', name: 'mine', fieldId: null })));
await t('owner lists own devices', () => assertSucceeds(getDocs(query(collection(alice, 'devices'), where('ownerId', '==', 'alice')))));
await t('cannot list all devices', () => assertFails(getDocs(collection(bob, 'devices'))));
await t('heartbeat update removes a legacy read key', () => assertSucceeds(updateDoc(doc(alice, 'devices/OLD-1'), { lastSeen: Timestamp.now(), readKey: deleteField() })));
await t('reading + history + heartbeat in one batch (the app\'s sync)', () => {
  const b = writeBatch(alice);
  b.set(doc(alice, 'users/alice/fields/f1/readings/ts_2'), reading);
  b.set(doc(alice, 'users/alice/history/h2'), { fieldId: 'f1', fieldName: 'North', type: 'fertilizer', resultKey: 'fm_urea', model: 'xgboost-1', ts: Timestamp.now() });
  b.update(doc(alice, 'devices/BDR-0001'), { lastSeen: Timestamp.now(), readKey: deleteField() });
  return assertSucceeds(b.commit());
});

console.log('Feedback');
await t('signed-in user sends feedback', () => assertSucceeds(setDoc(doc(alice, 'feedback/x1'), { uid: 'alice', text: 'Nice', locale: 'en', ts: serverTimestamp() })));
await t('cannot send feedback as someone else', () => assertFails(setDoc(doc(alice, 'feedback/x2'), { uid: 'bob', text: 'Nice', locale: 'en', ts: serverTimestamp() })));
await t('cannot read feedback', () => assertFails(getDoc(doc(alice, 'feedback/x1'))));

await env.cleanup();
console.log(`\n${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
