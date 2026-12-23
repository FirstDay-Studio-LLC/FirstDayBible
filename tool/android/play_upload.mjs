// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Uploads one signed FirstDay Bible Android App Bundle (.aab) to Google Play's internal testing track with the Google
// Play Developer API, so a build reaches testers without signing in to a browser.
//
// Run by .github/workflows/android-release.yml as:  node tool/android/play_upload.mjs
// with these environment variables:
//   PLAY_SERVICE_ACCOUNT_JSON  the service account's key file (JSON), from the repository secret; never printed
//   PACKAGE                    the app id, one of PACKAGES below
//   AAB                        path to the .aab
//   TRACK                      internal (the only track allowed here; never production)
//   STATUS                     draft (Play Console sends it for review) or completed (rolls out once reviewed).
//                              An app that has never been published only accepts draft.
//   RELEASE_NAME               shown in Play Console, e.g. "1.0.0"
//   NOTES_FILE                 optional: release notes (en-US), at most 500 characters are sent

import { createSign } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

export const PACKAGES = ['app.firstdaystudio.bible'];
// Only the internal testing track: production stays a manual decision in Play Console.
export const TRACKS = ['internal'];
export const STATUSES = ['draft', 'completed'];
export const GOOGLE = {
  token: 'https://oauth2.googleapis.com/token',
  api: 'https://androidpublisher.googleapis.com/androidpublisher/v3',
  upload: 'https://androidpublisher.googleapis.com/upload/androidpublisher/v3',
};
const SCOPE = 'https://www.googleapis.com/auth/androidpublisher';

const b64url = (b) =>
  Buffer.from(b).toString('base64').replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_');

/** Validates the service account JSON key; throws a message that never includes the key. */
export function readKey(json) {
  let k;
  try {
    k = JSON.parse(json || '');
  } catch {
    throw new Error('PLAY_SERVICE_ACCOUNT_JSON is not a JSON key file.');
  }
  if (
    !k ||
    k.type !== 'service_account' ||
    typeof k.client_email !== 'string' ||
    typeof k.private_key !== 'string' ||
    !k.private_key.includes('PRIVATE KEY')
  ) {
    throw new Error('PLAY_SERVICE_ACCOUNT_JSON is not a service account key (type, client_email, private_key).');
  }
  return { email: k.client_email, key: k.private_key };
}

/** Builds a signed JWT requesting the Android Publisher scope (RFC 7523), valid for 10 minutes. */
export function assertion(email, key, tokenUrl, now = Math.floor(Date.now() / 1000)) {
  const head = b64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const body = b64url(JSON.stringify({ iss: email, scope: SCOPE, aud: tokenUrl, iat: now, exp: now + 600 }));
  const s = createSign('RSA-SHA256');
  s.update(`${head}.${body}`);
  return `${head}.${body}.${b64url(s.sign(key))}`;
}

export async function call(fetchFn, url, init, what) {
  const r = await fetchFn(url, init);
  const text = await r.text();
  if (!r.ok) throw new Error(`${what} failed: HTTP ${r.status} ${text.slice(0, 2000)}`);
  try {
    return text ? JSON.parse(text) : {};
  } catch {
    throw new Error(`${what}: the answer was not JSON`);
  }
}

/** Signs in as the service account; returns the Authorization header. */
export async function signIn(keyJson, { urls = GOOGLE, fetchFn = fetch } = {}) {
  const { email, key } = readKey(keyJson);
  const tok = await call(
    fetchFn,
    urls.token,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        assertion: assertion(email, key, urls.token),
      }).toString(),
    },
    'Signing in as the service account',
  );
  if (!tok.access_token) throw new Error('Signing in as the service account: no access token in the answer');
  return { Authorization: `Bearer ${tok.access_token}` };
}

export function checkOptions(o) {
  if (!PACKAGES.includes(o.pkg)) throw new Error(`PACKAGE must be one of ${PACKAGES.join(', ')}`);
  if (!TRACKS.includes(o.track)) throw new Error(`TRACK must be one of ${TRACKS.join(', ')}`);
  if (!STATUSES.includes(o.status)) throw new Error(`STATUS must be one of ${STATUSES.join(', ')}`);
  if (!/^\d+\.\d+\.\d+$/.test(o.name || '')) throw new Error('RELEASE_NAME must look like 1.0.0');
  if (!o.bundle || !o.bundle.length) throw new Error('The .aab is empty.');
  // An .aab is a zip archive: "PK\x03\x04".
  if (!(o.bundle[0] === 0x50 && o.bundle[1] === 0x4b && o.bundle[2] === 0x03 && o.bundle[3] === 0x04)) {
    throw new Error('AAB is not an Android App Bundle (not a zip file).');
  }
}

/**
 * Performs the Play upload in one edit transaction, deleting the edit if any step fails.
 * `urls` and `fetchFn` exist for unit testing; production runs target Google's endpoints.
 */
export async function upload(o, { urls = GOOGLE, fetchFn = fetch, log = console.log } = {}) {
  checkOptions(o);
  const auth = await signIn(o.keyJson, { urls, fetchFn });
  const app = `${urls.api}/applications/${encodeURIComponent(o.pkg)}`;

  const edit = await call(fetchFn, `${app}/edits`, { method: 'POST', headers: auth }, 'Starting the edit');
  if (!edit.id || !/^[\w-]+$/.test(String(edit.id))) throw new Error('Starting the edit: no edit id in the answer');
  const ed = `${app}/edits/${edit.id}`;
  log(`Edit ${edit.id} started for ${o.pkg}.`);
  try {
    const up = await call(
      fetchFn,
      `${urls.upload}/applications/${encodeURIComponent(o.pkg)}/edits/${edit.id}/bundles?uploadType=media`,
      { method: 'POST', headers: { ...auth, 'Content-Type': 'application/octet-stream' }, body: o.bundle },
      'Uploading the bundle',
    );
    const versionCode = up.versionCode;
    if (!Number.isInteger(versionCode)) throw new Error('Uploading the bundle: no versionCode in the answer');
    log(`Uploaded version code ${versionCode}.`);

    const release = { name: o.name, versionCodes: [String(versionCode)], status: o.status };
    const notes = (o.notes || '').trim();
    if (notes) release.releaseNotes = [{ language: 'en-US', text: fit(notes, 500) }];
    await call(
      fetchFn,
      `${ed}/tracks/${o.track}`,
      {
        method: 'PUT',
        headers: { ...auth, 'Content-Type': 'application/json' },
        body: JSON.stringify({ track: o.track, releases: [release] }),
      },
      `Putting version ${versionCode} on the ${o.track} track`,
    );

    await call(fetchFn, `${ed}:commit`, { method: 'POST', headers: auth }, 'Committing the edit');
    log(`Committed: ${o.pkg} ${o.name} (version code ${versionCode}) on the ${o.track} track as ${o.status}.`);
    return { versionCode, editId: edit.id };
  } catch (e) {
    try {
      await fetchFn(ed, { method: 'DELETE', headers: auth });
      log(`Edit ${edit.id} deleted; nothing was changed in Play.`);
    } catch {
      log(`Could not delete edit ${edit.id}; Play drops unused edits on its own.`);
    }
    throw e;
  }
}

/** Truncates text to at most n characters at a line or sentence boundary when possible. */
export function fit(text, n) {
  if (text.length <= n) return text;
  const head = text.slice(0, n);
  const at = Math.max(head.lastIndexOf('\n'), head.lastIndexOf('. ') + 1);
  return at > 0 ? head.slice(0, at).trim() : text.slice(0, n - 3).trimEnd() + '...';
}

/** Extracts plain-text release notes for version v from CHANGELOG.md ("## [v] - date" up to next "## ["). */
export function notesFor(changelog, v) {
  const out = [];
  let on = false;
  for (const line of changelog.split(/\r?\n/)) {
    if (line.startsWith('## [')) {
      if (on) break;
      on = line.startsWith(`## [${v}]`);
      continue;
    }
    if (on) out.push(line);
  }
  return out
    .filter((l) => !l.startsWith('#'))
    .join('\n')
    .replace(/`/g, '')
    .replace(/\*\*/g, '')
    .replace(/\s*\((?:issue )?#\d+\)/g, '')
    .replace(/\n {2,}/g, ' ')
    .replace(/\n{2,}/g, '\n')
    .trim();
}

async function main() {
  const e = process.env;
  const notes = e.NOTES_FILE ? readFileSync(e.NOTES_FILE, 'utf8') : '';
  await upload({
    keyJson: e.PLAY_SERVICE_ACCOUNT_JSON,
    pkg: e.PACKAGE,
    bundle: readFileSync(e.AAB),
    track: e.TRACK,
    status: e.STATUS,
    name: e.RELEASE_NAME,
    notes,
  });
}

if (import.meta.url === pathToFileURL(process.argv[1] || '').href) {
  main().catch((err) => {
    console.error(`::error::${String(err.message || err).replace(/\r?\n/g, ' ')}`);
    process.exit(1);
  });
}
