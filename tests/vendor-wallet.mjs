// Checks the laundries' fee wallet (platform fee, laundry fee and margin), coins turned into wallet money, top-ups and Razorpay Route transfers.
// Usage: dotnet build ELaundry.Web, then node tests/vendor-wallet.mjs <adminEmail> <adminPassword> [--keep]
// Starts its own copy of the site on port 5376 with a pretend Razorpay on 5377, so no real payment service is used.
// Creates throwaway @example.test accounts. Wallet, fee and reward settings are put back at the end.
import assert from 'node:assert/strict';
import { randomUUID, randomBytes } from 'node:crypto';
import { spawn } from 'node:child_process';
import { createServer } from 'node:http';

const [adminEmail, adminPassword] = process.argv.slice(2);
assert(adminEmail && adminPassword, 'Usage: node tests/vendor-wallet.mjs <adminEmail> <adminPassword>');
const base = 'http://localhost:5376';
const step = (s) => console.log('ok  ' + s);
const sleep = (ms) => new Promise(r => setTimeout(r, ms));

// ---- pretend Razorpay ----
const secret = randomBytes(12).toString('hex');
const orders = new Map(), links = new Map(), transfers = new Map(); // payment id -> transfers
let transferPosts = 0, loseNextTransferAnswer = false;
const gateway = createServer(async (req, res) => {
  let body = ''; for await (const c of req) body += c;
  const send = (status, data) => { res.writeHead(status, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(data)); };
  if (req.headers.authorization !== 'Basic ' + Buffer.from('rzp_test_local:' + secret).toString('base64')) return send(401, {});
  const [, , kind, id, action] = req.url.split('/');
  const input = body ? JSON.parse(body) : {};
  if (kind === 'orders' && !id) {
    assert(input.amount > 0 && input.currency === 'INR' && (input.receipt ?? '').length <= 40, 'a valid Razorpay order');
    const order = { id: 'order_' + randomUUID().replaceAll('-', '').slice(0, 14), amount: input.amount, payments: [] }; // as long as Razorpay's
    orders.set(order.id, order);
    return send(200, { id: order.id, amount: order.amount, currency: 'INR', status: 'created' });
  }
  if (kind === 'orders') {
    const order = orders.get(id); if (!order) return send(404, {});
    return send(200, action === 'payments' ? { items: order.payments } : { id, amount: order.amount, currency: 'INR', status: 'created' });
  }
  if (kind === 'payments' && action === 'capture') {
    const p = [...orders.values()].flatMap(o => o.payments).find(p => p.id === id);
    p.status = 'captured'; return send(200, p);
  }
  if (kind === 'payments' && action === 'transfers') {
    const list = transfers.get(id) ?? [];
    if (req.method === 'GET') return send(200, { entity: 'collection', count: list.length, items: list });
    transferPosts++;
    const made = input.transfers.map(t => ({ id: 'trf_' + randomUUID().slice(0, 12), source: id, recipient: t.account, amount: t.amount, currency: t.currency, notes: t.notes, on_hold: t.on_hold }));
    transfers.set(id, [...list, ...made]);
    if (loseNextTransferAnswer) { loseNextTransferAnswer = false; return send(502, {}); } // made, but the answer is lost
    return send(200, { entity: 'collection', count: made.length, items: made });
  }
  if (kind === 'payment_links' && !id) {
    assert(input.amount > 0 && input.currency === 'INR' && input.accept_partial === false && input.reference_id.length <= 40);
    const link = { id: 'plink_' + randomUUID().replaceAll('-', '').slice(0, 14), amount: input.amount, amount_paid: 0, status: 'created', reference_id: input.reference_id };
    link.short_url = 'https://rzp.io/i/' + link.id;
    links.set(link.id, link);
    return send(200, link);
  }
  if (kind === 'payment_links') { const l = links.get(id); return l ? send(200, l) : send(404, {}); }
  send(404, {});
}).listen(5377);
// A payment made in Razorpay's checkout inside the app. Razorpay collects most at once (captured); some are only authorized.
const payOrder = (id, paise = orders.get(id).amount, status = 'captured') =>
  orders.get(id).payments.push({ id: 'pay_' + randomUUID().slice(0, 14), order_id: id, amount: paise, status, currency: 'INR' });

// ---- the site ----
const site = spawn('dotnet', ['bin/Debug/net8.0/ELaundry.Web.dll'], {
  cwd: new URL('../ELaundry.Web/', import.meta.url),
  env: {
    ...process.env, ASPNETCORE_ENVIRONMENT: 'Development', ASPNETCORE_URLS: base, Razorpay__ApiUrl: 'http://localhost:5377', Razorpay__API_Key: 'rzp_test_local',
    Razorpay__Secret: secret, Razorpay__Route__Enabled: 'true', Razorpay__Route__IntervalSeconds: '1',
  },
});
let log = ''; site.stdout.on('data', d => log += d); site.stderr.on('data', d => log += d);
const stop = () => { site.kill(); gateway.close(); gateway.closeAllConnections(); };

async function call(method, path, { token, body } = {}) {
  const res = await fetch(`${base}/api/mobile/${path}`, {
    method, headers: { ...(token && { Authorization: `Bearer ${token}` }), ...(body && { 'Content-Type': 'application/json' }) }, body: body && JSON.stringify(body),
  });
  const text = await res.text();
  let data = null; try { data = JSON.parse(text); } catch { }
  return { status: res.status, data };
}
const ok = async (...a) => { const r = await call(...a); assert(r.status < 300, `${a[0]} ${a[1]}: ${r.status} ${JSON.stringify(r.data)}`); return r.data; };
const refused = async (status, ...a) => { const r = await call(...a); assert.equal(r.status, status, `${a[0]} ${a[1]}: ${r.status} ${JSON.stringify(r.data)}`); return r.data; };

class Browser { // the website, for an order paid online
  cookies = {};
  async fetch(path, options = {}) {
    const res = await fetch(base + path, { redirect: 'manual', ...options, headers: { ...options.headers, cookie: Object.entries(this.cookies).map(([k, v]) => `${k}=${v}`).join('; ') } });
    for (const c of res.headers.getSetCookie()) { const [, k, v] = c.match(/^([^=]+)=([^;]*)/); this.cookies[k] = v; }
    return { status: res.status, text: await res.text() };
  }
  async open(path) { const r = await this.fetch(path); this.token = r.text.match(/__RequestVerificationToken" type="hidden" value="([^"]+)/)?.[1] ?? this.token; return r; }
  async order(handler, body) {
    const r = await this.fetch('/Order/Create?handler=' + handler, { method: 'POST', headers: { 'Content-Type': 'application/json', RequestVerificationToken: this.token ?? '' }, body: JSON.stringify(body) });
    try { r.data = JSON.parse(r.text); } catch { }
    assert(r.status < 300, `${handler}: ${r.status} ${r.text.slice(0, 200)}`);
    return r.data;
  }
}

const run = Date.now(), password = 'Aa1!' + randomUUID();
async function signUp(firstName, servicer = false) {
  const email = `${firstName}.${run}@example.test`.toLowerCase();
  await ok('POST', 'auth/register', { body: { firstName, lastName: 'Wallet', email, phone: '9800000000', password, servicer } });
  return { email, token: (await ok('POST', 'auth/login', { body: { email, password } })).token };
}

let admin, before;
try {
  for (let i = 0; ; i++) {
    try { await fetch(base + '/Privacy'); break; } catch { if (i > 60) throw Error('The site did not start:\n' + log.slice(-2000)); await sleep(500); }
  }
  admin = { token: (await ok('POST', 'auth/login', { body: { email: adminEmail, password: adminPassword } })).token };
  before = { wallet: await ok('GET', 'admin/wallet/settings', admin), fees: await ok('GET', 'admin/settings', admin), rewards: await ok('GET', 'admin/rewards', admin) };

  const [rina, wash, other] = [await signUp('Rina'), await signUp('Wash', true), await signUp('Other', true)];
  for (const l of [wash, other]) {
    l.id = (await ok('GET', `admin/clients?type=laundry&search=${l.email}`, admin))[0].id;
    await ok('POST', `admin/clients/${l.id}`, { ...admin, body: { active: true, premium: true, marginPercent: l === wash ? 0 : 10 } });
  }
  const shopId = (await ok('POST', 'shop', { token: wash.token, body: { name: `Wallet Wash ${run}`, area: 'Testville', phone: '9800000000', open: true } })).id;
  const visible = async () => (await ok('GET', `shops?search=${run}`, rina)).some(s => s.id === shopId);
  assert(await visible(), 'while the wallet is off every open shop is shown');

  // Settings
  const rules = { on: true, coinsPerRupee: 100, maxCoinRupeesPerDay: 2, minTopUp: 50, maxTopUp: 5000 };
  await refused(403, 'GET', 'admin/wallet/settings', rina);
  await refused(403, 'POST', 'admin/wallet/settings', { ...wash, body: rules });
  for (const bad of [{ coinsPerRupee: 0 }, { maxCoinRupeesPerDay: -1 }, { minTopUp: 0 }, { minTopUp: 600, maxTopUp: 500 }, { on: null }])
    await refused(400, 'POST', 'admin/wallet/settings', { ...admin, body: { ...rules, ...bad } });
  await ok('POST', 'admin/settings', { ...admin, body: { platformFee: 3, deliveryFee: 100, marginPercent: 0, vendorFee: 0 } });
  const saved = await ok('POST', 'admin/wallet/settings', { ...admin, body: rules });
  assert.equal(saved.on, true); assert.equal(saved.fee, 3);
  step('wallet settings: limits, admin only');

  // An empty wallet: no new orders
  let w = await ok('GET', 'shop/wallet', wash);
  assert.equal(w.balance, 0); assert.equal(w.canTakeOrders, false); assert.equal(w.ordersLeft, 0); assert.equal(w.topUpReady, true);
  assert.equal(await visible(), false, 'customers no longer see the shop');
  await refused(404, 'GET', 'catalog?shop=' + shopId, rina);
  const dash = await ok('GET', 'shop/dashboard', wash);
  assert.equal(dash.wallet.canTakeOrders, false); assert.equal(dash.newOrders, 0);
  await refused(403, 'GET', 'shop/wallet', rina);
  await refused(403, 'POST', 'admin/wallet/adjust', { ...wash, body: { laundryId: wash.id, amount: 100, note: 'mine' } });
  step('an empty wallet: shop hidden, no new orders');

  // Money in by hand, then orders
  await refused(400, 'POST', 'admin/wallet/adjust', { ...admin, body: { laundryId: wash.id, amount: 10, note: '' } });
  const rinaId = (await ok('GET', `admin/clients?type=customer&search=${rina.email}`, admin))[0].id;
  await refused(404, 'POST', 'admin/wallet/adjust', { ...admin, body: { laundryId: rinaId, amount: 10, note: 'a customer' } });
  assert.equal((await ok('POST', 'admin/wallet/adjust', { ...admin, body: { laundryId: wash.id, amount: 10, note: 'Cash at the office' } })).balance, 10);
  assert(await visible());
  const catalog = await ok('GET', 'catalog?shop=' + shopId, rina);
  const shirt = catalog.items.find(i => i.name === 'Shirt' && i.service === 'Wash & clean');
  const address = await ok('POST', 'addresses', { ...rina, body: { street: '1 Test', city: 'Testville', state: 'SK', pincode: '737101', contactPhone: '9800000000' } });
  const slots = await ok('GET', 'slots', rina);
  const pickup = slots.pickup[0], delivery = slots.delivery.find(s => new Date(s.from) - new Date(pickup.to) >= catalog.turnaroundHours * 36e5);
  const place = () => ok('POST', 'orders', { ...rina, body: { id: randomUUID(), shopId, lines: [{ priceId: shirt.id, count: 2 }], addressId: address.id, pickupFrom: pickup.from, deliveryFrom: delivery.from, useCoins: false } });
  const placed = [await place(), await place(), await place(), await place()];
  const accepts = await Promise.all(placed.map(o => call('POST', `jobs/${o.id}/accept`, wash)));
  assert.equal(accepts.filter(r => r.status === 200).length, 3, '₹10 pays for three ₹3 orders, even when accepted all at once');
  const low = accepts.find(r => r.status === 409);
  assert.equal(low.data.code, 'wallet-low'); assert.match(low.data.message, /₹1\b.*₹3/);
  w = await ok('GET', 'shop/wallet', wash);
  assert.equal(w.balance, 1); assert.equal(w.canTakeOrders, false);
  assert.equal(w.entries.filter(e => e.kind === 'OrderFee').length, 3);
  assert.deepEqual(await ok('GET', 'jobs?view=available', wash), []);
  assert.equal((await ok('GET', 'jobs/new', wash)).count, 0, 'no new-order alerts in the app either');
  const leftOver = placed.find((o, i) => accepts[i].status === 409);
  await refused(409, 'POST', `jobs/${leftOver.id}/accept`, wash);
  assert.equal((await ok('GET', 'shop/wallet', wash)).balance, 1, 'a refused accept takes nothing');
  step('the fee is taken when an order is accepted, never below zero');

  // Cancelled after accepting: the fee comes back once
  const taken = placed.filter((o, i) => accepts[i].status === 200);
  await ok('POST', `orders/${taken[0].id}/cancel`, rina);
  await refused(409, 'POST', `orders/${taken[0].id}/cancel`, rina);
  w = await ok('GET', 'shop/wallet', wash);
  assert.equal(w.balance, 4); assert.equal(w.entries.filter(e => e.kind === 'FeeReturned').length, 1); assert.equal(w.ordersLeft, 1);
  await ok('POST', `jobs/${leftOver.id}/accept`, wash);
  assert.equal((await ok('GET', 'shop/wallet', wash)).balance, 1);
  step('a cancelled order gives the fee back, once');

  // Counter orders also cost the fee
  const ready = (await ok('GET', 'shop/slots', wash))[0];
  const walkIn = { ...wash, body: { id: randomUUID(), firstName: 'Walk', lastName: 'In', phone: '97' + String(run).slice(-8), lines: [{ priceId: shirt.id, count: 1 }], readyFrom: ready.from } };
  assert.equal((await refused(409, 'POST', 'shop/orders', walkIn)).code, 'wallet-low');
  step('a counter order needs the fee too');

  // Coins into the wallet
  await ok('POST', 'admin/rewards', { ...admin, body: { ...before.rewards, on: true, prizes: [300, 400] } });
  // The wheel also has misses, about one spin in two: the coin checks need a win.
  const won = (await ok('POST', 'wallet/spin', wash)).coins;
  if (won >= 300) {
  w = await ok('GET', 'shop/wallet', wash);
  assert.equal(w.coins, won); assert.equal(w.coinRupeesNow, 2, 'the daily cap of ₹2 limits it');
  assert.equal((await refused(409, 'POST', 'shop/wallet/convert', { ...wash, body: { rupees: 3 } })).code, 'coin-cap');
  await refused(400, 'POST', 'shop/wallet/convert', { ...wash, body: { rupees: 0 } });
  const converts = await Promise.all([1, 2, 3].map(() => call('POST', 'shop/wallet/convert', { ...wash, body: { rupees: 1 } })));
  assert.equal(converts.filter(r => r.status === 200).length, 2, 'the cap holds when tapped at once');
  w = await ok('GET', 'shop/wallet', wash);
  assert.equal(w.balance, 3); assert.equal(w.coins, won - 200); assert.equal(w.coinRupeesLeftToday, 0); assert.equal(w.canTakeOrders, true);
  assert.equal((await ok('GET', 'wallet', wash)).entries[0].kind, 'Converted');
  await ok('POST', 'admin/wallet/settings', { ...admin, body: { ...rules, maxCoinRupeesPerDay: 100, coinsPerRupee: 1000 } });
  assert.equal((await refused(409, 'POST', 'shop/wallet/convert', { ...wash, body: { rupees: 1 } })).code, 'few-coins');
  await ok('POST', 'admin/wallet/settings', { ...admin, body: rules });
  step('coins: own rate, daily cap, separate from the wallet, never spent twice');
  } else {
    await ok('POST', 'admin/wallet/adjust', { ...admin, body: { laundryId: wash.id, amount: 2, note: 'Spin missed' } });
    await ok('POST', 'admin/wallet/settings', { ...admin, body: rules });
    step('coins skipped: the spin landed on a miss (run again to check them)');
  }

  // Top-up through Razorpay's checkout inside the app
  await refused(400, 'POST', 'shop/wallet/topup', { ...wash, body: { amount: 49 } });
  await refused(400, 'POST', 'shop/wallet/topup', { ...wash, body: { amount: 5001 } });
  const top = await ok('POST', 'shop/wallet/topup', { ...wash, body: { amount: 100 } });
  assert.match(top.id, /^order_/); assert.equal(orders.get(top.id).amount, 10000);
  assert.deepEqual([top.checkout.key, top.checkout.order, top.checkout.amount, top.checkout.currency], ['rzp_test_local', top.id, 10000, 'INR']);
  assert.match(top.checkout.prefill.contact ?? '+910000000000', /^\+\d{12,15}$/, 'a phone, when there is one, goes as +91 and ten digits');
  assert.equal((await ok('POST', `shop/wallet/topup/${top.id}/check`, wash)).status, 'Waiting');
  await refused(404, 'POST', `shop/wallet/topup/${top.id}/check`, other);
  payOrder(top.id);
  const checks = await Promise.all([1, 2, 3].map(() => ok('POST', `shop/wallet/topup/${top.id}/check`, wash)));
  assert(checks.every(c => c.status === 'Paid'));
  assert.equal((await ok('GET', 'shop/wallet', wash)).balance, 103, 'added once');
  const short = await ok('POST', 'shop/wallet/topup', { ...wash, body: { amount: 200 } });
  payOrder(short.id, 10000);
  assert.equal((await ok('POST', `shop/wallet/topup/${short.id}/check`, wash)).status, 'Waiting', 'part payments are not counted');
  const later = await ok('POST', 'shop/wallet/topup', { ...wash, body: { amount: 50 } });
  payOrder(later.id, undefined, 'authorized');
  assert.equal((await ok('GET', 'shop/wallet', wash)).balance, 153, 'a paid top-up counts when the wallet is next opened');
  assert.equal(orders.get(later.id).payments[0].status, 'captured', 'an authorized payment is collected first');
  step('top-up: limits, own top-ups only, paid once, part payments ignored, authorized ones collected');

  // Report: fees paid from the wallet are no longer owed
  const job = taken[1], pin = (await ok('GET', `orders/${job.id}`, rina)).deliveryPin;
  await ok('POST', `jobs/${job.id}/tags`, { token: wash.token }); // tags come before cleaning
  for (const from of ['ForPickup', 'PickedUp', 'Washing', 'Ready', 'InDelivery']) await ok('POST', `jobs/${job.id}/advance`, { token: wash.token, body: { from, pin, skipScan: true } });
  const d = new Date(), today = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  const report = await ok('GET', `report?from=${today}&to=${today}`, wash);
  assert.equal(report.platformFees, 3); assert(Math.abs(report.due - (job.amount - report.earnings - 3)) < 0.01);
  step('reports: fees paid from the wallet are not owed again');

  // An order paid online: no wallet fee. The laundry's share goes to its wallet, or through Route once an account is linked.
  const web = new Browser();
  await web.open('/Identity/Account/Login');
  await web.fetch('/Identity/Account/Login', { method: 'POST', body: new URLSearchParams({ 'Input.Email': rina.email, 'Input.Password': password, 'Input.RememberMe': 'false', __RequestVerificationToken: web.token }) });
  const page = (await web.open('/Order/Create')).text;
  const price = [...page.matchAll(/id="p_([0-9a-f-]+)" data-id="[^"]+" data-amount="([\d.]+)" data-name="([^"]*)"/g)].find(m => m[3] === 'Shirt');
  const home = (await web.order('AddAddress', { street: '1 Web', city: 'Gangtok', state: 'SK', pincode: '737101', countryCode: 'IN' })).id;
  const webOrder = async () => {
    const id = (await web.order('NewOrder', [{ orderId: null, priceId: price[1], itemCount: 2 }])).orderId;
    await web.order('UpdateOrderStatus', { orderId: id, addressId: home });
    const checkout = await web.order('CreatePayment', { orderId: id });
    const paymentId = 'pay_' + randomUUID().slice(0, 14);
    orders.get(checkout.orderId).payments.push({ id: paymentId, order_id: checkout.orderId, amount: checkout.orderAmount, status: 'authorized', currency: 'INR' });
    assert((await web.order('PaymentCallback', { orderId: id, isSuccess: true, razorPayPaymentId: paymentId, razorPaySignature: 'x' })).paid);
    const balance = (await ok('GET', 'shop/wallet', wash)).balance;
    await ok('POST', `jobs/${id}/accept`, wash);
    assert.equal((await ok('GET', 'shop/wallet', wash)).balance, balance, 'paid online: the platform already has its fee');
    await ok('POST', `jobs/${id}/tags`, { token: wash.token }); // tags come before cleaning
    let job;
    for (const from of ['ForPickup', 'PickedUp', 'Washing', 'Ready', 'InDelivery']) job = await ok('POST', `jobs/${id}/advance`, { token: wash.token, body: { from, skipScan: true } });
    assert.equal(job.status, 'Completed');
    return { id, paymentId, job, balance };
  };
  const find = async (id) => (await ok('GET', 'admin/wallet/transfers', admin)).transfers.find(t => t.orderId === id);

  const first = await webOrder();
  const credited = await ok('GET', 'shop/wallet', wash);
  assert.equal(credited.balance, first.balance + first.job.earnings, 'no linked account: the share goes to the wallet');
  assert.equal(credited.entries[0].kind, 'OnlineEarning');
  assert.equal(await find(first.id), undefined, 'and nothing is queued for Route');
  await sleep(1500);
  assert.equal(transferPosts, 0);
  step('paid online, no linked account: the share lands in the wallet, to withdraw');

  await refused(403, 'GET', 'admin/wallet/transfers', wash);
  await refused(400, 'POST', `admin/wallet/route/${wash.id}`, { ...admin, body: { account: 'bank 1234' } });
  await ok('POST', `admin/wallet/route/${wash.id}`, { ...admin, body: { account: 'acc_TestWash123' } });
  loseNextTransferAnswer = true;
  const second = await webOrder();
  let t;
  for (let i = 0; i < 20 && (t = await find(second.id))?.status !== 'Sent'; i++) await sleep(500);
  assert.equal(t?.status, 'Sent', JSON.stringify(t));
  assert.equal(transferPosts, 1, 'a transfer whose answer was lost is found, not sent again');
  const sent = transfers.get(second.paymentId);
  assert.equal(sent.length, 1); assert.equal(sent[0].recipient, 'acc_TestWash123'); assert.equal(sent[0].amount, Math.round(second.job.earnings * 100));
  assert.equal(sent[0].notes.order, second.id);
  assert.equal((await ok('GET', 'shop/wallet', wash)).balance, second.balance, 'sent through Route, so not into the wallet too');
  step('paid online: no wallet fee, the laundry share goes to its linked account once');

  // A laundry fee and a margin: on a cash order they come from the wallet with the platform fee; walk-ins pay no margin
  await ok('POST', 'admin/settings', { ...admin, body: { platformFee: 3, deliveryFee: 100, marginPercent: 0, vendorFee: 2 } });
  assert.equal((await ok('GET', 'admin/settings', admin)).vendorFee, 2);
  await ok('POST', `admin/clients/${wash.id}`, { ...admin, body: { active: true, premium: true, marginPercent: 10 } });
  await ok('POST', 'admin/wallet/settings', { ...admin, body: rules });
  const toHundred = 100 - (await ok('GET', 'shop/wallet', wash)).balance;
  if (toHundred !== 0) await ok('POST', 'admin/wallet/adjust', { ...admin, body: { laundryId: wash.id, amount: toHundred, note: 'test' } });
  const cashOrder = await place();
  await ok('POST', `jobs/${cashOrder.id}/accept`, wash);
  const cashJob = await ok('GET', `jobs/${cashOrder.id}`, wash);
  assert(Math.abs(cashJob.margin - cashJob.clothes * 0.1) < 0.01, JSON.stringify(cashJob));
  assert.equal(cashJob.vendorFee, 2);
  assert(Math.abs(cashJob.earnings - (cashJob.amount - 3 - cashJob.margin - 2)) < 0.01);
  w = await ok('GET', 'shop/wallet', wash);
  assert.deepEqual(w.entries.filter(e => e.order === cashJob.number).map(e => [e.kind, e.amount]).sort(),
    [['LaundryFee', -2], ['MarginTaken', -cashJob.margin], ['OrderFee', -3]]);
  assert(Math.abs(w.balance - (100 - 5 - cashJob.margin)) < 0.01);
  step('cash order: platform fee, laundry fee and margin come from the wallet');

  await ok('POST', `orders/${cashOrder.id}/cancel`, rina);
  w = await ok('GET', 'shop/wallet', wash);
  assert.equal(w.balance, 100); assert.equal(w.entries.filter(e => e.order === cashJob.number && e.kind === 'FeeReturned').length, 3);
  step('a cancelled cash order gives all three back');

  await ok('POST', 'admin/wallet/adjust', { ...admin, body: { laundryId: wash.id, amount: -94, note: 'test' } });
  const tooBig = await place();
  const notEnough = await refused(409, 'POST', `jobs/${tooBig.id}/accept`, wash);
  assert.equal(notEnough.code, 'wallet-low'); assert.match(notEnough.message, /₹6\b.*needs ₹/);
  assert.equal((await ok('GET', 'shop/wallet', wash)).balance, 6, 'a refused accept takes nothing');
  step('the margin has to fit in the wallet too');

  const walkInMargin = { ...wash, body: { id: randomUUID(), firstName: 'Walk', lastName: 'Margin', phone: '96' + String(run).slice(-8), lines: [{ priceId: shirt.id, count: 1 }], readyFrom: (await ok('GET', 'shop/slots', wash))[0].from } };
  await ok('POST', 'shop/orders', walkInMargin);
  const walkInNumber = 'ELS-' + walkInMargin.body.id.replace(/-/g, '').slice(0, 6).toUpperCase();
  w = await ok('GET', 'shop/wallet', wash);
  assert.deepEqual(w.entries.filter(e => e.order === walkInNumber).map(e => [e.kind, e.amount]).sort(), [['LaundryFee', -2], ['OrderFee', -3]]);
  assert.equal(w.balance, 1);
  step('walk-in: the platform fee and laundry fee, no margin');

  // Off again: everyone gets orders
  await ok('POST', 'admin/wallet/adjust', { ...admin, body: { laundryId: other.id, amount: -1, note: 'test' } });
  await ok('POST', 'admin/wallet/settings', { ...admin, body: { ...rules, on: false } });
  assert.equal((await ok('GET', 'shop/wallet', other)).canTakeOrders, true);
  await refused(409, 'POST', 'shop/wallet/topup', { ...other, body: { amount: 100 } });
  step('wallet off: no limits');

  const unexpected = log.split('\n').filter(l => /Unhandled|DbUpdate|fail:/.test(l));
  assert.deepEqual(unexpected, []);
  console.log('All checks passed.');
} catch (e) { console.error(e); console.error(log.split('\n').filter(l => /fail:|xception/.test(l)).slice(-12).join('\n')); process.exitCode = 1; }
finally {
  if (admin && before) {
    await call('POST', 'admin/wallet/settings', { ...admin, body: { on: before.wallet.on, coinsPerRupee: before.wallet.coinsPerRupee, maxCoinRupeesPerDay: before.wallet.maxCoinRupeesPerDay, minTopUp: before.wallet.minTopUp, maxTopUp: before.wallet.maxTopUp } });
    await call('POST', 'admin/settings', { ...admin, body: { platformFee: before.fees.platformFee, deliveryFee: before.fees.deliveryFee, marginPercent: before.fees.marginPercent, vendorFee: before.fees.vendorFee ?? 0 } });
    await call('POST', 'admin/rewards', { ...admin, body: before.rewards });
  }
  if (!process.argv.includes('--keep')) stop();
}
