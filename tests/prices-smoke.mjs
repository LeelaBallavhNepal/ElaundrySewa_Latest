// Checks the price listing, best deals, offer styles and network ads against a running local server.
// Usage: node tests/prices-smoke.mjs <adminEmail> <adminPassword> [baseUrl]
// Creates throwaway @example.test accounts and two open shops; the offers it makes are deleted.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

const [adminEmail, adminPassword, base = 'http://localhost:5176'] = process.argv.slice(2);
assert(/^http:\/\/localhost[:/]/.test(base), 'Run this against localhost only.');

async function call(method, path, { token, body } = {}) {
  const res = await fetch(`${base}/api/mobile/${path}`, {
    method,
    headers: { ...(token && { Authorization: `Bearer ${token}` }), ...(body && { 'Content-Type': 'application/json' }) },
    body: body && JSON.stringify(body),
  });
  const text = await res.text();
  let data = null; try { data = JSON.parse(text); } catch { }
  return { status: res.status, data };
}
const ok = async (...a) => { const r = await call(...a); assert(r.status < 300, `${a[0]} ${a[1]}: ${r.status} ${JSON.stringify(r.data)}`); return r.data; };
const step = (s) => console.log('ok  ' + s);

const run = Date.now(), password = 'Aa1!' + randomUUID();
async function signUp(firstName, servicer = false) {
  const email = `${firstName}.${run}@example.test`.toLowerCase();
  await ok('POST', 'auth/register', { body: { firstName, lastName: 'Prices', email, phone: '9800000000', password, servicer } });
  return { email, token: (await ok('POST', 'auth/login', { body: { email, password } })).token };
}
const admin = { token: (await ok('POST', 'auth/login', { body: { email: adminEmail, password: adminPassword } })).token };
const [mina, cheap, dear] = await Promise.all([signUp('Mina'), signUp('Cheap', true), signUp('Dear', true)]);
for (const l of [cheap, dear]) {
  const c = (await ok('GET', `admin/clients?type=laundry&search=${l.email}`, admin))[0];
  await ok('POST', `admin/clients/${c.id}`, { ...admin, body: { active: true, premium: false, marginPercent: 10 } });
}

assert.equal((await call('GET', 'prices')).status, 401, 'signed in only');

// The same new item at two shops: one well below the other.
const item = `Coat ${run}`, service = `Phase3 care ${run}`;
for (const [l, price] of [[cheap, 100], [dear, 200]]) {
  await ok('GET', 'shop', { token: l.token });
  await ok('POST', 'shop', { token: l.token, body: { name: `${price} Wash ${run}`, area: 'Testville', phone: '9800000000', open: true } });
  await ok('POST', 'shop/items', { token: l.token, body: { service, category: 'Winter', name: item, price, active: true } });
}
const prices = await ok('GET', 'prices', mina);
const row = prices.items.find((r) => r.name === item);
assert(row, 'the new item is listed');
assert.deepEqual([row.low, row.high, row.average, row.shops.length], [100, 200, 150, 2]);
assert.deepEqual(row.shops.map((s) => s.price), [100, 200], 'cheapest first');
assert.equal(prices.services.find((s) => s.name === service).from, 100);
const deal = prices.deals.find((d) => d.name === item);
assert(deal && deal.savePercent === 50 && deal.shop.price === 100 && deal.average === 200, JSON.stringify(deal));
assert(prices.deals.every((d) => d.savePercent >= 15), 'only real savings count as deals');
step('price listing, lowest price per service, best deals');

// Closing a shop takes its prices out.
await ok('POST', 'shop', { token: dear.token, body: { name: `200 Wash ${run}`, area: 'Testville', phone: '9800000000', open: false } });
const after = await ok('GET', 'prices', mina);
assert.equal(after.items.find((r) => r.name === item).shops.length, 1);
assert(!after.deals.some((d) => d.name === item), 'one shop is no deal');
step('closed shops leave the listing');

const made = [];
const offer = async (body, status) => {
  const r = await call('POST', 'admin/offers', { ...admin, body: { active: true, ...body } });
  assert.equal(r.status, status, `${JSON.stringify(body)}: ${r.status} ${JSON.stringify(r.data)}`);
  if (r.status < 300) made.push(r.data.id);
  return r.data;
};
const game = await offer({ kind: 'App', title: `Game ${run}`, link: 'https://play.google.com/store/apps/details?id=example', style: 'game' }, 200);
assert.equal(game.style, 'game');
const discount = await offer({ kind: 'Banner', title: `20% off ${run}`, style: 'deal' }, 200);
assert.equal(discount.style, 'deal');
await offer({ kind: 'Banner', title: 'x', style: 'game' }, 400);
await offer({ kind: 'App', title: 'x', link: 'https://example.com', style: 'deal' }, 400);
const plainApp = await offer({ kind: 'App', title: `App ${run}`, link: 'https://example.com/app' }, 200);
assert.equal(plainApp.style, null);
const home = await ok('GET', 'home', mina);
assert.equal(home.apps.find((a) => a.id === game.id).style, 'game');
assert.equal(home.banners.find((b) => b.id === discount.id).style, 'deal');
step('game apps and discount banners');

for (const id of made) await ok('DELETE', `admin/offers/${id}`, admin);
console.log('all price checks passed');
