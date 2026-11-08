// Hatırlatma görevinin uçtan uca testi: emülatöre veri yazar, gerçek Dart görevini
// (tool/send_reminders.dart) ayrı süreç olarak çalıştırır, Firestore'a yazdığı günlüğü doğrular.
// FCM emüle edilemediği için --skip-fcm ile çalışır (push gönderimi gerçek cihazda test edilir).
import { after, before, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { collection, doc, getDocs, setDoc, Timestamp } from 'firebase/firestore';

const root = fileURLToPath(new URL('../../', import.meta.url));
let env;
// Uygulama tarihleri Türkiye gece yarısı olarak kaydeder (UTC+3 → önceki gün 21:00 UTC)
const tr = (ymd) => Timestamp.fromDate(new Date(`${ymd}T00:00:00+03:00`));

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'papatya-apt',
    firestore: { rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(async () => env?.cleanup());

async function seed({ autoReminders = true } = {}) {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'settings/app'), {
      iban: 'TR890006400000153005538361', defaultDues: 350000, paymentTermDays: 30,
      interestEnabled: true, monthlyInterestRate: 0.05, autoReminders,
    });
    for (const n of [1, 2, 3, 5]) {
      const id = `d0${n}`;
      await setDoc(doc(db, `units/${id}`), { no: n, floor: Math.ceil(n / 2) });
      await setDoc(doc(db, `charges/dues_${id}_2026-10`), {
        unitId: id, kind: 'dues', period: '2026-10', title: 'Ekim 2026 Aidatı', amount: 350000,
        issueDate: tr('2026-10-01'), dueDate: tr('2026-10-31'), interestFree: false,
      });
    }
    // Daire 1 zamanında ödedi
    await setDoc(doc(db, 'payments/p1'), { unitId: 'd01', amount: 350000, date: tr('2026-10-12'), method: 'bank' });
    const u = (role, status, unitId, tokens) => ({ name: role, email: '', role, status, unitId, fcmTokens: tokens });
    await setDoc(doc(db, 'users/u1'), u('resident', 'approved', 'd01', ['tok-u1']));
    await setDoc(doc(db, 'users/u2'), u('resident', 'approved', 'd02', ['tok-u2a', 'tok-u2b']));
    await setDoc(doc(db, 'users/u3'), u('resident', 'pending', null, ['tok-u3']));
    await setDoc(doc(db, 'users/mgr'), u('manager', 'approved', 'd05', ['tok-mgr']));
  });
}

function runJob(nowYmd) {
  const out = execFileSync('dart', ['run', 'tool/send_reminders.dart', '--skip-fcm', `--now=${nowYmd}`], {
    cwd: root,
    env: { ...process.env, FIRESTORE_EMULATOR_HOST: process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080' },
    encoding: 'utf8',
  });
  const json = out.trim().split('\n').pop();
  return JSON.parse(json);
}

async function logs() {
  let docs;
  await env.withSecurityRulesDisabled(async (ctx) => {
    docs = (await getDocs(collection(ctx.firestore(), 'reminderLog'))).docs.map((d) => ({ id: d.id, ...d.data() }));
  });
  return docs;
}

beforeEach(() => seed());

test('vadeye 3 gün kala (28 Ekim): ödemeyen dairelere "yaklaşıyor", ödeyene yok', async () => {
  const r = runJob('2026-10-28');
  const units = r.plans.map((p) => p.unitId).sort();
  assert.deepEqual(units, ['d02', 'd03', 'd05']);
  assert.ok(r.plans.every((p) => p.kind === 'upcoming'));
  const d2 = r.plans.find((p) => p.unitId === 'd02');
  assert.equal(d2.recipients[0].tokens, 2, 'Daire 2 kullanıcısının iki cihazı');
  assert.equal((await logs()).length, 3);
});

test('30 gün dolunca (1 Kasım): gecikme bildirimleri + yönetici özeti, günlüğe yazılır', async () => {
  const r = runJob('2026-11-01');
  const overdue = r.plans.filter((p) => p.kind === 'overdue').map((p) => p.unitId).sort();
  assert.deepEqual(overdue, ['d02', 'd03', 'd05']);
  const mgr = r.plans.find((p) => p.kind === 'managerSummary');
  assert.ok(mgr, 'yönetici özeti var');
  assert.deepEqual(mgr.recipients.map((x) => x.uid), ['mgr']);
  assert.match(mgr.title, /3 dairenin/);

  const d3 = r.plans.find((p) => p.unitId === 'd03');
  assert.equal(d3.recipients.length, 0, 'Daire 3 kullanıcısı onaylı değil → kimseye gitmez');
  const d5 = r.plans.find((p) => p.unitId === 'd05');
  assert.deepEqual(d5.recipients.map((x) => x.uid), ['mgr'], 'yönetici kendi dairesi için de bildirim alır');

  const saved = await logs();
  assert.equal(saved.length, 4);
  const d2log = saved.find((l) => l.id === 'overdue_d02_2026-11-01');
  assert.match(d2log.body, /Daire 2 için 3\.505,83 ₺ borcunuz bulunuyor \(gecikme faizi 5,83 ₺ dahil\)/); // 1 gün faiz
  assert.match(d2log.body, /TR89 0006 4000 0015 3005 5383 61/);
});

test('aynı gün ikinci çalıştırma hiçbir şey göndermez (tekrar yok)', async () => {
  runJob('2026-11-01');
  const second = runJob('2026-11-01');
  assert.equal(second.plans.length, 0);
  assert.equal((await logs()).length, 4);
});

test('8. gün faiz dahil tekrar hatırlatır, 4. gün sessiz kalır', async () => {
  assert.equal(runJob('2026-11-04').plans.filter((p) => p.kind === 'overdue').length, 0);
  const d8 = runJob('2026-11-08').plans.filter((p) => p.kind === 'overdue');
  assert.equal(d8.length, 3);
  assert.match(d8[0].body, /gecikme faizi 46,67 ₺ dahil/); // 3.500 × %5/30 × 8 gün
});

test('ayarlardan kapatılınca görev hiçbir şey yapmaz', async () => {
  await seed({ autoReminders: false });
  const r = runJob('2026-11-01');
  assert.equal(r.plans.length, 0);
  assert.equal((await logs()).length, 0);
});
