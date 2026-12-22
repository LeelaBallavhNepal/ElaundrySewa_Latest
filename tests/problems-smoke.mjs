// Checks "Report a problem" on orders: who may report and see what, photos, replies, statuses and notifications.
// Usage: node tests/problems-smoke.mjs <adminEmail> <adminPassword> [baseUrl]
// Runs against a local server (Development settings). Creates throwaway @example.test accounts and orders.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

const [adminEmail, adminPassword, base = 'http://localhost:5176'] = process.argv.slice(2);
assert(adminEmail && adminPassword, 'Usage: node tests/problems-smoke.mjs <adminEmail> <adminPassword>');
assert(/^http:\/\/localhost[:/]/.test(base), 'Run this against localhost only.');

async function call(method, path, { token, body, form } = {}) {
  const res = await fetch(`${base}/api/mobile/${path}`, {
    method,
    headers: { ...(token && { Authorization: `Bearer ${token}` }), ...(body && { 'Content-Type': 'application/json' }) },
    body: form ?? (body && JSON.stringify(body)),
  });
  const type = res.headers.get('content-type') ?? '';
  const data = type.includes('json') ? await res.json() : type.startsWith('image/') ? Buffer.from(await res.arrayBuffer()) : await res.text();
  return { status: res.status, data, type };
}
const ok = async (...a) => { const r = await call(...a); assert(r.status < 300, `${a[0]} ${a[1]}: ${r.status} ${JSON.stringify(r.data)}`); return r.data; };
const step = (s) => console.log('ok  ' + s);

// The smallest PNG there is: one transparent pixel.
const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==', 'base64');
const photo = (bytes = png, name = 'stain.png') => { const f = new FormData(); f.append('photo', new Blob([bytes], { type: 'image/png' }), name); return f; };

const run = Date.now();
const password = 'Aa1!' + randomUUID();
async function signUp(firstName, servicer = false) {
  const p = { firstName, lastName: 'Test', email: `${firstName}.${run}@example.test`.toLowerCase(), phone: '9800000000', password, servicer };
  await ok('POST', 'auth/register', { body: p });
  return { ...p, token: (await ok('POST', 'auth/login', { body: { email: p.email, password } })).token };
}
const admin = (await ok('POST', 'auth/login', { body: { email: adminEmail, password: adminPassword } })).token;
async function laundry(name) {
  const p = await signUp(name, true);
  const client = (await ok('GET', `admin/clients?type=laundry&search=${p.email}`, { token: admin }))[0];
  assert.equal((await call('POST', `admin/clients/${client.id}`, { token: admin, body: { active: true, premium: false, marginPercent: 0 } })).status, 204);
  await ok('POST', 'shop', { token: p.token, body: { name: `${name} Wash ${run}`, area: 'Testville', phone: '9800000000', open: true } });
  return { ...p, shop: await ok('GET', 'shop', { token: p.token }) };
}
const notes = async (p) => { const n = await ok('GET', 'notifications', { token: p.token }); return n.items ?? n; };

const [ana, bo, sam, rex] = [await signUp('Ana'), await signUp('Bo'), await laundry('Sam'), await laundry('Rex')];
const address = await ok('POST', 'addresses', { token: ana.token, body: { label: 'Home', street: '1 MG Marg', city: 'Gangtok', state: 'Sikkim', pincode: '737101', contactPhone: '9800000001' } });
const catalog = await ok('GET', `catalog?shop=${sam.shop.id}`, { token: ana.token });
const slots = await ok('GET', 'slots', { token: ana.token });
const pickup = slots.pickup[0];
const delivery = slots.delivery.find((s) => new Date(s.from) - new Date(pickup.to) >= catalog.turnaroundHours * 3600e3);
const order = () => ok('POST', 'orders', { token: ana.token, body: {
  id: randomUUID(), shopId: sam.shop.id, addressId: address.id, pickupFrom: pickup.from, deliveryFrom: delivery.from,
  lines: [{ priceId: catalog.items[0].id, count: 2 }, { priceId: catalog.items[1].id, count: 1 }], preferences: [],
} });
const item = catalog.items[0].name;

// Before a laundry takes the order there is no one to report to.
const placed = await order();
let view = await ok('GET', `orders/${placed.id}/problems`, { token: ana.token });
assert.deepEqual([view.canReport, view.reports], [false, []]);
assert.match(view.cantReport, /cancel/);
await ok('POST', `jobs/${placed.id}/accept`, { token: sam.token });
view = await ok('GET', `orders/${placed.id}/problems`, { token: ana.token });
assert.equal(view.canReport, true);
step('a report needs a laundry on the order');

// Only Ana can report on her order, with a known type and items from the order.
const report = (body, p = ana, id = placed.id) => call('POST', `orders/${id}/problems`, { token: p.token, body });
assert.equal((await report({ type: 'Damaged', note: 'Torn sleeve' }, bo)).status, 404, "another customer's order");
assert.equal((await call('GET', `orders/${placed.id}/problems`, { token: bo.token })).status, 404);
assert.equal((await report({ type: 'Teleported', note: 'Gone to space' })).status, 400);
assert.equal((await report({ type: '2', note: 'Number for a type' })).status, 400);
assert.equal((await report({ type: 'Damaged', note: 'x' })).status, 400, 'a note is needed');
assert.equal((await report({ type: 'Damaged', note: 'Torn sleeve', items: ['Ball gown'] })).status, 400, 'items come from the order');
const made = await ok('POST', `orders/${placed.id}/problems`, { token: ana.token, body: { type: 'Damaged', note: 'The left sleeve came back torn.', items: [item, ` ${item} `] } });
assert.deepEqual([made.status, made.type, made.typeName, made.items, made.order], ['Open', 'Damaged', 'Damaged', [item], placed.number]);
assert.equal(made.customer, null, "the customer's own view doesn't repeat their details");
assert.equal((await report({ type: 'Late', note: 'And it was late too' })).status, 409, 'one open report at a time');
assert((await notes(sam)).some((n) => n.title === `Problem reported on ${placed.number} ⚠️` && /Damaged: The left sleeve/.test(n.body)), 'the laundry is told');
assert((await notes({ token: admin })).some((n) => n.title === `Problem reported on ${placed.number} ⚠️`), 'admins are told');
step('Ana reports a damaged item; the laundry and admins are told');

// Photos: Ana's own, pictures only, at most 4; only the people on the report can open them.
assert.equal((await call('POST', `problems/${made.id}/photos`, { token: bo.token, form: photo() })).status, 404);
assert.equal((await call('POST', `problems/${made.id}/photos`, { token: ana.token, form: photo(Buffer.from('not a picture')) })).status, 400);
let withPhotos;
for (let i = 0; i < 4; i++) withPhotos = await ok('POST', `problems/${made.id}/photos`, { token: ana.token, form: photo() });
assert.equal(withPhotos.photos.length, 4);
assert.equal((await call('POST', `problems/${made.id}/photos`, { token: ana.token, form: photo() })).status, 400, 'no fifth photo');
const photoPath = `problems/${made.id}/photos/${withPhotos.photos[0]}`;
for (const who of [ana, sam, { token: admin }]) {
  const r = await call('GET', photoPath, { token: who.token });
  assert.equal(r.status, 200);
  assert(png.equals(r.data), 'the same picture comes back');
}
for (const who of [bo, rex]) assert.equal((await call('GET', photoPath, { token: who.token })).status, 404);
assert.equal((await call('GET', photoPath)).status, 401);
step('up to 4 photos, seen only by Ana, the laundry and admins');

// The laundry sees it in its list; another laundry doesn't and can't touch it.
const samList = await ok('GET', 'shop/problems', { token: sam.token });
const mineInList = samList.find((r) => r.id === made.id);
assert(mineInList && mineInList.photos.length === 4 && mineInList.customer.name === 'Ana Test', JSON.stringify(mineInList));
assert(!(await ok('GET', 'shop/problems', { token: rex.token })).some((r) => r.id === made.id));
assert.equal((await call('POST', `shop/problems/${made.id}/messages`, { token: rex.token, body: { text: 'Hi' } })).status, 404);
assert.equal((await call('POST', `shop/problems/${made.id}/status`, { token: rex.token, body: { from: 'Open', to: 'Resolved', resolution: 'x' } })).status, 404);
assert.equal((await call('GET', 'shop/problems', { token: ana.token })).status, 403, 'customers have no laundry list');
assert.equal((await call('GET', 'admin/problems', { token: sam.token })).status, 403);
step("the laundry sees the report; other laundries and customers don't");

// Replies go back and forth, and each side is told.
let r = await ok('POST', `shop/problems/${made.id}/messages`, { token: sam.token, body: { text: 'Sorry! Can you bring it to the shop?' } });
assert.deepEqual(r.messages.map((m) => m.role), ['laundry']);
assert((await notes(ana)).some((n) => n.title === `Reply about your report on ${placed.number} 💬` && n.action === 'order'));
r = await ok('POST', `problems/${made.id}/messages`, { token: ana.token, body: { text: 'Yes, tomorrow morning.' } });
assert.deepEqual(r.messages.map((m) => [m.role, m.text]), [['laundry', 'Sorry! Can you bring it to the shop?'], ['customer', 'Yes, tomorrow morning.']]);
assert((await notes(sam)).some((n) => n.title === `New reply on the ${placed.number} report 💬`));
assert.equal((await call('POST', `problems/${made.id}/messages`, { token: bo.token, body: { text: 'Me too' } })).status, 404);
assert.equal((await call('POST', `problems/${made.id}/messages`, { token: ana.token, body: { text: '' } })).status, 400);
step('Ana and the laundry reply to each other');

// Statuses: a stale screen is refused, closing needs a resolution, and Ana is told.
const move = (token, body, path = `shop/problems/${made.id}/status`) => call('POST', path, { token, body });
assert.equal((await move(sam.token, { from: 'Open', to: 'Fixed' })).status, 400);
r = await ok('POST', `shop/problems/${made.id}/status`, { token: sam.token, body: { from: 'Open', to: 'InReview' } });
assert.equal(r.status, 'InReview');
assert((await notes(ana)).some((n) => n.title === "We're looking into your report 🔍"));
assert.equal((await move(sam.token, { from: 'Open', to: 'Resolved', resolution: 'Mended' })).status, 409, 'a stale screen');
assert.equal((await move(sam.token, { from: 'InReview', to: 'Resolved' })).status, 400, 'closing needs a resolution');
const resolution = 'We mended the sleeve and refunded ₹50 in cash at the shop.';
r = await ok('POST', `shop/problems/${made.id}/status`, { token: sam.token, body: { from: 'InReview', to: 'Resolved', resolution } });
assert.deepEqual([r.status, r.resolution], ['Resolved', resolution]);
const told = (await notes(ana)).find((n) => n.title === `Your report on ${placed.number} is resolved ✅`);
assert(told && told.body === resolution && told.orderId === placed.id, JSON.stringify(told));
view = await ok('GET', `orders/${placed.id}/problems`, { token: ana.token });
assert.deepEqual([view.reports[0].status, view.reports[0].resolution, view.canReport], ['Resolved', resolution, true]);
assert.equal((await call('POST', `problems/${made.id}/photos`, { token: ana.token, form: photo() })).status, 409, 'no photos on a closed report');
step('the laundry reviews and resolves it with a note; Ana sees it and is told');

// Admins see every report, open or closed, and can reopen or reject one.
assert(!(await ok('GET', 'admin/problems', { token: admin })).some((x) => x.id === made.id), 'closed reports are not in the open list');
assert((await ok('GET', 'admin/problems?show=closed', { token: admin })).some((x) => x.id === made.id));
r = await ok('POST', `admin/problems/${made.id}/status`, { token: admin, body: { from: 'Resolved', to: 'Open' } });
assert.equal(r.status, 'Open');
assert((await notes(ana)).some((n) => n.title === `Your report on ${placed.number} is open again`));
r = await ok('POST', `admin/problems/${made.id}/messages`, { token: admin, body: { text: 'Checking with the laundry.' } });
assert.equal(r.messages.at(-1).role, 'admin');
r = await ok('POST', `admin/problems/${made.id}/status`, { token: admin, body: { from: 'Open', to: 'Rejected', resolution: 'The tear was there before pickup, as the pickup photos show.' } });
assert.equal(r.status, 'Rejected');
assert.equal(r.resolution, 'The tear was there before pickup, as the pickup photos show.');
step('admins see all reports and can reopen and reject');

// No reports on a cancelled order, and the wallet is never touched by a report.
const coins = (await ok('GET', 'wallet', { token: ana.token })).balance;
const second = await order();
await ok('POST', `orders/${second.id}/cancel`, { token: ana.token });
assert.equal((await report({ type: 'Other', note: 'Changed my mind' }, ana, second.id)).status, 409);
assert.equal((await ok('GET', 'wallet', { token: ana.token })).balance, coins);
step('cancelled orders take no reports, and nothing is paid out automatically');

console.log('All checks passed');
