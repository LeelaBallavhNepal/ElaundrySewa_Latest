// End-to-end check of the mobile API against a running local server (Development settings, Demo detection).
// Usage: node tests/mobile-api-smoke.mjs <adminEmail> <adminPassword> [baseUrl]
// It creates throwaway @example.test accounts and one completed and one cancelled order in the local database.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

const [adminEmail, adminPassword, base = 'http://localhost:5176'] = process.argv.slice(2);
assert(/^http:\/\/localhost[:/]/.test(base), 'Run this against localhost only.');

async function call(method, path, { token, body, form } = {}) {
  const res = await fetch(`${base}/api/mobile/${path}`, {
    method,
    headers: { ...(token && { Authorization: `Bearer ${token}` }), ...(body && { 'Content-Type': 'application/json' }) },
    body: form ?? (body && JSON.stringify(body)),
  });
  const text = await res.text();
  return { status: res.status, data: text ? JSON.parse(text) : null };
}
const ok = async (...a) => { const r = await call(...a); assert(r.status < 300, `${a[0]} ${a[1]}: ${r.status} ${JSON.stringify(r.data)}`); return r.data; };
const step = (s) => console.log('ok  ' + s);

const run = Date.now();
const password = 'Aa1!' + randomUUID();
const person = (firstName, servicer) => ({ firstName, lastName: 'Test', email: `${firstName}.${run}@example.test`.toLowerCase(), phone: '9800000000', password, servicer });
async function signUp(name, servicer = false) {
  const p = person(name, servicer);
  await ok('POST', 'auth/register', { body: p });
  return { ...p, token: (await ok('POST', 'auth/login', { body: { email: p.email, password } })).token };
}

assert.equal((await call('GET', 'catalog')).status, 401);
assert.equal((await call('GET', 'catalog', { token: 'nonsense' })).status, 401);
const [ana, other, sam, rival] = [await signUp('Ana'), await signUp('Other'), await signUp('Sam', true), await signUp('Rival', true)];
assert.equal((await call('POST', 'auth/register', { body: person('Ana') })).status, 409);
assert.equal((await call('POST', 'auth/login', { body: { email: ana.email, password: 'wrong' } })).status, 401);
assert.equal((await call('POST', 'auth/register', { body: { ...person('Bad'), phone: 'x' } })).status, 400);
step('register, sign in, bad credentials');

() => ''
assert.equal((await call('GET', 'jobs', { token: ana.token })).status, 403, 'customers have no job list');
assert.equal((await call('GET', 'jobs', { token: sam.token })).status, 403, 'not approved yet');
assert.equal((await call('GET', 'shop', { token: sam.token })).status, 403, 'no shop before approval');
assert.equal((await call('GET', 'admin/clients', { token: sam.token })).status, 403);
const admin = (await ok('POST', 'auth/login', { body: { email: adminEmail, password: adminPassword } })).token;
const client = async (p, type) => (await ok('GET', `admin/clients?type=${type}&search=${p.email}`, { token: admin }))[0];
const save = (c, body) => call('POST', `admin/clients/${c.id}`, { token: admin, body: { active: true, premium: false, ...body } });
for (const p of [sam, rival]) {
  const c = await client(p, 'laundry');
  assert.equal(c.active, false);
  assert.equal((await save(c, { marginPercent: 10 })).status, 204); // own margin, so the default setting doesn't affect this run
}
assert.equal(await client(sam, 'customer'), undefined, 'laundries are not listed as customers');
for (const path of ['admin/dashboard', 'shop/dashboard', 'admin/clients', 'admin/settings', 'admin/report?from=2026-01-01&to=2026-01-02'])
  assert.equal((await call('GET', path, { token: ana.token })).status, 403, path);
assert.equal((await save(await client(ana, 'customer'), { premium: undefined, active: undefined })).status, 400);
step('clients: list, search, approval, admin only');


// Sam's shop: own services, categories, prices and logo.
const shops = async () => (await ok('GET', 'shops?search=' + encodeURIComponent(shopName), { token: ana.token }));
const shopName = `Sam's Laundry ${run}`;
let mineShop = await ok('GET', 'shop', { token: sam.token });
assert(mineShop.items.length > 50 && !mineShop.open, 'a new shop starts closed, with the standard prices');
assert.equal((await call('GET', `catalog?shop=${mineShop.id}`, { token: ana.token })).status, 404, 'closed');
assert.equal((await call('GET', 'shop', { token: ana.token })).status, 403);
const details = { name: shopName, about: 'Same-day ironing', area: 'Testville', phone: '9800000000' };
assert.equal((await call('POST', 'shop', { token: sam.token, body: { ...details, name: '', open: true } })).status, 400);
await ok('POST', 'shop', { token: sam.token, body: { ...details, open: true } });
const sItem = (body, id = '') => call('POST', `shop/items${id && '/' + id}`, { token: sam.token, body: { service: 'Shoe care', category: 'Shoes', name: 'Sneakers', price: 150, active: true, ...body } });
assert.equal((await sItem({ price: 0 })).status, 400);
mineShop = (await sItem({})).data;
assert.equal((await sItem({ name: 'sneakers' })).status, 409, 'same item twice');
const sneakers = mineShop.items.find((i) => i.name === 'Sneakers');
assert.equal((await sItem({ price: 180 }, sneakers.id)).data.items.find((i) => i.id === sneakers.id).price, 180);
assert.equal((await call('POST', `shop/items/${sneakers.id}`, { token: rival.token, body: { service: 'x', category: 'x', name: 'x', price: 1 } })).status, 404, "another laundry's item");
const group = (body) => call('POST', 'shop/groups', { token: sam.token, body });
assert.equal((await group({ service: 'Shoe care', category: 'Shoes', newName: 'Footwear' })).data.items.find((i) => i.id === sneakers.id).category, 'Footwear');
assert.equal((await group({ service: 'Shoe care', newName: 'Iron only' })).status, 409, 'two services cannot be merged by renaming');
const png = new Blob([Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64')]);
const logoForm = (blob) => { const f = new FormData(); f.append('logo', blob, 'l.png'); return f; };
assert.equal((await call('POST', 'shop/logo', { token: sam.token, form: logoForm(new Blob(['<svg onload=alert(1)></svg>'])) })).status, 400);
await ok('POST', 'shop/logo', { token: sam.token, form: logoForm(png) });
const listed = (await shops())[0];
assert.deepEqual([listed.name, listed.services.includes('Shoe care')], [shopName, true]);
const logoRes = await fetch(`${base}/api/mobile/${listed.logo}`);
assert.deepEqual([logoRes.status, logoRes.headers.get('content-type')], [200, 'image/png']);
step('shop: details, items, categories, services, logo');

const catalogPath = `catalog?shop=${mineShop.id}`;
const catalog = await ok('GET', catalogPath, { token: ana.token });
assert(catalog.items.length > 50);
const jpeg = new Blob([new Uint8Array([0xff, 0xd8, 0xff, 0xe0, ...Array(20).fill(0)])]);
const scanForm = (blob) => { const f = new FormData(); f.append('photo', blob, 'p.jpg'); f.append('service', 'Wash & clean'); f.append('shop', mineShop.id); return f; };
// Photo scanning is the admin's choice; put back as it was afterwards.
const appSettings = await ok('GET', 'admin/app-settings', { token: admin });
const setScan = (photoScan) => ok('POST', 'admin/app-settings', { token: admin, body: { ...appSettings, photoScan } });
let scan;
try {
  await setScan(false);
  const off = await call('POST', 'scan', { token: ana.token, form: scanForm(jpeg) });
  assert.deepEqual([off.status, off.data.code], [409, 'scan-off'], 'no scans while the admin has them off');
  await setScan(true);
  scan = await ok('POST', 'scan', { token: ana.token, form: scanForm(jpeg) });
  assert.equal((await call('POST', 'scan', { token: ana.token, form: scanForm(new Blob(['not an image at all'])) })).status, 400);
} finally {
  await setScan(appSettings.photoScan);
}
assert(scan.demo && scan.items.length >= 2 && scan.items.every((i) => catalog.items.some((c) => c.id === i.priceId && c.service === 'Wash & clean')));
step('catalog, and scan (demo detector) only while the admin has it on');

// A laundry reads prices from a photo, checks them, then saves: known items get the new price, others are added.
const priceForm = (blob, service = 'Wash & clean') => { const f = new FormData(); f.append('photo', blob, 'p.jpg'); f.append('service', service); return f; };
assert.equal((await call('POST', 'shop/items/scan', { token: ana.token, form: priceForm(jpeg) })).status, 403, 'laundries only');
assert.equal((await call('POST', 'shop/items/scan', { token: sam.token, form: priceForm(new Blob(['not an image at all'])) })).status, 400);
const read = await ok('POST', 'shop/items/scan', { token: sam.token, form: priceForm(jpeg) });
assert(read.demo && read.items.length >= 3, JSON.stringify(read));
const readShirt = read.items.find((i) => i.name === 'Shirt');
const ownShirt = mineShop.items.find((i) => i.id === readShirt.matchId);
assert(ownShirt && readShirt.currentPrice === ownShirt.price, 'matched to the shop\'s own Shirt');
assert(read.items.some((i) => i.price === null), 'an item without a price is read as null');
const bulk = (body, token = sam.token) => call('POST', 'shop/items/bulk', { token, body });
assert.equal((await bulk({ service: 'Wash & clean', items: [{ name: 'Shirt', category: 'Men', price: 0 }] })).status, 400);
assert.equal((await bulk({ service: 'Wash & clean', items: [] })).status, 400);
const itemsBefore = mineShop.items.length;
const afterBulk = (await bulk({ service: 'Wash & clean', items: [{ name: 'shirt', category: readShirt.category, price: 61 }, { name: `Photo Kurta ${run}`, category: 'Women', price: 70 }] })).data;
assert.equal(afterBulk.items.find((i) => i.id === ownShirt.id).price, 61, 'same item, new price');
assert.equal(afterBulk.items.length, itemsBefore + 1, 'one new item');
assert.equal((await bulk({ service: 'Wash & clean', items: [{ name: `Photo Kurta ${run}`, category: 'Women', price: 75 }] })).data.items.length, itemsBefore + 1, 'saving again adds nothing');
assert.equal((await call('POST', 'shop/items/bulk', { token: rival.token, body: { service: 'Wash & clean', items: [{ name: `Photo Kurta ${run}`, category: 'Women', price: 1 }] } })).data.items.find((i) => i.name === `Photo Kurta ${run}`).price, 1, 'another laundry has its own list');
await ok('POST', `shop/items/${ownShirt.id}`, { token: sam.token, body: { service: ownShirt.service, category: ownShirt.category, name: ownShirt.name, price: ownShirt.price, active: true } });
mineShop = await ok('GET', 'shop', { token: sam.token });
step('price list from a photo: read, check, save');

// Phones register for push notifications; the token follows whoever signs in on the phone.
const phoneToken = `test-token-${run}-${randomUUID()}`;
assert.equal((await call('POST', 'devices', { token: sam.token, body: { token: 'short', platform: 'android' } })).status, 400);
assert.equal((await call('POST', 'devices', { body: { token: phoneToken, platform: 'android' } })).status, 401);
assert.equal((await ok('POST', 'devices', { token: rival.token, body: { token: phoneToken, platform: 'ios' } })).push, false, 'no Firebase keys in this run');
await ok('POST', 'devices', { token: sam.token, body: { token: phoneToken, platform: 'android' } });
assert.equal((await call('POST', 'devices/remove', { token: rival.token, body: { token: phoneToken } })).status, 204, 'removing another account\'s phone changes nothing');
await ok('POST', 'devices/remove', { token: sam.token, body: { token: phoneToken } });
step('devices for push notifications');

const address = await ok('POST', 'addresses', { token: ana.token, body: { label: 'Home', street: '1 Test Road', city: 'Testville', state: 'Test', pincode: '123456', contactPhone: '9800000001' } });
const slots = await ok('GET', 'slots', { token: ana.token });
for (const s of [...slots.pickup, ...slots.delivery]) assert.match(s.from, /T(08|11|14|17):00:00$/, 'slots are wall-clock times without an offset');
const pickup = slots.pickup[0];
const delivery = slots.delivery.find((s) => new Date(s.from) - new Date(pickup.to) >= catalog.turnaroundHours * 3600e3);
const order = (extra = {}) => ({
  id: randomUUID(), shopId: mineShop.id, addressId: address.id, pickupFrom: pickup.from, deliveryFrom: delivery.from,
  lines: scan.items.map((i) => ({ priceId: i.priceId, count: i.count, note: 'Stain on collar' })), preferences: ['On hanger', 'made up'], instructions: 'Ring twice', ...extra,
});
const post = (body, token = ana.token) => call('POST', 'orders', { token, body });
assert.equal((await post(order({ deliveryFrom: slots.delivery[0].from, pickupFrom: slots.pickup.at(-1).from }))).status, 400);
assert.equal((await post(order({ pickupFrom: '2020-01-01T08:00:00' }))).status, 400);
assert.equal((await post(order({ lines: [] }))).status, 400);
assert.equal((await post(order({ lines: [{ priceId: scan.items[0].priceId, count: -5 }] }))).status, 400);
assert.equal((await post(order(), other.token)).status, 400, "another customer's address");
assert.equal((await post(order({ shopId: 'nobody' }))).status, 400);
assert.equal((await post(order({ lines: [{ priceId: randomUUID(), count: 1 }] }))).status, 409, 'not on this price list');
const first = order();
const [placed, again] = [(await post(first)).data, (await post(first)).data];
assert.equal(placed.id, again.id);
const expected = scan.items.reduce((s, i) => s + i.count * catalog.items.find((c) => c.id === i.priceId).price, 0) + catalog.platformFee + catalog.deliveryFee;
assert.equal(placed.amount, expected);
assert.deepEqual(placed.preferences, ['On hanger']);
assert.match(placed.deliveryPin, /^\d{4}$/);
assert.equal((await call('GET', `orders/${placed.id}`, { token: other.token })).status, 404);
assert.equal((await ok('GET', 'orders', { token: ana.token })).length, 1);
const fresh = await ok('GET', 'jobs/new', { token: sam.token });
const freshJob = fresh.latest.find((j) => j.id === placed.id);
assert(fresh.count >= 1 && freshJob && freshJob.number === placed.number && !('address' in freshJob), JSON.stringify(fresh));
assert(!(await ok('GET', 'jobs/new', { token: rival.token })).latest.some((j) => j.id === placed.id), 'only the chosen laundry hears of it');
assert.equal((await call('GET', 'jobs/new', { token: ana.token })).status, 403);
step('order: price, slots, retry, ownership, new order alerts');

// Book now: a pickup within the hour, only in the hours it is offered.
const { from: nowFrom, until: nowUntil, minutes: nowMinutes } = slots.nowHours;
assert(nowFrom < nowUntil && nowMinutes > 0, JSON.stringify(slots.nowHours));
const hour = (h) => `${h % 12 || 12} ${h < 12 ? 'AM' : 'PM'}`;
const nowOrder = await post(order({ pickupNow: true, pickupFrom: '2020-01-01T08:00:00' }));
if (slots.now) {
  assert.equal(nowOrder.status, 200, JSON.stringify(nowOrder.data));
  assert.equal(nowOrder.data.pickupNow, true);
  assert.equal(new Date(nowOrder.data.pickupTo) - new Date(nowOrder.data.pickupFrom), nowMinutes * 60e3);
  assert((await ok('GET', 'jobs/new', { token: sam.token })).latest.find((j) => j.id === nowOrder.data.id).pickupNow);
  await ok('POST', `orders/${nowOrder.data.id}/cancel`, { token: ana.token });
  step('book now: pickup within the hour');
} else {
  assert.equal(nowOrder.status, 400);
  assert(nowOrder.data.message.startsWith(`Book now is only open from ${hour(nowFrom)} to ${hour(nowUntil)}.`), nowOrder.data.message);
  step('book now: refused outside its hours');
}

// Fees: changed, used for the next order, then put back.
const settings = await ok('GET', 'admin/settings', { token: admin });
const { platformFee, deliveryFee, marginPercent } = settings;
const setFees = (body) => call('POST', 'admin/settings', { token: admin, body: { platformFee, deliveryFee, marginPercent, ...body } });
for (const bad of [{ platformFee: -1 }, { platformFee: 2.5 }, { marginPercent: 51 }, { deliveryFee: null }]) assert.equal((await setFees(bad)).status, 400, JSON.stringify(bad));
let dearer;
try {
  assert.equal((await setFees({ platformFee: platformFee + 7 })).status, 200);
  assert.equal((await ok('GET', catalogPath, { token: ana.token })).platformFee, platformFee + 7);
  const stale = await post(order({ expectedTotal: expected }));
  assert.equal(stale.status, 409);
  assert.equal(stale.data.code, 'prices-changed');
  dearer = (await post(order({ expectedTotal: expected + 7 }))).data;
  assert.equal(dearer.amount, expected + 7);
} finally { await setFees({}); }
assert.equal((await ok('GET', `orders/${placed.id}`, { token: ana.token })).amount, expected, 'past orders keep their fees');
await ok('POST', `orders/${dearer.id}/cancel`, { token: ana.token });
step('fees: limits, new orders only, stale total refused');

const iso = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
const period = `from=${iso(new Date())}&to=${iso(new Date())}`;
const adminReport = () => ok('GET', `admin/report?${period}`, { token: admin });
const before = await adminReport();
const open = (await ok('GET', 'jobs?view=available', { token: sam.token })).find((j) => j.id === placed.id);
assert(open && !('address' in open) && !('phone' in open) && !('deliveryPin' in open), 'private details stay hidden while browsing');
assert(!(await ok('GET', 'jobs?view=available', { token: rival.token })).some((j) => j.id === placed.id), 'sent to one laundry only');
assert.equal((await call('POST', `jobs/${placed.id}/accept`, { token: rival.token })).status, 409);
assert.equal((await call('POST', `jobs/${placed.id}/decline`, { token: rival.token })).status, 409);
const race = await Promise.all([sam, sam].map((s) => call('POST', `jobs/${placed.id}/accept`, { token: s.token })));
assert.deepEqual(race.map((r) => r.status).sort(), [200, 409], 'accepted once');
const [winner, loser] = [sam, rival];
const declined = (await post(order())).data;
assert.equal((await call('POST', `jobs/${declined.id}/decline`, { token: sam.token })).status, 204);
assert.equal((await ok('GET', `orders/${declined.id}`, { token: ana.token })).status, 'Cancelled');
const job = race.find((r) => r.status === 200).data;
assert.equal(job.shop, shopName);
assert(job.address.street && !('deliveryPin' in job));
const advance = (from, token = winner.token, pin) => call('POST', `jobs/${placed.id}/advance`, { token, body: { from, pin } });
assert.equal((await advance('ForPickup', loser.token)).status, 404);
assert.equal((await advance('Washing')).status, 409, 'a stale screen cannot skip steps');
assert.equal((await advance('ForPickup')).status, 200);
const jobCall = (path, body = {}, token = winner.token) => call('POST', `jobs/${placed.id}/${path}`, { token, body });
const [made, madeAgain, ...more] = await Promise.all(Array.from({ length: 8 }, () => jobCall('tags')));
for (const r of more) assert.deepEqual(r.data.tags, made.data.tags);
const tags = made.data.tags;
assert.equal(tags.length, placed.pieces, 'one tag per piece');
assert.deepEqual(madeAgain.data.tags, tags, 'two taps make one set');
const blocked = await advance('PickedUp');
assert.deepEqual([blocked.status, blocked.data.code], [409, 'pieces-missing']);
assert.equal((await jobCall('scan', { code: 'WRONGTAG' })).status, 404);
assert.equal((await jobCall('scan', { code: tags[0].code }, loser.token)).status, 404, "another laundry's job");
const scanAll = async () => { for (const t of tags) assert.equal((await jobCall('scan', { code: t.code.toLowerCase() })).status, 200); };
await scanAll();
assert.equal((await ok('GET', `jobs/tag/${tags[1].code}`, { token: winner.token })).id, placed.id);
assert.equal((await call('GET', `jobs/tag/${tags[1].code}`, { token: loser.token })).status, 404);
assert.equal((await advance('PickedUp')).status, 200);
// The tag of an earlier piece adds the same item to a new order.
const byTag = (p, code = tags[0].code) => call('GET', `scan/tag/${code}?shop=${mineShop.id}`, { token: p.token });
const tagAgain = await byTag(ana);
assert(tagAgain.status === 200 && tagAgain.data.name === tags[0].item && tagAgain.data.priceId, JSON.stringify(tagAgain.data));
assert.equal((await byTag(winner)).status, 200);
assert.equal((await byTag(loser)).status, 404, "another laundry's tag");
assert.equal((await byTag(ana, 'WRONGTAG')).status, 404);
const board = await ok('GET', 'shop/dashboard', { token: winner.token });
assert(board.steps.cleaning >= 1 && board.name, JSON.stringify(board));
assert.equal((await ok('GET', 'shop/dashboard', { token: loser.token })).steps.cleaning, 0, "a laundry sees only its own orders");
const overview = await ok('GET', 'admin/dashboard', { token: admin });
assert(overview.ordersToday >= 1 && overview.recent.length > 0 && overview.recent[0].customer && !overview.recent[0].address, JSON.stringify(overview));
assert.equal((await call('GET', 'admin/dashboard', { token: winner.token })).status, 403);
step('dashboards and adding clothes by tag');
assert.equal((await ok('GET', `jobs/${placed.id}`, { token: winner.token })).tags.filter((t) => t.scanned).length, 0, 'each step starts tagAgain');
assert.equal((await advance('Washing')).status, 409);
assert.equal((await jobCall('advance', { from: 'Washing', skipScan: true })).status, 200, 'a lost label does not block the job');
await scanAll();
assert.equal((await advance('Ready')).status, 200);
await scanAll();
assert.equal((await call('POST', `orders/${placed.id}/cancel`, { token: ana.token })).status, 409);
const wrongPin = placed.deliveryPin === '0000' ? '1111' : '0000';
assert.equal((await advance('InDelivery', winner.token, wrongPin)).status, 400);
assert.equal((await advance('InDelivery', winner.token, placed.deliveryPin)).data.status, 'Completed');
assert.equal((await ok('GET', `orders/${placed.id}`, { token: ana.token })).history.length, 7);
step('job: accept race, steps, delivery PIN, history');

// Report arithmetic, worked out here from the order itself.
const round = (n) => Math.round(n * 100) / 100;
const clothes = expected - platformFee - deliveryFee, margin = round(clothes * 0.1), earnings = round(expected - platformFee - margin);
assert.equal(open.earnings, earnings, 'a laundry sees its earnings before accepting');
assert.equal(job.earnings, earnings);
assert(!('margin' in placed) && !('earnings' in placed), 'customers do not see the margin');
const after = await adminReport();
const grew = (k) => round(after[k] - before[k]);
assert.deepEqual([grew('delivered'), grew('total'), grew('platformFees'), grew('margin'), grew('income'), grew('earnings'), grew('due')],
  [1, expected, platformFee, margin, round(platformFee + margin), earnings, round(platformFee + margin)]);
const mine = (p) => call('GET', `report?${period}`, { token: p.token });
assert.equal((await mine(ana)).status, 403, 'reports need Premium');
assert.equal((await save(await client(ana, 'customer'), { premium: true })).status, 204);
assert.equal((await save(await client(winner, 'laundry'), { premium: true, marginPercent: 25 })).status, 204);
const anaReport = (await mine(ana)).data, winnerReport = (await mine(winner)).data;
assert.deepEqual([anaReport.delivered, anaReport.total, anaReport.series.length, anaReport.series[0].amount], [1, expected, 1, expected]);
assert(!('margin' in anaReport) && !('income' in anaReport) && !('customers' in winnerReport) && !('income' in winnerReport), 'clients see only their own figures');
assert.deepEqual([winnerReport.delivered, winnerReport.margin, winnerReport.earnings, winnerReport.due], [1, margin, earnings, round(platformFee + margin)], 'a later margin change leaves past orders alone');
assert.equal((await call('GET', 'report?from=2026-01-02&to=2026-01-01', { token: ana.token })).status, 400);
assert.equal((await call('GET', 'report?from=2020-01-01&to=2026-01-01', { token: ana.token })).status, 400);
step('reports: totals, margin, premium only, own data only');

const otherClient = await client(other, 'customer');
await save(otherClient, { active: false });
assert.equal((await call('GET', 'me', { token: other.token })).status, 401, 'blocking signs out');
const signIn = () => call('POST', 'auth/login', { body: { email: other.email, password } });
assert.equal((await signIn()).status, 403);
assert.equal((await client(other, 'customer')).active, false);
await save(otherClient, { active: true });
assert.equal((await signIn()).status, 200);
step('block and unblock a customer');

// Orders a laundry takes at its counter, for a customer known by email or phone number.
const asShop = (method, path, body, token = sam.token) => call(method, `shop/${path}`, { token, body });
const phone = '7' + String(run).slice(-9);
const find = (contact) => asShop('GET', `customers?contact=${encodeURIComponent(contact)}`);
assert.equal((await asShop('GET', `customers?contact=${phone}`, undefined, ana.token)).status, 403);
assert.equal((await find('not a contact')).status, 400);
assert.deepEqual((await find(phone)).data, []);
assert.deepEqual((await find(ana.email.toUpperCase())).data, [{ id: (await client(ana, 'customer')).id, name: 'Ana T' }], 'only enough to recognise the customer');
assert.deepEqual((await find(sam.email)).data, [], 'laundries are not customers');
const ready = (await asShop('GET', 'slots')).data[0];
const counter = (extra) => ({ id: randomUUID(), firstName: 'Walk', lastName: 'In', lines: [{ priceId: sneakers.id, count: 2 }], readyFrom: ready.from, expectedTotal: 360 + platformFee, ...extra });
assert.equal((await asShop('POST', 'orders', counter({}))).status, 400, 'no contact');
assert.equal((await asShop('POST', 'orders', counter({ email: ana.email }))).status, 409);
assert.equal((await asShop('POST', 'orders', counter({ phone, expectedTotal: 1 }))).data.code, 'prices-changed');
assert.deepEqual((await find(phone)).data, [], 'a refused order registers nobody');
async function orderFor(contact) {
  const body = counter(contact);
  const res = await asShop('POST', 'orders', body);
  assert.equal(res.status, 200, JSON.stringify(res.data));
  return { c: (await find(contact.phone ?? contact.email)).data[0], body, res: res.data, link: res.data.message.match(/http\S+/)[0] };
}
const byPhone = await orderFor({ phone: `+91 ${phone.slice(0, 5)} ${phone.slice(5)}` });
assert.equal(byPhone.res.username, phone);
assert.equal(byPhone.res.emailed, false);
assert.match(byPhone.res.message, new RegExp(`Total: Rs\\. ${360 + platformFee}[^]*Collect from: ${shopName}[^]*Your username: ${phone}`));
assert.equal((await find('0' + phone)).data.length, 1);
assert.equal((await asShop('POST', 'orders', counter({ phone }))).status, 409);
const byEmail = await orderFor({ email: `walkin.${run}@example.test` });
assert.equal(byEmail.res.emailed, true);
assert.equal((await asShop('POST', 'orders', byEmail.body)).data.emailed, null, 'a retry does not email again');
assert.equal((await call('POST', 'auth/register', { body: { ...person('Walk'), email: byEmail.res.email } })).status, 409, 'nobody can take over the account by registering');
const forAna = await asShop('POST', 'orders', counter({ customerId: (await client(ana, 'customer')).id }));
assert(forAna.status === 200 && !forAna.data.message.includes('http'), 'no password link for an account in use');
// Another laundry serving the same customer must not receive a link to their account.
let rivalShop = await ok('GET', 'shop', { token: rival.token });
const rivalOrder = { id: randomUUID(), customerId: byPhone.c.id, lines: [{ priceId: rivalShop.items[0].id, count: 1 }], readyFrom: ready.from };
const byRival = await asShop('POST', 'orders', rivalOrder, rival.token);
assert(byRival.status === 200 && !byRival.data.message.includes('http'), JSON.stringify(byRival.data));
assert.equal((await asShop('GET', `orders/${byPhone.body.id}/invoice`, undefined, rival.token)).status, 404);
assert.equal((await asShop('POST', 'orders', counter({ phone: '7000000000', lines: [{ priceId: rivalShop.items[0].id, count: 1 }] }))).status, 409, "another shop's item");
step('counter order: find, register, invoice, privacy');
const adminInvite = (id) => call('POST', `admin/clients/${id}/invite`, { token: admin });
assert.equal((await adminInvite((await client(ana, 'customer')).id)).status, 409, 'no link for an account with a password');
assert.match((await adminInvite(byPhone.c.id)).data.message, /CreatePassword/);

async function createPassword(link, first, second = first) {
  const page = await fetch(link);
  const html = await page.text();
  if (!html.includes('name="Password"')) return 'no form';
  const field = (n) => html.match(new RegExp(`name="${n}"[^>]*value="([^"]*)"`))[1];
  const res = await fetch(page.url, { // the server redirects http to https, which would drop the cookie
    method: 'POST', headers: { cookie: page.headers.getSetCookie().map((c) => c.split(';')[0]).join('; ') },
    body: new URLSearchParams({ UserId: field('UserId'), Code: field('Code'), __RequestVerificationToken: field('__RequestVerificationToken'), Password: first, ConfirmPassword: second }),
  });
  return (await res.text()).includes('Your password is ready') ? 'done' : 'refused';
}
const { link } = byPhone, login = (email) => call('POST', 'auth/login', { body: { email, password } });
assert.equal((await login(phone)).status, 401, 'no password yet');
assert.equal(await createPassword(link.slice(0, -6) + 'AAAAAA', password), 'no form', 'a changed link');
assert.equal(await createPassword(link.replace(byPhone.c.id, byEmail.c.id), password), 'no form', 'a link for someone else');
assert.equal(await createPassword(link, 'weak'), 'refused');
assert.equal(await createPassword(link, password, password + 'x'), 'refused');
assert.equal(await createPassword(link, password), 'done');
assert.equal(await createPassword(link, password), 'no form', 'the link works once');
for (const name of [phone, '+91' + phone]) assert.equal((await login(name)).status, 200, name);
const walkIn = (await login(phone)).data.token;
assert.deepEqual((await ok('GET', 'orders', { token: walkIn })).map((o) => o.id).sort(), [byPhone.body.id, rivalOrder.id].sort(), 'the customer sees the orders');
assert.equal(await createPassword(byEmail.link, password), 'done');
assert.equal((await login(byEmail.res.email)).status, 200);
assert.equal((await call('POST', `orders/${byPhone.body.id}/cancel`, { token: walkIn })).status, 409, 'the shop already has the clothes');
assert.equal((await call('POST', `jobs/${byPhone.body.id}/advance`, { token: sam.token, body: { from: 'PickedUp', skipScan: true } })).data.code, 'tags-needed', 'no cleaning without tags');
await ok('POST', `jobs/${byPhone.body.id}/tags`, { token: sam.token });
for (const from of ['PickedUp', 'Washing', 'Ready']) {
  const r = await call('POST', `jobs/${byPhone.body.id}/advance`, { token: sam.token, body: { from, skipScan: true } });
  assert.equal(r.data.status, { PickedUp: 'Washing', Washing: 'Ready', Ready: 'Completed' }[from], 'collected at the shop, without a delivery step');
}
assert.equal((await ok('GET', 'shop', { token: sam.token })).id, mineShop.id);
await ok('DELETE', `shop/items/${sneakers.id}`, { token: sam.token });
assert.equal((await ok('GET', `orders/${byPhone.body.id}`, { token: walkIn })).items[0].name, 'Sneakers (Shoe care)', 'past orders keep deleted items');
step('password link: one use, own account only, then sign in by phone or email');

const second = (await post(order())).data;
assert.equal((await ok('POST', `orders/${second.id}/cancel`, { token: ana.token })).status, 'Cancelled');
assert.equal((await call('POST', `jobs/${second.id}/accept`, { token: winner.token })).status, 409);
await ok('DELETE', `addresses/${address.id}`, { token: ana.token });
assert.equal((await ok('GET', 'addresses', { token: ana.token })).length, 0);
await ok('POST', 'auth/logout', { token: ana.token });
assert.equal((await call('GET', 'me', { token: ana.token })).status, 401);
step('cancel, remove address, sign out');
await ok('POST', 'shop', { token: sam.token, body: { ...details, open: false } }); // keeps the local shop list clean
assert.deepEqual((await ok('GET', 'shops?search=' + encodeURIComponent(shopName), { token: (await signIn()).data.token })), []);
console.log('All checks passed.');
