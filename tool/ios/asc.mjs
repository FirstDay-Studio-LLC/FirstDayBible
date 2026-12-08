// Small App Store Connect API client for the TestFlight script (tool/ios/testflight.sh); the same file as
// FirstDaySites' .github/scripts/ios-asc.mjs and FirstDayDisplayPro's build/ios/asc.mjs. Uses the team API key from
// the environment (ASC_KEY_ID, ASC_ISSUER_ID, and ASC_KEY_P8_FILE: the path of the .p8 the script wrote).
//   node asc.mjs bundle <bundle id> <name>            make sure the iOS bundle ID is registered; prints its id
//   node asc.mjs app <bundle id>                      prints the App Store Connect app id, or "none"
//   node asc.mjs push <bundle id>                     make sure the bundle ID has the Push Notifications capability
//   node asc.mjs profile <bundle id> <cert serial> <out.mobileprovision> [push]
//        an App Store provisioning profile for that bundle ID and the Apple Distribution certificate with that
//        serial number (reused when one exists, made otherwise); writes it and prints its UUID. With "push" a profile
//        without the aps-environment entitlement (made before the capability was on) is replaced.
//   node asc.mjs cert <cert serial>                   checks the Apple Distribution certificate is in the account
// Prints nothing secret. Exits non-zero with Apple's error text when a call fails.
import fs from 'node:fs';
import crypto from 'node:crypto';

const API = 'https://api.appstoreconnect.apple.com/v1';
const { ASC_KEY_ID: kid, ASC_ISSUER_ID: iss, ASC_KEY_P8_FILE: p8 } = process.env;
if (!kid || !iss || !p8) throw new Error('ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_P8_FILE are needed');
const key = crypto.createPrivateKey(fs.readFileSync(p8, 'utf8'));

function token() {   // ES256 JWT, 15 minutes (Apple allows up to 20)
  const b64 = o => Buffer.from(JSON.stringify(o)).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  const head = b64({ alg: 'ES256', kid, typ: 'JWT' }) + '.' + b64({ iss, iat: now, exp: now + 900, aud: 'appstoreconnect-v1' });
  return head + '.' + crypto.sign('sha256', Buffer.from(head), { key, dsaEncoding: 'ieee-p1363' }).toString('base64url');
}
async function call(method, path, body) {
  const r = await fetch(API + path, {
    method, headers: { Authorization: 'Bearer ' + token(), 'Content-Type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined
  });
  const text = await r.text();
  if (!r.ok) {
    let msg = text; try { msg = JSON.parse(text).errors.map(e => e.title + ': ' + e.detail).join('; '); } catch (e) { /* raw */ }
    throw new Error(`App Store Connect ${method} ${path.split('?')[0]}: ${r.status} ${msg}`);
  }
  return text ? JSON.parse(text) : {};
}
const q = s => encodeURIComponent(s);
const okId = s => /^[A-Za-z0-9.-]{3,155}$/.test(s || '');

async function bundle(id, name) {
  if (!okId(id)) throw new Error('bad bundle id');
  const got = await call('GET', `/bundleIds?filter[identifier]=${q(id)}&limit=200`);
  const hit = (got.data || []).find(b => b.attributes.identifier === id);   // the filter also matches prefixes
  if (hit) return hit.id;
  const made = await call('POST', '/bundleIds', { data: { type: 'bundleIds', attributes: { identifier: id, name, platform: 'IOS' } } });
  console.error('registered bundle ID ' + id);
  return made.data.id;
}

const [cmd, ...a] = process.argv.slice(2);
if (cmd === 'bundle') {
  console.log(await bundle(a[0], a[1] || a[0]));
} else if (cmd === 'app') {
  const got = await call('GET', `/apps?filter[bundleId]=${q(a[0])}&limit=200`);
  const hit = (got.data || []).find(x => x.attributes.bundleId === a[0]);
  console.log(hit ? hit.id : 'none');
} else if (cmd === 'push') {
  const bid = await bundle(a[0], a[0]);
  const caps = await call('GET', `/bundleIds/${q(bid)}/bundleIdCapabilities?limit=200`);
  if (!(caps.data || []).some(c => c.attributes && c.attributes.capabilityType === 'PUSH_NOTIFICATIONS')) {
    await call('POST', '/bundleIdCapabilities', { data: { type: 'bundleIdCapabilities', attributes: { capabilityType: 'PUSH_NOTIFICATIONS' },
      relationships: { bundleId: { data: { type: 'bundleIds', id: bid } } } } });
    console.error('turned on Push Notifications for ' + a[0]);
  }
  console.log('on');
} else if (cmd === 'profile') {
  const [id, serial, out, wants] = a;
  const push = wants === 'push';
  const hasPush = p => Buffer.from(p.attributes.profileContent || '', 'base64').includes('aps-environment');
  if (!/^[0-9A-F]+$/i.test(serial || '') || !out) throw new Error('usage: profile <bundle id> <cert serial hex> <out>');
  const bid = await bundle(id, id);
  const norm = s => s.toUpperCase().replace(/^0+/, '');
  const certs = await call('GET', '/certificates?filter[certificateType]=DISTRIBUTION&limit=200');
  const cert = (certs.data || []).find(c => norm(c.attributes.serialNumber) === norm(serial));
  if (!cert) throw new Error('the Apple Distribution certificate in IOS_DIST_P12 is not (or no longer) in the developer account');
  const name = 'FirstDay CI App Store ' + id.replace(/[^A-Za-z0-9]+/g, ' ');
  const have = await call('GET', `/profiles?filter[name]=${q(name)}&filter[profileType]=IOS_APP_STORE&limit=200`);
  let prof = null;
  for (const p of have.data || []) {
    if (p.attributes.name !== name) continue;
    const pc = await call('GET', `/profiles/${p.id}/certificates?limit=200`);
    if (p.attributes.profileState === 'ACTIVE' && (pc.data || []).some(c => c.id === cert.id) && (!push || hasPush(p))) { prof = p; break; }
    await call('DELETE', `/profiles/${p.id}`);   // ours, but expired, for an old certificate or without push: replace it
  }
  if (!prof) {
    prof = (await call('POST', '/profiles', { data: { type: 'profiles', attributes: { name, profileType: 'IOS_APP_STORE' },
      relationships: { bundleId: { data: { type: 'bundleIds', id: bid } }, certificates: { data: [{ type: 'certificates', id: cert.id }] } } } })).data;
    console.error('made provisioning profile "' + name + '"');
    if (push && !hasPush(prof)) throw new Error('the new App Store profile has no aps-environment entitlement');
  }
  fs.writeFileSync(out, Buffer.from(prof.attributes.profileContent, 'base64'));
  console.log(prof.attributes.uuid);
} else if (cmd === 'cert') {   // is the Apple Distribution certificate with this serial number in the account?
  const norm = s => s.toUpperCase().replace(/^0+/, '');
  const certs = await call('GET', '/certificates?filter[certificateType]=DISTRIBUTION&limit=200');
  const cert = (certs.data || []).find(c => norm(c.attributes.serialNumber) === norm(a[0] || ''));
  if (!cert) throw new Error('the Apple Distribution certificate in IOS_DIST_P12 is not (or no longer) in the developer account');
  console.log('in the account, expires ' + cert.attributes.expirationDate);
} else {
  throw new Error('usage: asc.mjs bundle|app|profile|cert ...');
}
