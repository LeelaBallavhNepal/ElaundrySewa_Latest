// Checks the settings an admin sets in the app (support contact, AdMob ad units) and the sign-up source report.
// Usage: node tests/app-settings.mjs <adminEmail> <adminPassword> [baseUrl]
// Runs against a local server. Creates throwaway @example.test accounts and puts the settings back as they were.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

const [adminEmail, adminPassword, base = 'http://localhost:5176'] = process.argv.slice(2);
assert(adminEmail && adminPassword, 'Usage: node tests/app-settings.mjs <adminEmail> <adminPassword>');
assert(/^http:\/\/localhost[:/]/.test(base), 'Run this against localhost only.');

async function call(method, path, { token, body } = {}) {
  const res = await fetch(`${base}/api/mobile/${path}`, {
    method,
    headers: { ...(token && { Authorization: `Bearer ${token}` }), ...(body && { 'Content-Type': 'application/json' }) },
    body: body && JSON.stringify(body),
  });
  const text = await res.text();
  return { status: res.status, data: text ? JSON.parse(text) : null };
}
const ok = async (...a) => { const r = await call(...a); assert(r.status < 300, `${a[0]} ${a[1]}: ${r.status} ${JSON.stringify(r.data)}`); return r.data; };
const step = (s) => console.log('ok  ' + s);

const run = Date.now();
const password = 'Aa1!' + randomUUID();
async function signUp(firstName, heardFrom, servicer = false) {
  const email = `${firstName}.${run}@example.test`.toLowerCase();
  await ok('POST', 'auth/register', { body: { firstName, lastName: 'Test', email, phone: '9800000000', password, servicer, heardFrom } });
  return (await ok('POST', 'auth/login', { body: { email, password } })).token;
}

const admin = (await ok('POST', 'auth/login', { body: { email: adminEmail, password: adminPassword } })).token;
const before = await ok('GET', 'admin/app-settings', { token: admin });
const counts = async () => {
  const groups = await ok('GET', 'admin/heard-from', { token: admin });
  const pick = (who, key) => groups.find((g) => g.who === who).sources.find((s) => s.key === key);
  return { pamphlet: pick('customers', 'pamphlet'), society: pick('laundries', 'society'), notAsked: groups.find((g) => g.who === 'customers').notAsked };
};
try {
  // Only admins change them; anyone can read what the app needs.
  const customer = await signUp('Ana', 'pamphlet');
  assert.equal((await call('GET', 'admin/app-settings', { token: customer })).status, 403);
  assert.equal((await call('POST', 'admin/app-settings', { token: customer, body: {} })).status, 403);
  assert.equal((await call('GET', 'admin/heard-from', { token: customer })).status, 403);
  for (const bad of [{ adBannerAndroid: 'ca-app-pub-123' }, { adRewardedIos: 'https://example.com' }, { supportEmail: 'not an email' }, { supportPhone: 'call us' }])
    assert.equal((await call('POST', 'admin/app-settings', { token: admin, body: bad })).status, 400, JSON.stringify(bad));
  step('only admins change settings, and ad units and contacts are checked');

  const saved = await ok('POST', 'admin/app-settings', {
    token: admin,
    body: { supportEmail: ' help@elaundry.test ', supportPhone: '+91  98200 00000', adRewardedAndroid: 'test', adBannerAndroid: 'ca-app-pub-1234567890123456/1234567890', adRewardedIos: '', adBannerIos: null, photoScan: true },
  });
  assert.equal(saved.photoScan, true);
  assert.equal(saved.scanner, 'demo', 'the admin is told the server answers scans with sample items');
  assert.equal(saved.supportEmail, 'help@elaundry.test');
  assert.equal(saved.supportPhone, '+91 98200 00000');
  assert.equal(saved.adRewardedIos, null);
  const config = await ok('GET', 'app-config');
  assert.deepEqual(config, {
    supportEmail: 'help@elaundry.test',
    supportPhone: '+91 98200 00000',
    ads: { rewarded: { android: 'test', ios: null }, banner: { android: 'ca-app-pub-1234567890123456/1234567890', ios: null } },
    photoScan: true,
  });
  assert.equal((await ok('GET', 'admin/settings', { token: admin })).platformFee >= 0, true, 'fees are untouched');
  assert.equal((await ok('POST', 'admin/app-settings', { token: admin, body: { ...saved, photoScan: false } })).photoScan, false);
  assert.equal((await ok('GET', 'app-config')).photoScan, false);
  step('the app reads the support contact, ad units and photo scanning without signing in');

  const was = await counts();
  await signUp('Bea', 'pamphlet');
  await signUp('Cal', 'radio'); // not a choice: kept as not asked
  await signUp('Dee', 'society', true);
  const now = await counts();
  assert.equal(now.pamphlet.total, was.pamphlet.total + 1);
  assert.equal(now.pamphlet.last30, was.pamphlet.last30 + 1);
  assert.equal(now.pamphlet.label, 'Pamphlet or poster');
  assert.equal(now.notAsked, was.notAsked + 1);
  assert.equal(now.society.total, was.society.total + 1, 'laundries are counted apart from customers');
  step('sign-up sources are counted, for customers and laundries apart');
} finally {
  await ok('POST', 'admin/app-settings', { token: admin, body: before });
}
console.log('All checks passed.');
