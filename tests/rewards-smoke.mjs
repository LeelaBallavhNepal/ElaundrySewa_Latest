// Checks coins, spinner, ads, offers, ratings and the home page's suggestions against a running local server.
// Usage: node tests/rewards-smoke.mjs <adminEmail> <adminPassword> [baseUrl]
// Creates throwaway @example.test accounts. Reward settings are put back at the end; the offers it makes are deleted.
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
  let data = null; try { data = JSON.parse(text); } catch { }
  return { status: res.status, data, type: res.headers.get('content-type') };
}
const ok = async (...a) => { const r = await call(...a); assert(r.status < 300, `${a[0]} ${a[1]}: ${r.status} ${JSON.stringify(r.data)}`); return r.data; };
const refused = async (status, ...a) => { const r = await call(...a); assert.equal(r.status, status, `${a[0]} ${a[1]}: ${r.status} ${JSON.stringify(r.data)}`); return r.data; };
const step = (s) => console.log('ok  ' + s);

const run = Date.now(), password = 'Aa1!' + randomUUID();
async function signUp(firstName, servicer = false) {
  const email = `${firstName}.${run}@example.test`.toLowerCase();
  await ok('POST', 'auth/register', { body: { firstName, lastName: 'Rewards', email, phone: '9800000000', password, servicer } });
  return { email, token: (await ok('POST', 'auth/login', { body: { email, password } })).token };
}
const admin = { token: (await ok('POST', 'auth/login', { body: { email: adminEmail, password: adminPassword } })).token };
const [rina, dev, nearby, faraway] = await Promise.all([signUp('Rina'), signUp('Dev'), signUp('Nearby', true), signUp('Faraway', true)]);
for (const l of [nearby, faraway]) {
  const c = (await ok('GET', `admin/clients?type=laundry&search=${l.email}`, admin))[0];
  await ok('POST', `admin/clients/${c.id}`, { ...admin, body: { active: true, premium: true, marginPercent: 10 } });
}
// A spot far from any other test shop, so this run's shops are the nearest ones.
const lat = 10 + (run % 1000) / 100, lng = -150 + (Math.floor(run / 1000) % 1000) / 100;
const open = async (l, name, dLat) => { const s = await ok('POST', 'shop', { token: l.token, body: { name: `${name} ${run}`, area: 'Testville', phone: '9800000000', open: true, latitude: lat + dLat, longitude: lng } }); assert(s.located); return s.id; };
const nearId = await open(nearby, 'Near Wash', 0.01), farId = await open(faraway, 'Far Wash', 0.2);

const before = await ok('GET', 'admin/rewards', admin);
const rules = { on: true, coinsPerRupee: 10, maxDiscountPercent: 20, coinsPer100Rupees: 20, coinsPerAd: 200, adsPerDay: 2, prizes: [300, 400] };
const offers = [];
const addOffer = async (body) => { const o = await ok('POST', 'admin/offers', { ...admin, body: { active: true, ...body } }); offers.push(o.id); return o; };
const home = (who, at = `?lat=${lat}&lng=${lng}`) => ok('GET', 'home' + at, who);

try {
  // Settings
  await ok('POST', 'admin/rewards', { ...admin, body: rules });
  await refused(403, 'GET', 'admin/rewards', rina);
  await refused(403, 'POST', 'admin/offers', { ...rina, body: {} });
  for (const bad of [{ coinsPerRupee: 0 }, { maxDiscountPercent: 101 }, { prizes: [5] }, { prizes: [0, 5] }, { prizes: null }, { adsPerDay: -1 }])
    await refused(400, 'POST', 'admin/rewards', { ...admin, body: { ...rules, ...bad } });
  step('reward settings: limits, admin only');

  // Offers
  const day = (n) => { const d = new Date(Date.now() + n * 864e5); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`; };
  for (const bad of [{ kind: 'Product', title: 'x' }, { kind: 'Product', title: 'x', link: 'javascript:alert(1)' }, { kind: 'Banner', title: '' }, { kind: 'Nope', title: 'x' },
    { kind: 'Banner', title: 'x', startsOn: day(2), endsOn: day(1) }, { kind: 'App', title: 'x', link: 'http://example.com' }])
    await refused(400, 'POST', 'admin/offers', { ...admin, body: { active: true, ...bad } });
  const coat = await addOffer({ kind: 'Product', title: 'Coat ' + run, link: 'https://www.myntra.com/coat', goesWith: 'blazer' });
  const shirt = await addOffer({ kind: 'Product', title: 'Shirt ' + run, link: 'https://dl.flipkart.com/s/abc', goesWith: 'shirt, kurta' });
  await addOffer({ kind: 'Product', title: 'Fake ' + run, link: 'https://flipkart.com.example.com/x' });
  const fest = await addOffer({ kind: 'Banner', title: 'Festive ' + run, style: 'festive', startsOn: day(0), endsOn: day(0) });
  const later = await addOffer({ kind: 'Banner', title: 'Later', startsOn: day(1) });
  const over = await addOffer({ kind: 'Banner', title: 'Over', endsOn: day(-1) });
  const hidden = await addOffer({ kind: 'App', title: 'Hidden', link: 'https://play.google.com/store/apps/details?id=x', active: false });
  let h = await home(rina);
  const has = (list, o) => list.some(x => x.id === o.id);
  assert(has(h.banners, fest) && !has(h.banners, later) && !has(h.banners, over) && !has(h.apps, hidden));
  const stores = Object.fromEntries(h.products.map(p => [p.title, p.store]));
  assert.equal(stores['Coat ' + run], 'Myntra'); assert.equal(stores['Shirt ' + run], 'Flipkart'); assert.equal(stores['Fake ' + run], 'flipkart.com.example.com');
  const form = new FormData(); form.set('picture', new Blob([Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64')]), 'a.png');
  const pictured = await ok('POST', `admin/offers/${shirt.id}/picture`, { ...admin, form });
  assert.equal((await call('GET', pictured.picture)).type, 'image/png');
  const notPicture = new FormData(); notPicture.set('picture', new Blob(['<svg onload=alert(1)>']), 'a.png');
  await refused(400, 'POST', `admin/offers/${shirt.id}/picture`, { ...admin, form: notPicture });
  await ok('POST', `offers/${shirt.id}/opened`, rina);
  assert.equal((await ok('GET', 'admin/offers', admin)).find(o => o.id === shirt.id).opened, 1);
  step('offers: dates, links, pictures, store names, taps counted');

  // Spinner
  const spins = await Promise.all([1, 2, 3, 4].map(() => call('POST', 'wallet/spin', rina)));
  const won = spins.filter(r => r.status === 200);
  assert.equal(won.length, 1, 'one spin a day, even when tapped four times at once');
  const slice = (await ok('GET', 'wallet', rina)).wheel?.[won[0].data.index];
  if (slice) assert.equal(won[0].data.coins, slice.coins ?? 0, 'the coins of the slice it stopped on');
  assert(won[0].data.coins === 0 || rules.prizes.includes(won[0].data.coins), 'a prize or a miss');
  let w = await ok('GET', 'wallet', rina);
  assert.equal(w.balance, won[0].data.coins); assert.equal(w.canSpin, false);
  step('spinner: once a day, coins added');

  // Ads
  if (!(await ok('GET', 'admin/offers', admin)).some(o => o.kind === 'Ad' && o.active)) assert([0, 2].includes(w.adsLeft), 'none without ads, unless network (AdMob) ads are on');
  await addOffer({ kind: 'Ad', title: 'Ad ' + run });
  assert.equal((await ok('GET', 'wallet', rina)).adsLeft, 2);
  const [a, b, c] = [await ok('POST', 'wallet/ad', rina), await ok('POST', 'wallet/ad', rina), await ok('POST', 'wallet/ad', rina)];
  await refused(400, 'POST', `wallet/ad/${a.ticket}`, rina); // too early
  await new Promise(r => setTimeout(r, (a.seconds - 0.5) * 1000));
  await refused(400, 'POST', `wallet/ad/${a.ticket}`, dev); // someone else's
  await refused(400, 'POST', `wallet/ad/${randomUUID()}`, rina);
  const claims = await Promise.all([a, a, b, c].map(x => call('POST', `wallet/ad/${x.ticket}`, rina)));
  assert.equal(claims.filter(r => r.status === 200).length, 2, 'the daily limit holds');
  await refused(409, 'POST', 'wallet/ad', rina);
  const earned = won[0].data.coins + 400;
  assert.equal((await ok('GET', 'wallet', rina)).balance, earned);
  step('ads: full wait, own ticket, once each, daily limit');

  // Paying with coins
  const catalog = await ok('GET', 'catalog?shop=' + nearId, rina);
  const find = (n) => catalog.items.find(i => i.name === n && i.service === 'Wash & clean');
  const shirtItem = find('Shirt');
  const address = await ok('POST', 'addresses', { ...rina, body: { street: '1 Test', city: 'Testville', state: 'SK', pincode: '737101', contactPhone: '9800000000' } });
  const slots = await ok('GET', 'slots', rina);
  const pickup = slots.pickup[0], delivery = slots.delivery.find(s => new Date(s.from) - new Date(pickup.to) >= catalog.turnaroundHours * 36e5);
  const order = (count, expectedTotal, useCoins = true, id = randomUUID()) => ({ ...rina, body: { id, shopId: nearId, lines: [{ priceId: shirtItem.id, count }], addressId: address.id, pickupFrom: pickup.from, deliveryFrom: delivery.from, useCoins, expectedTotal } });
  const fees = catalog.platformFee + catalog.deliveryFee;
  const total = (count) => count * shirtItem.price + fees;
  const off = (count, balance) => Math.min(Math.floor(balance / 10), Math.floor(count * shirtItem.price * 0.2));
  await refused(409, 'POST', 'orders', order(2, total(2))); // the app showed no discount
  const small = await ok('POST', 'orders', order(2, total(2) - off(2, earned)));
  assert.equal(small.discount, off(2, earned)); assert.equal(small.discount, Math.floor(2 * shirtItem.price * 0.2), 'at most 20% of the clothes');
  assert.equal((await ok('GET', 'wallet', rina)).balance, earned - small.discount * 10);
  await ok('POST', `orders/${small.id}/cancel`, rina);
  assert.equal((await ok('GET', 'wallet', rina)).balance, earned, 'a cancelled order gives the coins back');
  await refused(409, 'POST', `orders/${small.id}/cancel`, rina);
  assert.equal((await ok('GET', 'wallet', rina)).balance, earned, 'but only once');

  // Twenty shirts allow more than the balance, so two orders at once must not both get the full discount.
  const both = await Promise.all([1, 2].map(() => call('POST', 'orders', order(20, undefined))));
  const spent = both.map(r => r.data.discount).reduce((x, y) => x + y, 0);
  assert.equal(spent, Math.floor(earned / 10), 'the same coins are never used twice');
  assert((await ok('GET', 'wallet', rina)).balance >= 0);
  const again = await ok('POST', 'orders', order(20, undefined, true, both[0].data.id));
  assert.equal(again.discount, both[0].data.discount, 'sending the order again changes nothing');
  step('coins: limit, exact total, refund once, never spent twice');

  // Delivery: laundry's earnings, reward and report
  const main = both.find(r => r.data.discount > 0).data, spare = both.find(r => r !== both.find(x => x.data.discount > 0)).data;
  await ok('POST', `orders/${spare.id}/cancel`, rina);
  const pin = (await ok('GET', `orders/${main.id}`, rina)).deliveryPin;
  await refused(409, 'POST', `orders/${main.id}/rating`, { ...rina, body: { stars: 5 } });
  let job = await ok('POST', `jobs/${main.id}/accept`, nearby);
  const clothes = 20 * shirtItem.price, earnings = clothes * 0.9 + catalog.deliveryFee;
  assert.equal(job.earnings, earnings, 'the laundry earns the same with or without coins');
  assert.equal(job.amount, clothes + fees - main.discount);
  await ok('POST', `jobs/${main.id}/tags`, { token: nearby.token }); // tags come before cleaning
  for (const from of ['ForPickup', 'PickedUp', 'Washing', 'Ready', 'InDelivery']) job = await ok('POST', `jobs/${main.id}/advance`, { token: nearby.token, body: { from, pin, skipScan: true } });
  assert.equal(job.status, 'Completed');
  const done = await ok('GET', `orders/${main.id}`, rina);
  assert.equal(done.coinsEarned, Math.floor(main.amount * 20 / 100)); assert(done.canRate);
  const today = day(0);
  const report = await ok('GET', `report?from=${today}&to=${today}`, nearby);
  assert.equal(report.discounts, main.discount); assert.equal(report.earnings, earnings);
  // The coins discount went back into the laundry's wallet on delivery, so it adds to what the laundry owes.
  assert(Math.abs(report.due - (main.amount + main.discount - earnings)) < 0.01, 'cash collected plus the coins repaid, minus earnings');
  step("delivery: full earnings for the laundry, coins for the customer, discount in the report");

  // Ratings, shops and suggestions
  await refused(404, 'POST', `orders/${main.id}/rating`, { ...dev, body: { stars: 1 } });
  await refused(400, 'POST', `orders/${main.id}/rating`, { ...rina, body: { stars: 6 } });
  h = await home(rina);
  assert(h.notes.some(n => n.action === 'rate' && n.target === main.id));
  assert(h.notes.some(n => n.action === 'offer' && /Shirt/.test(n.title)), 'suggests a shirt after washing shirts');
  assert(h.products.findIndex(p => p.id === shirt.id) < h.products.findIndex(p => p.id === coat.id));
  assert(h.remindOn);
  await ok('POST', `orders/${main.id}/rating`, { ...rina, body: { stars: 3 } });
  await ok('POST', `orders/${main.id}/rating`, { ...rina, body: { stars: 5, comment: ' Spotless ' } });
  const ratings = await ok('GET', `shops/${nearId}/ratings`, dev);
  assert.equal(ratings.count, 1, 'changing a rating replaces it'); assert.equal(ratings.average, 5); assert.deepEqual(ratings.stars, [0, 0, 0, 0, 1]);
  assert.equal(ratings.latest[0].comment, 'Spotless'); assert.equal(ratings.latest[0].name, 'Rina');
  h = await home(rina);
  assert(!h.notes.some(n => n.action === 'rate'));
  assert.deepEqual(h.near.slice(0, 2).map(s => s.id), [nearId, farId]);
  assert.equal(h.near[0].km, 1.1); assert.equal(h.near[0].rating, 5);
  assert.deepEqual((await home(dev, '')).near, []);
  const list = (q) => ok('GET', 'shops?' + q, dev);
  assert.deepEqual((await list(`search=${run}&sort=near&lat=${lat + 0.2}&lng=${lng}`)).map(s => s.id), [farId, nearId]);
  assert.deepEqual((await list(`search=${run}&minRating=4`)).map(s => s.id), [nearId]);
  assert.equal((await list(`search=${run}&sort=top`))[0].id, nearId);
  assert((await list('search=blazer&sort=near')).some(s => s.id === nearId), 'search finds clothes too');
  assert.equal((await list(`search=${run}&service=Nothing`)).length, 0);
  await refused(400, 'GET', 'home?lat=200&lng=0', dev);
  step('ratings, nearest and top stores, filters, suggestions from past orders');

  // Paused
  await ok('POST', 'admin/rewards', { ...admin, body: { ...rules, on: false } });
  await refused(409, 'POST', 'wallet/spin', dev);
  assert.equal((await home(dev)).rewards.on, false);
  step('rewards can be paused');
} finally {
  for (const id of offers) await call('DELETE', `admin/offers/${id}`, admin);
  await ok('POST', 'admin/rewards', { ...admin, body: before });
}
console.log('All checks passed.');
