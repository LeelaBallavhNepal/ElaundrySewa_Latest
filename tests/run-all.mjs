// Runs every check in this folder, one after another, and says which passed.
// Usage: dotnet build ELaundry.Web, start the site on http://localhost:5176, then
//   node tests/run-all.mjs <adminEmail> <adminPassword> [name ...]
// Names pick some of the checks, for example: node tests/run-all.mjs <email> <password> rewards-smoke prices-smoke
//
// The checks expect the laundries' fee wallet to be off, its default: with it on, a new test laundry has nothing in
// its wallet and customers can't see it. So this turns the wallet off for the run and puts the admin's setting back
// afterwards, also when a check fails or the run is stopped with Ctrl+C.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const [adminEmail, adminPassword, ...only] = process.argv.slice(2);
assert(adminEmail && adminPassword, 'Usage: node tests/run-all.mjs <adminEmail> <adminPassword> [name ...]');
const base = 'http://localhost:5176';
const here = path.dirname(fileURLToPath(import.meta.url));

// Against the running site, with the admin's email and password.
const live = ['mobile-api-smoke', 'app-payments-smoke', 'app-settings', 'donations-smoke', 'notifications-tracking', 'prices-smoke', 'problems-smoke', 'referrals-smoke', 'rewards-smoke'];
// These start their own copy of the site with a pretend Razorpay.
const ownSite = { 'vendor-wallet': [adminEmail, adminPassword], 'website-orders': [] };
const all = [...live.map((name) => [name, [adminEmail, adminPassword]]), ...Object.entries(ownSite)];
const unknown = only.filter((name) => !all.some(([n]) => n === name));
assert(unknown.length === 0, `No check called ${unknown.join(', ')}. The checks: ${all.map(([n]) => n).join(', ')}`);
const checks = only.length ? all.filter(([name]) => only.includes(name)) : all;

async function call(method, route, { token, body } = {}) {
  const res = await fetch(`${base}/api/mobile/${route}`, {
    method,
    headers: { ...(token && { Authorization: `Bearer ${token}` }), ...(body && { 'Content-Type': 'application/json' }) },
    body: body && JSON.stringify(body),
  });
  const text = await res.text();
  assert(res.status < 300, `${method} ${route}: ${res.status} ${text}`);
  return text ? JSON.parse(text) : null;
}

let token;
try {
  token = (await call('POST', 'auth/login', { body: { email: adminEmail, password: adminPassword } })).token;
} catch (e) {
  console.error(`Can't sign in as the admin at ${base}. Is the site running?\n${e.message}`);
  process.exit(1);
}

const wallet = await call('GET', 'admin/wallet/settings', { token });
const settings = (on) => ({ on, coinsPerRupee: wallet.coinsPerRupee, maxCoinRupeesPerDay: wallet.maxCoinRupeesPerDay, minTopUp: wallet.minTopUp, maxTopUp: wallet.maxTopUp, minWithdrawal: wallet.minWithdrawal });
let restored = !wallet.on;
async function restore() {
  if (restored) return;
  restored = true;
  await call('POST', 'admin/wallet/settings', { token, body: settings(true) });
  console.log('The fee wallet is on again, as it was.');
}
if (wallet.on) {
  await call('POST', 'admin/wallet/settings', { token, body: settings(false) });
  console.log('The fee wallet is on: turned off for these checks, and back on at the end.');
}

let child;
process.on('SIGINT', async () => {
  child?.kill();
  await restore().catch((e) => console.error(`Turn the fee wallet back on in the admin app: ${e.message}`));
  process.exit(130);
});

function runCheck(name, args) {
  return new Promise((resolve) => {
    const started = Date.now();
    let out = '';
    child = spawn(process.execPath, [path.join(here, `${name}.mjs`), ...args], { cwd: path.dirname(here) });
    child.stdout.on('data', (d) => (out += d));
    child.stderr.on('data', (d) => (out += d));
    child.on('close', (code) => resolve({ name, passed: code === 0, seconds: Math.round((Date.now() - started) / 1000), out }));
  });
}

const results = [];
try {
  for (const [name, args] of checks) {
    const r = await runCheck(name, args);
    results.push(r);
    const steps = (r.out.match(/^ok {2}/gm) ?? []).length;
    console.log(`${r.passed ? 'PASS' : 'FAIL'}  ${name.padEnd(24)} ${String(steps).padStart(3)} steps  ${r.seconds}s`);
    if (!r.passed) console.log(r.out.trim().split('\n').slice(-15).map((l) => '      ' + l).join('\n'));
  }
} finally {
  await restore().catch((e) => console.error(`Turn the fee wallet back on in the admin app: ${e.message}`));
}

const failed = results.filter((r) => !r.passed);
console.log(failed.length ? `${failed.length} of ${results.length} checks failed: ${failed.map((r) => r.name).join(', ')}` : `All ${results.length} checks passed.`);
process.exit(failed.length ? 1 : 0);
