// Checks the notification centre, notification settings, offer pushes and live order tracking.
// Usage: node tests/notifications-tracking.mjs <adminEmail> <adminPassword> [baseUrl]
// Runs against a local server (Development settings). Creates throwaway @example.test accounts and orders.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

const [adminEmail, adminPassword, base = 'http://localhost:5176'] = process.argv.slice(2);
assert(adminEmail && adminPassword, 'Usage: node tests/notifications-tracking.mjs <adminEmail> <adminPassword>');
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
const inbox = (token) => ok('GET', 'notifications', { token });

// A new laundry sign-up alerts the admins.
const [ana, eve, sam] = [await signUp('Ana'), await signUp('Eve'), await signUp('Sam', true)];
const adminAlert = (await inbox(admin)).items.find((n) => n.body.startsWith('Sam Test'));
assert(adminAlert && adminAlert.kind === 'alert' && adminAlert.action === 'approvals', 'admins hear about a new laundry');
const samClient = (await ok('GET', `admin/clients?type=laundry&search=${sam.email}`, { token: admin }))[0];
assert.equal((await call('POST', `admin/clients/${samClient.id}`, { token: admin, body: { active: true, premium: false, marginPercent: 0 } })).status, 204);
const shop = await ok('GET', 'shop', { token: sam.token });
await ok('POST', 'shop', { token: sam.token, body: { name: `Sam's Laundry ${run}`, area: 'Gangtok', phone: '9800000000', open: true, latitude: 27.3314, longitude: 88.6138 } });
step('a laundry sign-up alerts the admins');

// Ana orders; Sam accepts. Each step lands in Ana's notification centre with a friendly line.
const address = await ok('POST', 'addresses', { token: ana.token, body: { label: 'Home', street: '1 MG Marg', city: 'Gangtok', state: 'Sikkim', pincode: '737101', contactPhone: '9800000001' } });
const catalog = await ok('GET', `catalog?shop=${shop.id}`, { token: ana.token });
const slots = await ok('GET', 'slots', { token: ana.token });
const pickup = slots.pickup[0];
const delivery = slots.delivery.find((s) => new Date(s.from) - new Date(pickup.to) >= catalog.turnaroundHours * 3600e3);
const order = async () => ok('POST', 'orders', { token: ana.token, body: {
  id: randomUUID(), shopId: shop.id, addressId: address.id, pickupFrom: pickup.from, deliveryFrom: delivery.from,
  lines: catalog.items.slice(0, 2).map((i) => ({ priceId: i.id, count: 2 })), preferences: [],
} });
const placed = await order();
await ok('POST', `jobs/${placed.id}/accept`, { token: sam.token });
let mine = await inbox(ana.token);
assert.equal(mine.unread, 1);
assert.match(mine.items[0].title, /good hands/);
assert.match(mine.items[0].body, new RegExp(`accepted ${placed.number}`));
assert.equal(mine.items[0].action, 'track');
assert.equal(mine.items[0].orderId, placed.id);
assert.deepEqual(mine.prefs, { orderUpdates: true, offers: true, alerts: true });
assert.equal((await inbox(eve.token)).items.length, 0, 'nobody else hears about it');
step('order accepted: notification with the order and a way to track it');

// Tracking before the trip: no rider on the map, and the laundry can't share its place yet.
const track = (token = ana.token) => call('GET', `orders/${placed.id}/track`, { token });
let t = await ok('GET', `orders/${placed.id}/track`, { token: ana.token });
assert.equal(t.leg, 'pickup');
assert.equal(t.rider, null);
assert.equal(t.onTheWay, false);
assert.deepEqual([t.shop.lat, t.shop.lng], [27.3314, 88.6138]);
assert.equal((await track(eve.token)).status, 404, "another customer can't track it");
assert.equal((await track(sam.token)).status, 404, 'tracking is for the customer');

// Sam sets off. Ana is told once, and sees the rider and an arrival time once she drops a pin.
const here = { latitude: 27.3290, longitude: 88.6120, heading: 90 };
await ok('POST', `jobs/${placed.id}/on-the-way`, { token: sam.token, body: here });
await ok('POST', `jobs/${placed.id}/on-the-way`, { token: sam.token, body: here });
mine = await inbox(ana.token);
assert.equal(mine.items.filter((n) => /on the way/.test(n.title)).length, 1, 'told once');
t = await ok('GET', `orders/${placed.id}/track`, { token: ana.token });
assert(t.onTheWay && t.rider && t.rider.lat === here.latitude && t.refreshSeconds === 5, JSON.stringify(t));
assert.equal(t.etaMinutes, null, 'no arrival time without the home pin');
t = await ok('POST', `orders/${placed.id}/pin`, { token: ana.token, body: { latitude: 27.3389, longitude: 88.6065 } });
assert(t.etaMinutes > 2 && t.etaMinutes < 15, `about 1.4 km away: ${t.etaMinutes}`);
await ok('POST', `jobs/${placed.id}/location`, { token: sam.token, body: { latitude: 27.3385, longitude: 88.6066 } });
t = await ok('GET', `orders/${placed.id}/track`, { token: ana.token });
assert.equal(t.etaMinutes, 3, 'almost there');
assert.equal((await call('POST', `jobs/${placed.id}/location`, { token: (await signUp('Mallory', true)).token, body: here })).status, 403, 'unapproved laundries share nothing');
assert.equal((await call('POST', `orders/${placed.id}/pin`, { token: eve.token, body: here })).status, 404);
assert.equal((await call('POST', `jobs/${placed.id}/location`, { token: sam.token, body: { latitude: 200, longitude: 0 } })).status, 400);
step('pickup trip: told once, rider on the map, arrival time from the pin');

// Picked up: the live point is wiped, and location is refused until the delivery trip.
const advance = (from, pin) => ok('POST', `jobs/${placed.id}/advance`, { token: sam.token, body: { from, pin, skipScan: true } });
await advance('ForPickup');
t = await ok('GET', `orders/${placed.id}/track`, { token: ana.token });
assert.equal(t.rider, null);
assert.equal(t.leg, null);
assert.deepEqual(t.home, { lat: 27.3389, lng: 88.6065 });
const refused = await call('POST', `jobs/${placed.id}/location`, { token: sam.token, body: here });
assert.equal(refused.status, 409);
assert.equal(refused.data.code, 'not-on-trip');
await ok('POST', `jobs/${placed.id}/tags`, { token: sam.token }); // tags come before cleaning
await advance('PickedUp');
await advance('Washing');
await advance('Ready');
await ok('POST', `jobs/${placed.id}/location`, { token: sam.token, body: here });
t = await ok('GET', `orders/${placed.id}/track`, { token: ana.token });
assert(t.leg === 'delivery' && t.rider && t.etaMinutes > 2, JSON.stringify(t));
mine = await inbox(ana.token);
const titles = mine.items.map((n) => n.title).reverse();
for (const want of [/good hands/, /on the way/, /picked up/, /Bubble/, /ready/, /Out for delivery/]) assert(titles.some((x) => want.test(x)), `${want} in ${titles}`);
assert(mine.items.every((n) => !n.body.includes(placed.deliveryPin)), 'the PIN never goes in a notification');
await advance('InDelivery', placed.deliveryPin);
t = await ok('GET', `orders/${placed.id}/track`, { token: ana.token });
assert(t.status === 'Completed' && t.rider === null && t.home === null, 'everything about the trip is gone');
assert.match((await inbox(ana.token)).items[0].title, /Delivered/);
step('each stage notifies; trips end cleanly; the PIN stays out of notifications');

// Rating alerts the laundry once.
await ok('POST', `orders/${placed.id}/rating`, { token: ana.token, body: { stars: 5, comment: 'Lovely' } });
await ok('POST', `orders/${placed.id}/rating`, { token: ana.token, body: { stars: 4, care: 5, speed: 3, service: 4 } });
assert.equal((await call('POST', `orders/${placed.id}/rating`, { token: ana.token, body: { stars: 4, speed: 6 } })).status, 400);
const rated = await ok('GET', `orders/${placed.id}`, { token: ana.token });
assert.deepEqual([rated.stars, rated.care, rated.speed, rated.service], [4, 5, 3, 4]);
const shopRatings = await ok('GET', `shops/${rated.shopId}/ratings`, { token: ana.token });
assert.deepEqual([shopRatings.care, shopRatings.speed, shopRatings.service], [5, 3, 4]);
assert.equal(shopRatings.latest[0].care, 5);
const samInbox = await inbox(sam.token);
assert.equal(samInbox.items.filter((n) => n.action === 'reviews').length, 1);
assert.match(samInbox.items.find((n) => n.action === 'reviews').title, /⭐⭐⭐⭐⭐/);
step('a rating alerts the laundry once, and keeps garment care, speed and service');

// Cancelling: the laundry hears about it, the customer doesn't hear about her own action.
const second = await order();
await ok('POST', `jobs/${second.id}/accept`, { token: sam.token });
const before = (await inbox(ana.token)).items.length;
await ok('POST', `orders/${second.id}/cancel`, { token: ana.token });
assert.equal((await inbox(ana.token)).items.length, before);
assert((await inbox(sam.token)).items.some((n) => n.orderId === second.id && /cancelled/.test(n.title)));
step('customer cancels: the laundry is told');

// Read marks and settings.
const one = (await inbox(ana.token)).items[0];
let read = await ok('POST', 'notifications/read', { token: ana.token, body: { ids: [one.id] } });
assert.equal(read.count, (await ok('GET', 'notifications/unread', { token: ana.token })).count);
read = await ok('POST', 'notifications/read', { token: ana.token, body: {} });
assert.equal(read.count, 0);
assert.equal((await call('POST', 'notifications/read', { token: eve.token, body: { ids: [one.id] } })).status, 200);
assert.equal((await inbox(ana.token)).items.find((n) => n.id === one.id).read, true);
assert.deepEqual(await ok('POST', 'notifications/prefs', { token: ana.token, body: { offers: false } }), { orderUpdates: true, offers: false, alerts: true });
step('read marks and settings');

// Offers: Zepto-style text, a test to the admin's own phone, and customers who turned offers off are left out.
assert.equal((await call('POST', 'admin/push/offer', { token: ana.token, body: {} })).status, 403);
assert.equal((await call('POST', 'admin/push/offer', { token: admin, body: { title: 'x', item: 'y', price: 200, oldPrice: 150 } })).status, 400);
const test = await ok('POST', 'admin/push/offer', { token: admin, body: { title: 'Sparkle season ✨', item: 'Dry clean · Saree', price: 249, oldPrice: 399, test: true } });
assert.equal(test.sent, 1);
assert.equal(test.body, 'Get Dry clean · Saree @ ₹249 ₹\u03363\u03369\u03369\u0336');
assert.equal((await inbox(admin)).items[0].title, 'Sparkle season ✨');
const audience = await ok('GET', 'admin/push/audience', { token: admin });
assert(audience.customers >= audience.reachable && audience.reachable >= 1);
const all = await ok('POST', 'admin/push/offer', { token: admin, body: { title: 'Winter woollens 🧣', item: 'Wash & fold', price: 49 } });
assert(all.sent >= 1);
assert((await inbox(eve.token)).items.some((n) => n.title === 'Winter woollens 🧣' && n.kind === 'offer' && n.action === 'deals'));
assert(!(await inbox(ana.token)).items.some((n) => n.kind === 'offer'), 'offers off: none');
const again = await ok('POST', 'admin/push/offer', { token: admin, body: { title: 'Another', item: 'Ironing', price: 10 } });
assert.equal((await inbox(eve.token)).items.filter((n) => n.kind === 'offer').length, 1, 'at most one offer a day');
assert(again.sent < all.sent || again.sent === 0);
step('offer pushes: struck-out old price, test send, opt-out, one a day');

await ok('POST', 'shop', { token: sam.token, body: { name: `Sam's Laundry ${run}`, open: false } }); // keeps the local shop list clean
console.log('All checks passed.');
