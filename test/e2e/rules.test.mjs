// Firestore güvenlik kuralları — emülatörde uçtan uca testler.
// Çalıştırma (proje kökünden):
//   firebase emulators:exec --only firestore "cd test/e2e && npm test"
import { after, before, beforeEach, describe, test } from 'node:test';
import { readFileSync } from 'node:fs';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  addDoc, collection, deleteDoc, doc, getDoc, getDocs, query, serverTimestamp,
  setDoc, updateDoc, where, arrayUnion, Timestamp,
} from 'firebase/firestore';

let env;
const ts = (d) => Timestamp.fromDate(new Date(d));

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'papatya-apt',
    firestore: { rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(async () => env?.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const user = (role, status, unitId) => ({
      name: role, email: `${role}@x.com`, phone: '', role, status, unitId, residentId: null,
      requestedUnitNo: null, requestedType: 'owner',
    });
    await setDoc(doc(db, 'users/mgr'), user('manager', 'approved', null));
    await setDoc(doc(db, 'users/res3'), user('resident', 'approved', 'd03'));
    await setDoc(doc(db, 'users/res5'), user('resident', 'approved', 'd05'));
    await setDoc(doc(db, 'users/pend'), user('resident', 'pending', null));
    await setDoc(doc(db, 'settings/app'), { iban: 'TR89...', defaultDues: 350000 });
    await setDoc(doc(db, 'units/d03'), { no: 3, floor: 2 });
    await setDoc(doc(db, 'residents/r3'), { name: 'Sakin 3', phone: '05320000000', unitId: 'd03' });
    for (const u of ['d03', 'd05']) {
      await setDoc(doc(db, `charges/dues_${u}_2026-10`), {
        unitId: u, kind: 'dues', period: '2026-10', title: 'Ekim', amount: 350000,
        issueDate: ts('2026-10-01'), dueDate: ts('2026-10-31'),
      });
      await setDoc(doc(db, `payments/p_${u}`), { unitId: u, amount: 100000, date: ts('2026-10-05'), method: 'bank' });
      await setDoc(doc(db, `notices/n_${u}`), { unitId: u, uid: 'x', amount: 1000, status: 'pending' });
    }
    await setDoc(doc(db, 'expenses/e1'), { title: 'Elektrik', amount: 100000, attachmentIds: ['pub'] });
    await setDoc(doc(db, 'incomes/i1'), { title: 'Devir', amount: 5 });
    await setDoc(doc(db, 'tasks/t1'), { title: 'Boya', done: false });
    await setDoc(doc(db, 'announcements/a1'), { title: 'Duyuru', body: '...' });
    await setDoc(doc(db, 'polls/po1'), { question: '?', options: ['Evet', 'Hayır'], closed: false });
    await setDoc(doc(db, 'polls/po2'), { question: '?', options: ['Evet', 'Hayır'], closed: true });
    await setDoc(doc(db, 'attachments/pub'), { name: 'gider.jpg', unitId: null, chunkCount: 1 });
    await setDoc(doc(db, 'attachments/pub/chunks/0'), { data: 'x', unitId: null });
    await setDoc(doc(db, 'attachments/priv3'), { name: 'dekont.jpg', unitId: 'd03', chunkCount: 1 });
    await setDoc(doc(db, 'attachments/priv3/chunks/0'), { data: 'x', unitId: 'd03' });
    await setDoc(doc(db, 'reminderLog/l1'), { unitId: 'd03' });
  });
});

const as = (uid) => env.authenticatedContext(uid).firestore();
const anon = () => env.unauthenticatedContext().firestore();

// ------------------------------------------------------------------ gizlilik
describe('Gizlilik: sakin yalnızca kendi dairesini görür', () => {
  test('kendi dairesinin borç/ödeme/bildirimlerini sorgulayabilir', async () => {
    const db = as('res3');
    for (const c of ['charges', 'payments', 'notices']) {
      await assertSucceeds(getDocs(query(collection(db, c), where('unitId', '==', 'd03'))));
    }
    await assertSucceeds(getDoc(doc(db, 'charges/dues_d03_2026-10')));
  });

  test('başka dairenin kayıtlarını okuyamaz (tek tek veya sorguyla)', async () => {
    const db = as('res3');
    await assertFails(getDoc(doc(db, 'charges/dues_d05_2026-10')));
    await assertFails(getDoc(doc(db, 'payments/p_d05')));
    await assertFails(getDoc(doc(db, 'notices/n_d05')));
    for (const c of ['charges', 'payments', 'notices']) {
      await assertFails(getDocs(query(collection(db, c), where('unitId', '==', 'd05'))));
      await assertFails(getDocs(collection(db, c))); // filtresiz tüm liste
    }
  });

  test('kişi listesini (telefonlar), ajandayı, diğer kullanıcıları göremez', async () => {
    const db = as('res3');
    await assertFails(getDocs(collection(db, 'residents')));
    await assertFails(getDoc(doc(db, 'residents/r3')));
    await assertSucceeds(getDocs(collection(db, 'incomes'))); // gelirler şeffaf
    await assertFails(getDocs(collection(db, 'tasks')));
    await assertFails(getDocs(collection(db, 'users')));
    await assertFails(getDoc(doc(db, 'users/res5')));
    await assertFails(getDocs(collection(db, 'reminderLog')));
    await assertSucceeds(getDoc(doc(db, 'users/res3')));
  });

  test('giderleri, duyuruları, gider dekontunu görebilir; başka dairenin dekontunu göremez', async () => {
    const db3 = as('res3');
    const db5 = as('res5');
    await assertSucceeds(getDocs(collection(db3, 'expenses')));
    await assertSucceeds(getDocs(collection(db3, 'announcements')));
    await assertSucceeds(getDoc(doc(db3, 'attachments/pub')));
    await assertSucceeds(getDoc(doc(db3, 'attachments/pub/chunks/0')));
    await assertSucceeds(getDoc(doc(db3, 'attachments/priv3/chunks/0')));
    await assertFails(getDoc(doc(db5, 'attachments/priv3')));
    await assertFails(getDoc(doc(db5, 'attachments/priv3/chunks/0')));
  });
});

// ------------------------------------------------------------------ yetki
describe('Yetki: ödeme/borç işlemlerini yalnızca yönetici yapar', () => {
  test('sakin ödeme, borç, gider, gelir ekleyemez/silemez', async () => {
    const db = as('res3');
    await assertFails(setDoc(doc(db, 'payments/hack'), { unitId: 'd03', amount: 350000, date: ts('2026-11-01') }));
    await assertFails(deleteDoc(doc(db, 'charges/dues_d03_2026-10')));
    await assertFails(updateDoc(doc(db, 'charges/dues_d03_2026-10'), { amount: 1 }));
    await assertFails(updateDoc(doc(db, 'charges/dues_d03_2026-10'), { interestFree: true }));
    await assertFails(setDoc(doc(db, 'expenses/x'), { title: 'x', amount: 1 }));
    await assertFails(setDoc(doc(db, 'incomes/x'), { title: 'x', amount: 1 }));
    await assertFails(setDoc(doc(db, 'settings/app'), { iban: 'TR00' }));
    await assertFails(setDoc(doc(db, 'announcements/x'), { title: 'x' }));
  });

  test('yönetici her şeyi yapabilir', async () => {
    const db = as('mgr');
    await assertSucceeds(setDoc(doc(db, 'payments/p2'), { unitId: 'd05', amount: 350000, date: ts('2026-11-01') }));
    await assertSucceeds(updateDoc(doc(db, 'charges/dues_d05_2026-10'), { interestFree: true }));
    await assertSucceeds(deleteDoc(doc(db, 'payments/p_d03')));
    await assertSucceeds(getDocs(collection(db, 'residents')));
    await assertSucceeds(getDocs(collection(db, 'users')));
    await assertSucceeds(getDocs(collection(db, 'charges')));
    await assertSucceeds(getDocs(collection(db, 'reminderLog')));
    await assertSucceeds(setDoc(doc(db, 'settings/app'), { iban: 'TR89' }, { merge: true }));
    await assertSucceeds(updateDoc(doc(db, 'users/pend'), { status: 'approved', unitId: 'd09' }));
    await assertFails(setDoc(doc(db, 'reminderLog/x'), { a: 1 })); // sadece sunucu görevi yazar
  });
});

// ------------------------------------------------------------------ hesap güvenliği
describe('Hesap: kimse kendini yetkilendiremez', () => {
  test('yeni kullanıcı sadece "onay bekliyor / sakin / dairesiz" oluşturulabilir', async () => {
    const db = as('newbie');
    const base = { name: 'Yeni', email: 'n@x.com', phone: '', unitId: null, residentId: null, createdAt: serverTimestamp() };
    await assertFails(setDoc(doc(db, 'users/newbie'), { ...base, role: 'manager', status: 'pending' }));
    await assertFails(setDoc(doc(db, 'users/newbie'), { ...base, role: 'resident', status: 'approved' }));
    await assertFails(setDoc(doc(db, 'users/newbie'), { ...base, role: 'resident', status: 'pending', unitId: 'd03' }));
    await assertFails(setDoc(doc(db, 'users/someoneelse'), { ...base, role: 'resident', status: 'pending' }));
    await assertSucceeds(setDoc(doc(db, 'users/newbie'), { ...base, role: 'resident', status: 'pending' }));
  });

  test('sakin kendi rolünü, durumunu, dairesini değiştiremez; profil ve bildirim adresini değiştirebilir', async () => {
    const db = as('res3');
    await assertFails(updateDoc(doc(db, 'users/res3'), { role: 'manager' }));
    await assertFails(updateDoc(doc(db, 'users/res3'), { unitId: 'd05' }));
    await assertFails(updateDoc(doc(db, 'users/pend'), { name: 'x' }));
    await assertSucceeds(updateDoc(doc(db, 'users/res3'), { name: 'Yeni Ad', phone: '05551112233' }));
    await assertSucceeds(updateDoc(doc(db, 'users/res3'), { fcmTokens: arrayUnion('token-abc') }));
  });

  test('onay bekleyen kullanıcı veri göremez, sadece ayarları (IBAN) görür', async () => {
    const db = as('pend');
    await assertFails(getDocs(collection(db, 'expenses')));
    await assertFails(getDocs(collection(db, 'announcements')));
    await assertFails(getDocs(query(collection(db, 'charges'), where('unitId', '==', 'd03'))));
    await assertFails(getDocs(collection(db, 'units')));
    await assertSucceeds(getDoc(doc(db, 'settings/app')));
  });

  test('giriş yapmamış ziyaretçi hiçbir şeyi okuyamaz', async () => {
    const db = anon();
    await assertFails(getDoc(doc(db, 'settings/app')));
    await assertFails(getDocs(collection(db, 'expenses')));
    await assertFails(getDoc(doc(db, 'users/res3')));
  });
});

// ------------------------------------------------------------------ bildirim, oylama, dekont
describe('Ödeme bildirimi, oylama ve dekont yükleme', () => {
  test('sakin sadece kendi dairesi için "ödedim" bildirimi oluşturur, onaylayamaz', async () => {
    const db = as('res3');
    const ok = { unitId: 'd03', uid: 'res3', senderName: 'S', amount: 350000, status: 'pending' };
    await assertSucceeds(setDoc(doc(db, 'notices/new1'), ok));
    await assertFails(setDoc(doc(db, 'notices/new2'), { ...ok, unitId: 'd05' }));
    await assertFails(setDoc(doc(db, 'notices/new3'), { ...ok, status: 'approved' }));
    await assertFails(setDoc(doc(db, 'notices/new4'), { ...ok, uid: 'res5' }));
    await assertFails(setDoc(doc(db, 'notices/new5'), { ...ok, amount: -5 }));
    await assertFails(updateDoc(doc(db, 'notices/n_d03'), { status: 'approved' }));
  });

  test('her daire kendi adına tek oy kullanır; kapalı oylamaya oy verilemez', async () => {
    const db = as('res3');
    await assertSucceeds(setDoc(doc(db, 'polls/po1/votes/d03'), { option: 1, uid: 'res3' }));
    await assertSucceeds(setDoc(doc(db, 'polls/po1/votes/d03'), { option: 0, uid: 'res3' })); // oyunu değiştirir
    await assertFails(setDoc(doc(db, 'polls/po1/votes/d05'), { option: 0, uid: 'res3' }));
    await assertFails(setDoc(doc(db, 'polls/po1/votes/d03'), { option: 7, uid: 'res3' }));
    await assertFails(setDoc(doc(db, 'polls/po2/votes/d03'), { option: 0, uid: 'res3' }));
    await assertFails(setDoc(doc(db, 'polls/po1'), { question: 'hack', options: [], closed: false }));
  });

  test('sakin sadece kendi dairesine ait dekont yükleyebilir; herkese açık dosya yükleyemez', async () => {
    const db = as('res3');
    await assertSucceeds(setDoc(doc(db, 'attachments/a1/chunks/0'), { data: 'x', unitId: 'd03' }));
    await assertSucceeds(setDoc(doc(db, 'attachments/a1'), { name: 'd.jpg', unitId: 'd03', chunkCount: 1, createdBy: 'res3' }));
    await assertFails(setDoc(doc(db, 'attachments/a2'), { name: 'd.jpg', unitId: null, chunkCount: 1, createdBy: 'res3' }));
    await assertFails(setDoc(doc(db, 'attachments/a3/chunks/0'), { data: 'x', unitId: 'd05' }));
    await assertFails(deleteDoc(doc(db, 'attachments/priv3')));
  });
});
