// Checks Refer a friend: codes, signing up with one, using one later, and the coins once the friend's first order is delivered.
// Usage: node tests/referrals-smoke.mjs <adminEmail> <adminPassword> [baseUrl]
// Runs against a local server (Development settings) with rewards on. Creates throwaway @example.test accounts and orders.
// The referral coin amounts are put back at the end.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

const [adminEmail, adminPassword, base = 'http://localhost:5176'] = process.argv.slice(2);
assert(adminEmail && adminPassword, 'Usage: node tests/referrals-smoke.mjs <adminEmail> <adminPassword>');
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
async function signUp(firstName, extra = {}) {
  const p = { firstName, lastName: 'Test', email: `${firstName}.${run}@example.test`.toLowerCase(), phone: '9800000000', password, servicer: false, ...extra };
  const r = await call('POST', 'auth/register', { body: p });
  if (r.status >= 300) return { error: r };
  return { ...p, token: (await ok('POST', 'auth/login', { body: { email: p.email, password } })).token };
}
const admin = (await ok('POST', 'auth/login', { body: { email: adminEmail, password: adminPassword } })).token;
const balance = async (p) => (await ok('GET', 'wallet', { token: p.token })).balance;

const before = await ok('GET', 'admin/referrals', { token: admin });
assert((await ok('GET', 'admin/rewards', { token: admin })).on, 'Turn rewards on to run this.');
await ok('POST', 'admin/referrals', { token: admin, body: { referrerCoins: 100, friendCoins: 50 } });
try {
  // Ana gets a code the first time she looks, and the same one after.
  const ana = await signUp('Ana');
  const mine = await ok('GET', 'referral', { token: ana.token });
  assert.match(mine.code, /^[A-HJ-NP-Z2-9]{6}$/);
  assert.equal((await ok('GET', 'referral', { token: ana.token })).code, mine.code);
  assert.deepEqual([mine.on, mine.referrerCoins, mine.friendCoins, mine.joined, mine.ordered, mine.earned], [true, 100, 50, 0, 0, 0]);
  assert.equal(mine.invitedBy, null);
  step('each customer has one 6-letter code');

  // A wrong code is pointed out before the account is made; a right one, typed loosely, links Bo to Ana.
  const wrong = await signUp('Wrong', { referralCode: 'ZZZZZZ' });
  assert.deepEqual([wrong.error?.status, wrong.error?.data.code], [400, 'referral-code']);
  assert.equal((await call('POST', 'auth/login', { body: { email: `wrong.${run}@example.test`, password } })).status, 401, 'no account made');
  const bo = await signUp('Bo', { referralCode: ` ${mine.code.slice(0, 3).toLowerCase()}-${mine.code.slice(3)} ` });
  const boView = await ok('GET', 'referral', { token: bo.token });
  assert.deepEqual([boView.invitedBy, boView.canUseCode], ['Ana', false]);
  assert.equal((await ok('GET', 'referral', { token: ana.token })).joined, 1);
  step('signing up with a code links the friend');

  // Cy signs up without one and enters it later; not his own, and only once.
  const cy = await signUp('Cy');
  assert.equal((await ok('GET', 'referral', { token: cy.token })).canUseCode, true);
  const cyCode = (await ok('GET', 'referral', { token: cy.token })).code;
  assert.equal((await call('POST', 'referral/use', { token: cy.token, body: { code: cyCode } })).status, 400);
  assert.equal((await call('POST', 'referral/use', { token: cy.token, body: { code: 'ZZZZZZ' } })).status, 400);
  const used = await ok('POST', 'referral/use', { token: cy.token, body: { code: mine.code } });
  assert.deepEqual([used.invitedBy, used.canUseCode], ['Ana', false]);
  assert.equal((await call('POST', 'referral/use', { token: cy.token, body: { code: mine.code } })).status, 400);
  step('a code can be entered later, once, and not your own');

  // A laundry to clean for them.
  const sam = await signUp('Sam', { servicer: true });
  const samClient = (await ok('GET', `admin/clients?type=laundry&search=${sam.email}`, { token: admin }))[0];
  assert.equal((await call('POST', `admin/clients/${samClient.id}`, { token: admin, body: { active: true, premium: false, marginPercent: 0 } })).status, 204);
  const shop = await ok('GET', 'shop', { token: sam.token });
  await ok('POST', 'shop', { token: sam.token, body: { name: `Friends Wash ${run}`, area: 'Testville', phone: '9800000000', open: true } });
  const catalog = await ok('GET', `catalog?shop=${shop.id}`, { token: ana.token });
  const slots = await ok('GET', 'slots', { token: ana.token });
  const pickup = slots.pickup[0];
  const delivery = slots.delivery.find((s) => new Date(s.from) - new Date(pickup.to) >= catalog.turnaroundHours * 3600e3);
  const order = async (p) => {
    const address = await ok('POST', 'addresses', { token: p.token, body: { label: 'Home', street: '1 MG Marg', city: 'Gangtok', state: 'Sikkim', pincode: '737101', contactPhone: '9800000001' } });
    return ok('POST', 'orders', { token: p.token, body: {
      id: randomUUID(), shopId: shop.id, addressId: address.id, pickupFrom: pickup.from, deliveryFrom: delivery.from,
      lines: [{ priceId: catalog.items[0].id, count: 1 }], preferences: [],
    } });
  };
  const deliver = async (o) => {
    await ok('POST', `jobs/${o.id}/accept`, { token: sam.token });
    await ok('POST', `jobs/${o.id}/tags`, { token: sam.token }); // tags come before cleaning
    for (const from of ['ForPickup', 'PickedUp', 'Washing', 'Ready'])
      await ok('POST', `jobs/${o.id}/advance`, { token: sam.token, body: { from, skipScan: true } });
    const done = await ok('POST', `jobs/${o.id}/advance`, { token: sam.token, body: { from: 'InDelivery', pin: o.deliveryPin, skipScan: true } });
    assert.equal(done.status, 'Completed');
  };

  // Once a customer has an order, they can't pick a referrer any more.
  const dee = await signUp('Dee');
  await order(dee);
  assert.equal((await ok('GET', 'referral', { token: dee.token })).canUseCode, false);
  assert.equal((await call('POST', 'referral/use', { token: dee.token, body: { code: mine.code } })).status, 400);
  step('codes are for new customers only');

  // Nothing for signing up: coins come when Bo's first order is delivered.
  const [ana0, bo0] = [await balance(ana), await balance(bo)];
  const first = await order(bo);
  assert.equal(await balance(ana), ana0, 'nothing before delivery');
  await deliver(first);
  const anaWallet = await ok('GET', 'wallet', { token: ana.token });
  assert.equal(anaWallet.balance - ana0, 100);
  assert.equal(anaWallet.entries[0].kind, 'Referral');
  const boWallet = await ok('GET', 'wallet', { token: bo.token });
  assert(boWallet.entries.some((e) => e.kind === 'Joined' && e.coins === 50), JSON.stringify(boWallet.entries));
  assert(boWallet.balance - bo0 >= 50);
  const notes = await ok('GET', 'notifications', { token: ana.token });
  const list = notes.items ?? notes;
  assert(list.some((n) => /\+100 coins! Bo joined you/.test(n.title)), JSON.stringify(list.slice(0, 3)));
  step("Bo's first delivered order gives Ana 100 coins and Bo 50, and Ana is told");

  // His second order gives nothing more.
  const second = await order(bo);
  await deliver(second);
  assert.equal(await balance(ana), ana0 + 100);
  const anaNow = await ok('GET', 'referral', { token: ana.token });
  assert.deepEqual([anaNow.joined, anaNow.ordered, anaNow.earned], [2, 1, 100]);
  step('only the first order counts');

  // The admin sees it, can change the amounts, and customers can't.
  const after = await ok('GET', 'admin/referrals', { token: admin });
  assert.equal(after.joined - before.joined, 2);
  assert.equal(after.ordered - before.ordered, 1);
  assert.equal(after.coinsGiven - before.coinsGiven, 150);
  assert(after.top.some((t) => t.name === 'Ana Test' && t.friends === 1 && t.coins === 100), JSON.stringify(after.top));
  assert.equal((await call('GET', 'admin/referrals', { token: ana.token })).status, 403);
  assert.equal((await call('POST', 'admin/referrals', { token: admin, body: { referrerCoins: -1, friendCoins: 50 } })).status, 400);
  const home = await ok('GET', 'home', { token: cy.token });
  assert.deepEqual([home.rewards.referrerCoins, home.rewards.friendCoins], [100, 50]);
  step('the admin sees referrals and sets the coins');
} finally {
  await ok('POST', 'admin/referrals', { token: admin, body: { referrerCoins: before.referrerCoins, friendCoins: before.friendCoins } });
}
console.log('All checks passed');
