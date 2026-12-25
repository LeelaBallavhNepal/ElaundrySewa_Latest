// Checks sign-up without an email, paying an app order online (Razorpay test mode), and the spin wheel's slices.
// Usage: node tests/app-payments-smoke.mjs <adminEmail> <adminPassword> [baseUrl]
// Runs against a local server (Development settings) with Razorpay test keys. Creates throwaway @example.test accounts and orders.
// It can't pay in Razorpay's checkout, so it checks an unpaid order stays hidden from laundries and can be cancelled.
// Also checks the clothes' photos kept with an order, and who may see them.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

const [adminEmail, adminPassword, base = 'http://localhost:5176'] = process.argv.slice(2);
assert(adminEmail && adminPassword, 'Usage: node tests/app-payments-smoke.mjs <adminEmail> <adminPassword>');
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
// A phone number nobody else has: 9 then the run's last 9 digits.
const phone = '9' + String(run).slice(-9);
const admin = (await ok('POST', 'auth/login', { body: { email: adminEmail, password: adminPassword } })).token;

// Sign up with no email; the phone number signs in, and is taken after that.
await ok('POST', 'auth/register', { body: { firstName: 'Pia', lastName: 'Test', phone, password, servicer: false } });
const pia = (await ok('POST', 'auth/login', { body: { email: phone, password } })).token;
const me = await ok('GET', 'me', { token: pia });
assert.equal(me.email ?? '', '');
const again = await call('POST', 'auth/register', { body: { firstName: 'Pia', lastName: 'Two', phone, password, servicer: false } });
assert.equal(again.status, 409, JSON.stringify(again.data));
step('sign up without an email, sign in with the phone; the phone is then taken');

// A laundry to send the order to.
const samEmail = `sam.${run}@example.test`;
await ok('POST', 'auth/register', { body: { firstName: 'Sam', lastName: 'Test', email: samEmail, phone: '9800000000', password, servicer: true } });
const sam = (await ok('POST', 'auth/login', { body: { email: samEmail, password } })).token;
const samClient = (await ok('GET', `admin/clients?type=laundry&search=${samEmail}`, { token: admin }))[0];
assert.equal((await call('POST', `admin/clients/${samClient.id}`, { token: admin, body: { active: true, premium: false, marginPercent: 0 } })).status, 204);
const shop = await ok('GET', 'shop', { token: sam });
await ok('POST', 'shop', { token: sam, body: { name: `Pay Wash ${run}`, area: 'Testville', phone: '9800000000', open: true } });
const catalog = await ok('GET', `catalog?shop=${shop.id}`, { token: pia });
const slots = await ok('GET', 'slots', { token: pia });
const pickup = slots.pickup[0];
const delivery = slots.delivery.find((s) => new Date(s.from) - new Date(pickup.to) >= catalog.turnaroundHours * 3600e3);
const address = await ok('POST', 'addresses', { token: pia, body: { label: 'Home', street: '1 MG Marg', city: 'Gangtok', state: 'Sikkim', pincode: '737101', contactPhone: phone } });
const place = (payOnline) => ok('POST', 'orders', { token: pia, body: {
  id: randomUUID(), shopId: shop.id, addressId: address.id, pickupFrom: pickup.from, deliveryFrom: delivery.from,
  lines: [{ priceId: catalog.items[0].id, count: 2 }], preferences: [], payOnline,
} });

// Paid online: it waits as payment pending, and no laundry sees it until it's paid.
const online = await place(true);
assert.deepEqual([online.status, online.canPay, online.canCancel], ['ConfirmOrder', true, true]);
const jobs = JSON.stringify(await ok('GET', 'jobs', { token: sam }));
assert(!jobs.includes(online.id), 'an unpaid order is hidden from laundries');
const { checkout } = await ok('POST', `orders/${online.id}/pay`, { token: pia });
assert.match(checkout.key, /^rzp_test_/);
assert.match(checkout.order, /^order_/);
assert.equal(checkout.amount, Math.round(online.amount * 100), 'the amount comes from the order, in paise');
assert.equal(checkout.prefill.contact, '+91' + phone, 'the phone is filled in, so the checkout does not ask for it');
assert.equal(checkout.prefill.email, null);
assert.equal((await ok('POST', `orders/${online.id}/pay`, { token: pia })).checkout.order, checkout.order, 'the same Razorpay order again');
const checked = await ok('POST', `orders/${online.id}/pay/check`, { token: pia });
assert.deepEqual([checked.status, checked.canPay], ['ConfirmOrder', true]);
assert.equal((await call('POST', `orders/${online.id}/pay`, { token: sam })).status, 404, 'only the customer pays');
step('an online order waits for payment with a Razorpay test order for the checkout inside the app, hidden from laundries');

const cancelled = await ok('POST', `orders/${online.id}/cancel`, { token: pia });
assert.deepEqual([cancelled.status, cancelled.canPay], ['Cancelled', false]);
assert.equal((await call('POST', `orders/${online.id}/pay`, { token: pia })).status >= 400, true);
step('an unpaid online order can be cancelled, and then not paid');

// Cash on delivery is unchanged.
const cash = await place(false);
assert.deepEqual([cash.status, cash.canPay], ['Confirmed', false]);
step('cash on delivery goes straight to the laundry');

// The bill adds up: clothes + delivery + platform fee − coins = total.
const bill = await ok('GET', `orders/${cash.id}`, { token: pia });
const clothes = bill.items.reduce((n, i) => n + i.price * i.count, 0);
assert.equal(clothes + bill.deliveryFee + bill.platformFee - bill.discount, bill.amount, JSON.stringify(bill));
step('the bill adds up line by line');

// Photos of the clothes: uploaded first, named on the lines, kept with the order; only its customer, laundry and admins see them.
const jpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(60, 7)]);
const upload = async (token, bytes = jpeg) => {
  const form = new FormData();
  form.append('photo', new Blob([bytes], { type: 'image/jpeg' }), 'clothes.jpg');
  const res = await fetch(`${base}/api/mobile/photos`, { method: 'POST', headers: { Authorization: `Bearer ${token}` }, body: form });
  return { status: res.status, data: await res.json() };
};
assert.equal((await upload(pia, Buffer.from('not a photo at all'))).status, 400, 'only photos');
const scan = (await upload(pia)).data.id;
const placeWith = (lines) => call('POST', 'orders', { token: pia, body: {
  id: randomUUID(), shopId: shop.id, addressId: address.id, pickupFrom: pickup.from, deliveryFrom: delivery.from, lines, preferences: [], payOnline: false,
} });
const pictured = await placeWith([{ priceId: catalog.items[0].id, count: 2, photoId: scan }, { priceId: catalog.items[1].id, count: 1, photoId: scan }]);
assert.equal(pictured.status, 200, JSON.stringify(pictured.data));
assert.deepEqual(pictured.data.items.map((i) => i.photo), [scan, scan], 'two lines can share one scan');
const photoOf = (token, orderId = pictured.data.id) => fetch(`${base}/api/mobile/orders/${orderId}/photos/${scan}`, { headers: { Authorization: `Bearer ${token}` } });
const mine = await photoOf(pia);
assert.deepEqual([mine.status, mine.headers.get('content-type')], [200, 'image/jpeg']);
assert.deepEqual(Buffer.from(await mine.arrayBuffer()), jpeg);
assert.equal((await photoOf(sam)).status, 200, 'the laundry it went to');
assert.equal((await photoOf(admin)).status, 200, 'admins');
const raviEmail = `ravi.${run}@example.test`;
await ok('POST', 'auth/register', { body: { firstName: 'Ravi', lastName: 'Test', email: raviEmail, phone: '9700000000', password, servicer: false } });
const ravi = (await ok('POST', 'auth/login', { body: { email: raviEmail, password } })).token;
assert.equal((await photoOf(ravi)).status, 404, 'another customer');
assert.equal((await photoOf(pia, cash.id)).status, 404, 'only through the order it is on');
const reused = await placeWith([{ priceId: catalog.items[0].id, count: 1, photoId: scan }]);
assert.equal(reused.status, 400, 'a photo on one order cannot go on another');
const raviPhoto = (await upload(ravi)).data.id;
assert.equal((await placeWith([{ priceId: catalog.items[0].id, count: 1, photoId: raviPhoto }])).status, 400, "someone else's photo");
step('photos of the clothes stay with the order, for its customer, its laundry and admins only');

// Cleaning can't start before the clothes are tagged, even when scanning is skipped.
await ok('POST', 'admin/wallet/adjust', { token: admin, body: { laundryId: samClient.id, amount: 600, note: 'Smoke test' } });
const job = await ok('POST', `jobs/${cash.id}/accept`, { token: sam });
assert.equal(job.clothes + bill.deliveryFee - job.margin, job.earnings, 'earnings add up');
await ok('POST', `jobs/${cash.id}/advance`, { token: sam, body: { from: 'ForPickup', skipScan: true } });
const untagged = await call('POST', `jobs/${cash.id}/advance`, { token: sam, body: { from: 'PickedUp', skipScan: true } });
assert.deepEqual([untagged.status, untagged.data.code], [409, 'tags-needed']);
await ok('POST', `jobs/${cash.id}/tags`, { token: sam });
assert.equal((await ok('POST', `jobs/${cash.id}/advance`, { token: sam, body: { from: 'PickedUp', skipScan: true } })).status, 'Washing');
step('no cleaning without QR tags');

// Withdrawals: payout details first, then one request at a time; turned down comes back, paid is final.
assert.equal((await call('POST', 'shop/wallet/withdraw', { token: sam, body: { amount: 100 } })).data.code, 'no-payout');
assert.equal((await call('POST', 'shop/wallet/payout', { token: sam, body: { upi: 'not a upi' } })).status, 400);
let w = await ok('POST', 'shop/wallet/payout', { token: sam, body: { upi: 'paywash@okaxis', accountName: 'Pay Wash', accountNumber: '123456789012', ifsc: 'sbin0001234' } });
assert.deepEqual([w.payout.upi, w.payout.account, w.payout.ifsc], ['paywash@okaxis', '•••• 9012', 'SBIN0001234']);
w = await ok('POST', 'shop/wallet/payout', { token: sam, body: { upi: 'paywash@okicici', accountName: 'Pay Wash', ifsc: 'SBIN0001234' } });
assert.equal(w.payout.account, '•••• 9012', 'a masked account left out stays saved');
await ok('POST', 'admin/wallet/adjust', { token: admin, body: { laundryId: samClient.id, amount: 600, note: 'Smoke test' } });
const start = (await ok('GET', 'shop/wallet', { token: sam })).balance;
assert.equal((await call('POST', 'shop/wallet/withdraw', { token: sam, body: { amount: 10 } })).status, 400, 'under the minimum');
assert.equal((await call('POST', 'shop/wallet/withdraw', { token: sam, body: { amount: start + 1 } })).data.code, 'too-much');
w = await ok('POST', 'shop/wallet/withdraw', { token: sam, body: { amount: 200 } });
assert.equal(w.balance, start - 200);
assert.equal(w.withdrawable, 0, 'nothing more while one waits');
assert.equal((await call('POST', 'shop/wallet/withdraw', { token: sam, body: { amount: 100 } })).data.code, 'withdrawal-open');
const waiting = (await ok('GET', 'admin/wallet/withdrawals', { token: admin })).find((x) => x.laundryId === samClient.id && x.status === 'Requested');
assert.equal(waiting.accountNumber, '123456789012', 'the admin sees the full account to pay');
await ok('POST', `admin/wallet/withdrawals/${waiting.id}/reject`, { token: admin, body: { reference: 'Wrong account name' } });
assert.equal((await call('POST', `admin/wallet/withdrawals/${waiting.id}/paid`, { token: admin, body: { reference: 'UTR123' } })).status, 409, 'decided once');
assert.equal((await ok('GET', 'shop/wallet', { token: sam })).balance, start, 'turned down: back in the wallet');
await ok('POST', 'shop/wallet/withdraw', { token: sam, body: { amount: 150 } });
const second = (await ok('GET', 'admin/wallet/withdrawals', { token: admin })).find((x) => x.laundryId === samClient.id && x.status === 'Requested');
await ok('POST', `admin/wallet/withdrawals/${second.id}/paid`, { token: admin, body: { reference: 'UTR998877' } });
const after = await ok('GET', 'shop/wallet', { token: sam });
assert.equal(after.balance, start - 150);
assert.deepEqual([after.withdrawals[0].status, after.withdrawals[0].reference], ['Paid', 'UTR998877']);
assert.equal((await call('GET', 'admin/wallet/withdrawals', { token: sam })).status, 403);
const dash = await ok('GET', 'shop/dashboard', { token: sam });
assert.equal(dash.wallet.hasPayout, true);
assert(dash.comingSoon.some((f) => f.id === 'supplies'), 'business tools on the laundry Home');
await ok('POST', 'admin/wallet/adjust', { token: admin, body: { laundryId: samClient.id, amount: -after.balance, note: 'Smoke test done' } });
step('withdrawals: payout details, one at a time, turned down comes back, paid is final');

// The wheel mixes coins with misses (and deals when there are some); a spin gives one of them.
const wallet = await ok('GET', 'wallet', { token: pia });
if (wallet.on) {
  const kinds = new Set(wallet.wheel.map((s) => s.kind));
  assert(kinds.has('coins') && kinds.has('none'), JSON.stringify(wallet.wheel));
  const spin = await ok('POST', 'wallet/spin', { token: pia });
  const slice = wallet.wheel[spin.index];
  assert.equal(spin.kind, slice.kind);
  if (spin.kind === 'coins') assert.equal(spin.coins, slice.coins);
  if (spin.kind === 'deal') assert(spin.deal?.link, 'a deal has a link');
  if (spin.kind !== 'coins') assert.equal(spin.coins, 0);
  assert.equal((await call('POST', 'wallet/spin', { token: pia })).status >= 400, true, 'one spin a day');
  assert.equal((await ok('GET', 'wallet', { token: pia })).canSpin, false);
  step(`the wheel has ${wallet.wheel.length} slices (${[...kinds].join(', ')}); this spin gave ${spin.kind}`);
} else {
  console.log('--  rewards are off: the wheel was not checked');
}
console.log('All checks passed');
