// Checks who can see and change website orders, and that payments can't be faked.
// Usage: dotnet build ELaundry.Web, then node tests/website-orders.mjs [--keep]
// Starts its own copy of the site on port 5276 with a pretend Razorpay on 5277, so no real payment service is used.
// It creates throwaway @example.test customers and a few orders in the local database. --keep leaves both running.
import assert from 'node:assert/strict';
import { randomUUID, randomBytes } from 'node:crypto';
import { spawn } from 'node:child_process';
import { createServer } from 'node:http';

const base = 'http://localhost:5276';
const step = (s) => console.log('ok  ' + s);

// ---- pretend Razorpay ----
const secret = randomBytes(12).toString('hex');
const orders = new Map(); // id -> { amount, payments }
let gatewayDown = false, captures = 0;
const gateway = createServer(async (req, res) => {
  let body = ''; for await (const c of req) body += c;
  const send = (status, data) => { res.writeHead(status, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(data)); };
  if (req.url === '/test/pay') { const p = JSON.parse(body); pay(p.order, p); return send(200, {}); } // for checks in a browser
  if (gatewayDown) return send(500, {});
  if (req.headers.authorization !== 'Basic ' + Buffer.from('rzp_test_local:' + secret).toString('base64')) return send(401, {});
  const [, , kind, id, action] = req.url.split('/');
  if (kind === 'orders' && !id) {
    const order = { id: 'order_' + randomUUID(), amount: JSON.parse(body).amount, payments: [] };
    orders.set(order.id, order);
    return send(200, { id: order.id, amount: order.amount, currency: 'INR', status: 'created' });
  }
  if (kind === 'payments' && action === 'capture') {
    const p = [...orders.values()].flatMap(o => o.payments).find(p => p.id === id);
    if (p.amount !== JSON.parse(body).amount) return send(400, {});
    captures++; p.status = 'captured'; return send(200, p);
  }
  const order = orders.get(id);
  if (!order) return send(404, {});
  if (action === 'payments') return send(200, { items: order.payments });
  send(200, { id, amount: order.amount, currency: 'INR', status: 'created' });
}).listen(5277);
function pay(orderId, { amount = orders.get(orderId).amount, status = 'authorized', currency = 'INR' } = {}) {
  orders.get(orderId).payments.push({ id: 'pay_' + randomUUID(), order_id: orderId, amount, status, currency });
}

// ---- the site ----
const site = spawn('dotnet', ['bin/Debug/net8.0/ELaundry.Web.dll'], {
  cwd: new URL('../ELaundry.Web/', import.meta.url),
  env: { ...process.env, ASPNETCORE_ENVIRONMENT: 'Development', ASPNETCORE_URLS: base, Razorpay__ApiUrl: 'http://localhost:5277', Razorpay__API_Key: 'rzp_test_local', Razorpay__Secret: secret },
});
let log = ''; site.stdout.on('data', d => log += d); site.stderr.on('data', d => log += d);
const stop = () => { site.kill(); gateway.close(); gateway.closeAllConnections(); };

class Browser {
  cookies = {};
  async fetch(path, options = {}) {
    const res = await fetch(base + path, { redirect: 'manual', ...options, headers: { ...options.headers, cookie: Object.entries(this.cookies).map(([k, v]) => `${k}=${v}`).join('; ') } });
    for (const c of res.headers.getSetCookie()) { const [, k, v] = c.match(/^([^=]+)=([^;]*)/); this.cookies[k] = v; }
    return { status: res.status, text: await res.text(), location: res.headers.get('location') };
  }
  async open(path) { const r = await this.fetch(path); this.token = r.text.match(/__RequestVerificationToken" type="hidden" value="([^"]+)/)?.[1] ?? this.token; return r; }
  async post(path, body) {
    const r = await this.fetch(path, { method: 'POST', headers: { 'Content-Type': 'application/json', RequestVerificationToken: this.token ?? '' }, body: JSON.stringify(body) });
    try { r.data = JSON.parse(r.text); } catch { }
    return r;
  }
  order(handler, body) { return this.post('/Order/Create?handler=' + handler, body); }
  async details(id) { const r = await this.fetch('/Order/Create?handler=GetOrderDetails&orderId=' + id); return { status: r.status, text: r.text, data: r.status === 200 ? JSON.parse(r.text) : null }; }
}

const run = Date.now(), password = 'Aa1!' + randomUUID();
async function customer(name) {
  const email = `${name}.${run}@example.test`.toLowerCase();
  const r = await fetch(base + '/api/mobile/auth/register', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ firstName: name, lastName: 'Web', email, phone: '9800000000', password, servicer: false }) });
  assert(r.ok, await r.text());
  const b = new Browser(); await b.open('/Identity/Account/Login');
  const signIn = await b.fetch('/Identity/Account/Login', { method: 'POST', body: new URLSearchParams({ 'Input.Email': email, 'Input.Password': password, 'Input.RememberMe': 'false', __RequestVerificationToken: b.token }) });
  assert.equal(signIn.status, 302, 'sign in');
  return Object.assign(b, { email, page: (await b.open('/Order/Create')).text });
}

try {
  for (let i = 0; ; i++) {
    try { await fetch(base + '/Privacy'); break; } catch { if (i > 60) throw Error('The site did not start:\n' + log.slice(-2000)); await new Promise(r => setTimeout(r, 500)); }
  }
  const [ana, eve] = [await customer('Wana'), await customer('Weve')];
  const prices = [...ana.page.matchAll(/id="p_([0-9a-f-]+)" data-id="[^"]+" data-amount="([\d.]+)" data-name="([^"]*)"/g)].map(m => ({ id: m[1], amount: +m[2], name: m[3] }));
  assert(prices.length > 50);
  const fee = +ana.page.match(/Platform fees: <span[^>]*>([\d.]+)/)[1] + +ana.page.match(/Pickup Cost: <span[^>]*>([\d.]+)/)[1];
  const [shirt, saree] = [prices.find(p => p.name === 'Shirt'), prices.find(p => p.name === 'Saree')];
  const line = (p, itemCount = 1, orderId = null, extra) => ({ orderId, priceId: p.id, itemCount, ...extra });
  const address = { street: '1 </script><b>Lane', city: 'Gangtok', state: 'SK', pincode: '737101', countryCode: 'IN' };
  const newAddress = async (b) => { const r = await b.order('AddAddress', address); assert.equal(r.status, 200, r.text); return r.data.id; };
  const place = async (b, lines) => { const r = await b.order('NewOrder', lines); assert.equal(r.status, 200, r.text); return r.data.orderId; };
  const [anaHome, eveHome] = [await newAddress(ana), await newAddress(eve)];

  // Prices
  const id = await place(ana, [line(shirt, 2, null, { amount: 1, itemPrice: 1 }), line(saree)]);
  let order = (await ana.details(id)).data;
  const total = shirt.amount * 2 + saree.amount + fee;
  assert.equal(order.Amount, total, 'the sent price is ignored');
  assert.deepEqual(order.Items.map(i => i.Name).sort(), ['Saree', 'Shirt']);
  for (const bad of [[], null, [line(shirt, 0)], [line(shirt, -5)], [line(shirt, 101)], [line(shirt, 1.5)], [line({ id: randomUUID() })], [line(shirt), line(shirt)], [line(shirt), line(saree, 1, id)]])
    assert.equal((await ana.order('NewOrder', bad)).status, 400, JSON.stringify(bad));
  for (const twin of prices.filter(p => prices.some(q => q !== p && q.name === p.name)).slice(0, 4)) {
    const d = (await ana.details(await place(ana, [line(twin)]))).data;
    assert.equal(d.Amount, twin.amount + fee, 'items with the same name keep their own price');
    assert.equal(d.Items[0].PriceId, twin.id);
  }
  step('order total comes from the price list, bad counts and unknown items refused');

  // Other people's orders
  assert.equal((await new Browser().fetch('/Order/Create?handler=GetOrderDetails&orderId=' + id)).status, 302, 'sign in first');
  assert(!/password|securitystamp/i.test((await ana.details(id)).text), 'no account data in the order');
  assert(!/passwordhash|securitystamp/i.test((await ana.open('/Order/Create')).text), 'no account data in the page');
  assert(!(await ana.open('/Order/Create')).text.includes('1 </script>'), 'an address cannot end the script');
  assert.equal((await eve.details(id)).status, 404);
  assert.equal((await eve.order('NewOrder', [line(shirt, 1, id)])).status, 404);
  assert.equal((await eve.order('UpdateOrderStatus', { orderId: id, addressId: eveHome })).status, 404);
  assert.equal((await eve.order('CreatePayment', { orderId: id })).status, 404);
  assert.equal((await eve.order('PaymentCallback', { orderId: id, isSuccess: true })).status, 404);
  assert.equal((await eve.details(randomUUID())).status, 404);
  assert.equal((await ana.details(id)).data.Amount, total);
  step("someone else's order can't be seen, changed or paid");

  // Other people's addresses
  const saved = '/Identity/Account/Manage/SavedAddress';
  assert.equal((await ana.order('UpdateOrderStatus', { orderId: id, addressId: eveHome })).status, 400);
  assert.equal((await eve.post(saved + '?handler=Edit', { ...address, id: anaHome, street: 'Stolen' })).status, 404);
  assert.equal((await eve.post(saved + '?handler=Delete', { id: anaHome })).status, 400);
  assert((await ana.open(saved)).text.includes(anaHome) && !(await ana.open(saved)).text.includes('Stolen'));
  assert.equal((await ana.post(saved + '?handler=Edit', { ...address, id: anaHome, street: '2 New Lane' })).status, 200);
  assert.equal((await ana.post(saved + '?handler=Edit', { ...address, id: null, street: '3 Extra Lane' })).status, 200);
  const page = (await ana.open(saved)).text;
  assert(page.includes('2 New Lane') && page.includes('3 Extra Lane'));
  const extra = page.match(/data-id="([^"]+)"\s+data-street="3 Extra Lane"/)[1];
  assert.equal((await ana.post(saved + '?handler=Delete', { id: extra })).status, 200);
  assert(!(await ana.open(saved)).text.includes('3 Extra Lane'));
  step("addresses: only your own can be used, edited or deleted");

  // Payment
  const status = async (b, orderId) => (await b.open('/Identity/Account/Manage/OrdersList?orderId=' + orderId)).text.match(/fa fa-[^>]*><\/i>\s*([^<]+?)\s*<\/span>\s*<b>Order/)[1];
  assert.equal((await ana.order('CreatePayment', { orderId: id })).status, 400, 'address first');
  assert.equal((await ana.order('UpdateOrderStatus', { orderId: id, addressId: anaHome })).status, 200);
  let checkout = (await ana.order('CreatePayment', { orderId: id, amount: 1 })).data;
  assert.equal(checkout.orderAmount, total * 100, 'the sent amount is ignored');
  assert.equal(checkout.key, 'rzp_test_local');
  assert(!JSON.stringify(checkout).includes(secret));
  assert.equal((await ana.order('CreatePayment', { orderId: id })).data.orderId, checkout.orderId, 'trying again reuses the payment request');
  const callback = (extra) => ana.order('PaymentCallback', { orderId: id, isSuccess: true, razorPayPaymentId: 'pay_fake', razorPaySignature: 'fake', ...extra });
  assert.equal((await callback()).data.paid, false, 'a claim without a payment');
  assert.equal(await status(ana, id), 'Payment Pending');
  pay(checkout.orderId, { status: 'failed' });
  assert.equal((await callback({ isSuccess: false, code: 'BAD', paymentFailureReason: 'declined' })).data.paid, false);
  assert.equal(await status(ana, id), 'Payment Failed');
  pay(checkout.orderId, { amount: 100 }); pay(checkout.orderId, { currency: 'USD' });
  assert.equal((await callback()).data.paid, false, 'too little, or another currency');
  step('faked, failed and too small payments are not accepted');

  // Changing the clothes after opening the payment window
  await place(ana, [line(shirt, 1, id)]);
  await ana.order('UpdateOrderStatus', { orderId: id, addressId: anaHome });
  const old = checkout.orderId;
  checkout = (await ana.order('CreatePayment', { orderId: id })).data;
  assert.notEqual(checkout.orderId, old);
  assert.equal(checkout.orderAmount, (shirt.amount + fee) * 100);
  gatewayDown = true;
  assert.equal((await callback()).data.paid, false);
  assert.equal((await ana.order('CreatePayment', { orderId: id })).status, 503);
  assert.equal((await ana.order('NewOrder', [line(saree, 1, id)])).status, 503, 'no change while a payment may be on its way');
  gatewayDown = false;
  orders.delete(checkout.orderId); // as after changing from test to live keys
  checkout = (await ana.order('CreatePayment', { orderId: id })).data;
  assert.equal(checkout.orderAmount, (shirt.amount + fee) * 100, 'a payment request from other keys is replaced');
  pay(checkout.orderId);
  const same = await Promise.all([callback(), callback(), callback(), ana.open('/')]);
  assert(same.slice(0, 3).every(r => r.data.paid));
  assert.equal(await status(ana, id), 'On your way for Pick-up');
  assert(captures >= 1, 'the money is collected, not only reserved');
  assert((await ana.open('/Identity/Account/Manage/OrdersList?orderId=' + id)).text.includes('Paid on'));
  step('a real payment is collected and places the order once');

  // After payment
  assert.equal((await ana.order('NewOrder', [line(saree, 1, id)])).status, 409);
  assert.equal((await ana.order('UpdateOrderStatus', { orderId: id, addressId: anaHome })).status, 409);
  assert.equal((await ana.order('CreatePayment', { orderId: id })).status, 409);
  await callback({ isSuccess: false });
  assert.equal(await status(ana, id), 'On your way for Pick-up', 'a later failure report changes nothing');
  step('a paid order is fixed');

  // The browser closed right after paying
  const lost = await place(eve, [line(saree)]);
  await eve.order('UpdateOrderStatus', { orderId: lost, addressId: eveHome });
  pay((await eve.order('CreatePayment', { orderId: lost })).data.orderId, { status: 'captured' });
  const home = (await eve.open('/')).text;
  assert(home.includes('Recent Orders') && home.includes('Saree') && home.includes('Paid on'));
  assert.equal(await status(eve, lost), 'On your way for Pick-up');
  step('a payment whose result never came back is found on the home page');

  const unexpected = log.split('\n').filter(l => /Unhandled|DbUpdate|Could not load/.test(l));
  assert.deepEqual(unexpected, []);
  console.log('All checks passed.');
} catch (e) { console.error(e); console.error(log.split('\n').filter(l => /fail:|xception/.test(l)).slice(-12).join('\n')); process.exitCode = 1; }
finally { if (!process.argv.includes('--keep')) stop(); }
