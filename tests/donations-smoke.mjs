// Checks donating old clothes with a pickup, the coins for it, the admin's totals and the coming-soon "Notify me".
// Usage: node tests/donations-smoke.mjs <adminEmail> <adminPassword> [baseUrl]
// Runs against a local server (Development settings). Creates throwaway @example.test accounts and orders.
// The coins per donated piece are put back at the end.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

const [adminEmail, adminPassword, base = 'http://localhost:5176'] = process.argv.slice(2);
assert(adminEmail && adminPassword, 'Usage: node tests/donations-smoke.mjs <adminEmail> <adminPassword>');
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
async function signUp(firstName, servicer = false) {
  const p = { firstName, lastName: 'Test', email: `${firstName}.${run}@example.test`.toLowerCase(), phone: '9800000000', password, servicer };
  await ok('POST', 'auth/register', { body: p });
  return { ...p, token: (await ok('POST', 'auth/login', { body: { email: p.email, password } })).token };
}
const admin = (await ok('POST', 'auth/login', { body: { email: adminEmail, password: adminPassword } })).token;

const before = await ok('GET', 'admin/donations', { token: admin });
await ok('POST', 'admin/donations/settings', { token: admin, body: { coinsPerPiece: 10 } });
try {
  // A laundry and a customer.
  const [ana, sam] = [await signUp('Ana'), await signUp('Sam', true)];
  const samClient = (await ok('GET', `admin/clients?type=laundry&search=${sam.email}`, { token: admin }))[0];
  assert.equal((await call('POST', `admin/clients/${samClient.id}`, { token: admin, body: { active: true, premium: false, marginPercent: 0 } })).status, 204);
  const shop = await ok('GET', 'shop', { token: sam.token });
  await ok('POST', 'shop', { token: sam.token, body: { name: `Giving Wash ${run}`, area: 'Testville', phone: '9800000000', open: true } });

  const address = await ok('POST', 'addresses', { token: ana.token, body: { label: 'Home', street: '1 MG Marg', city: 'Gangtok', state: 'Sikkim', pincode: '737101', contactPhone: '9800000001' } });
  const catalog = await ok('GET', `catalog?shop=${shop.id}`, { token: ana.token });
  const slots = await ok('GET', 'slots', { token: ana.token });
  const pickup = slots.pickup[0];
  const delivery = slots.delivery.find((s) => new Date(s.from) - new Date(pickup.to) >= catalog.turnaroundHours * 3600e3);
  const order = (donatePieces) => call('POST', 'orders', { token: ana.token, body: {
    id: randomUUID(), shopId: shop.id, addressId: address.id, pickupFrom: pickup.from, deliveryFrom: delivery.from,
    lines: [{ priceId: catalog.items[0].id, count: 1 }], preferences: [], donatePieces,
  } });

  // The home page invites them to give, before they have.
  let home = await ok('GET', 'home', { token: ana.token });
  assert.deepEqual(home.giving, { donated: 0, coinsPerPiece: 10, asked: [] });

  // At most 30 pieces with one pickup.
  assert.equal((await order(31)).status, 400);
  assert.equal((await order(-1)).status, 400);
  step('donations are limited to 30 pieces a pickup');

  // Ana adds 4 pieces; the laundry sees them on the job before and after accepting.
  const placed = (await order(4)).data;
  assert.equal(placed.donatePieces, 4);
  assert.equal(placed.donatedPieces, null);
  const waiting = await ok('GET', 'admin/donations', { token: admin });
  assert.equal(waiting.waiting - before.waiting, 4, 'promised pieces show as waiting');
  await ok('POST', `jobs/${placed.id}/accept`, { token: sam.token });
  let job = await ok('GET', `jobs/${placed.id}`, { token: sam.token });
  assert.equal(job.donatePieces, 4);
  step('the order carries the donation to the laundry');

  // At the door only 3 were ready: the laundry takes 3 and Ana gets coins for 3.
  const coinsBefore = (await ok('GET', 'wallet', { token: ana.token })).balance;
  job = await ok('POST', `jobs/${placed.id}/advance`, { token: sam.token, body: { from: 'ForPickup', donated: 3 } });
  assert.equal(job.status, 'PickedUp');
  assert.equal(job.donatedPieces, 3);
  const wallet = await ok('GET', 'wallet', { token: ana.token });
  assert.equal(wallet.balance - coinsBefore, 30);
  assert.equal(wallet.donated, 3);
  assert.equal(wallet.coinsPerDonatedPiece, 10);
  assert.equal(wallet.entries[0].kind, 'Donation');
  const mine = await ok('GET', `orders/${placed.id}`, { token: ana.token });
  assert.equal(mine.donatedPieces, 3);
  assert.equal(mine.donationCoins, 30);
  home = await ok('GET', 'home', { token: ana.token });
  assert.equal(home.giving.donated, 3);
  step('the laundry counts 3 of 4 at pickup and Ana gets 30 coins');

  // A retried pickup can't give the coins twice.
  assert.equal((await call('POST', `jobs/${placed.id}/advance`, { token: sam.token, body: { from: 'ForPickup', donated: 3 } })).status, 409);
  assert.equal((await ok('GET', 'wallet', { token: ana.token })).balance - coinsBefore, 30);
  step('coins are given once');

  // Without a count, the laundry takes as many as Ana said.
  const second = (await order(2)).data;
  await ok('POST', `jobs/${second.id}/accept`, { token: sam.token });
  job = await ok('POST', `jobs/${second.id}/advance`, { token: sam.token, body: { from: 'ForPickup' } });
  assert.equal(job.donatedPieces, 2);
  step('no count means the pieces the customer said');

  // An order with nothing to give stays out of it.
  const plain = (await order(0)).data;
  await ok('POST', `jobs/${plain.id}/accept`, { token: sam.token });
  job = await ok('POST', `jobs/${plain.id}/advance`, { token: sam.token, body: { from: 'ForPickup' } });
  assert.equal(job.donatedPieces, null);
  step('orders without a donation are unchanged');

  // The admin sees it all, by laundry.
  const after = await ok('GET', 'admin/donations', { token: admin });
  assert.equal(after.pieces - before.pieces, 5);
  assert.equal(after.donors - before.donors, 1);
  assert.equal(after.waiting, before.waiting);
  assert.deepEqual(after.byLaundry.find((l) => l.name === `Giving Wash ${run}`), { name: `Giving Wash ${run}`, pieces: 5, orders: 2 });
  assert.equal((await call('GET', 'admin/donations', { token: ana.token })).status, 403);
  assert.equal((await call('POST', 'admin/donations/settings', { token: admin, body: { coinsPerPiece: 5000 } })).status, 400);
  step('the admin sees the totals by laundry');

  // Coming soon: "Notify me" is kept once per feature, and counted for the admin.
  assert.equal((await call('POST', 'interest/teleport', { token: ana.token })).status, 404);
  const notify = await ok('POST', 'interest/sell', { token: ana.token });
  assert.match(notify.message, /Sell old clothes/);
  await ok('POST', 'interest/sell', { token: ana.token });
  assert.deepEqual(await ok('GET', 'interest', { token: ana.token }), ['sell']);
  assert.deepEqual((await ok('GET', 'home', { token: ana.token })).giving.asked, ['sell']);
  const counted = await ok('GET', 'admin/donations', { token: admin });
  const sell = (d) => d.comingSoon.find((f) => f.id === 'sell').asked;
  assert.equal(sell(counted) - sell(before), 1);
  step('coming-soon interest is kept once and counted');
} finally {
  await ok('POST', 'admin/donations/settings', { token: admin, body: { coinsPerPiece: before.coinsPerPiece } });
}
console.log('All checks passed');
