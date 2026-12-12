// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Tests for play_upload.mjs against a stand-in Google Play API (no network):
//   node --test tool/android/play_upload.test.mjs

import test from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync, createVerify } from 'node:crypto';
import { upload, readKey, notesFor, assertion, fit } from './play_upload.mjs';

const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const PEM = privateKey.export({ type: 'pkcs8', format: 'pem' });
const KEY = JSON.stringify({ type: 'service_account', client_email: 'play@x.iam.gserviceaccount.com', private_key: PEM });
const URLS = { token: 'https://t.test/token', api: 'https://p.test/v3', upload: 'https://p.test/upload/v3' };
const AAB = Buffer.concat([Buffer.from([0x50, 0x4b, 0x03, 0x04]), Buffer.alloc(100, 7)]);
const OPTS = {
  keyJson: KEY,
  pkg: 'app.firstdaystudio.bible',
  bundle: AAB,
  track: 'internal',
  status: 'draft',
  name: '1.0.0',
};

function stand(fail) {
  const calls = [];
  const fetchFn = async (url, init = {}) => {
    calls.push({ url, method: init.method || 'GET', headers: init.headers || {}, body: init.body });
    const ok = (o) => new Response(JSON.stringify(o), { status: 200 });
    if (fail && url.includes(fail)) return new Response('{"error":{"message":"no"}}', { status: 400 });
    if (url === URLS.token) {
      const a = new URLSearchParams(init.body).get('assertion');
      const [h, b, s] = a.split('.');
      const v = createVerify('RSA-SHA256');
      v.update(`${h}.${b}`);
      assert.ok(v.verify(publicKey, Buffer.from(s, 'base64url')), 'token signed with the key');
      const claims = JSON.parse(Buffer.from(b, 'base64url'));
      assert.equal(claims.scope, 'https://www.googleapis.com/auth/androidpublisher');
      assert.equal(claims.aud, URLS.token);
      return ok({ access_token: 'tok123' });
    }
    if (url.endsWith('/edits') && init.method === 'POST') return ok({ id: 'e1' });
    if (url.includes('/bundles?uploadType=media')) return ok({ versionCode: 4 });
    if (url.includes('/tracks/')) return ok({});
    if (url.endsWith(':commit')) return ok({ id: 'e1' });
    if (init.method === 'DELETE') return new Response('', { status: 204 });
    return new Response('not found', { status: 404 });
  };
  return { calls, fetchFn };
}

test('uploads, puts the version on the track as a draft, commits', async () => {
  const s = stand();
  const r = await upload({ ...OPTS, notes: 'First public release.' }, { urls: URLS, fetchFn: s.fetchFn, log() {} });
  assert.deepEqual(r, { versionCode: 4, editId: 'e1' });
  assert.deepEqual(s.calls.map((c) => `${c.method} ${c.url}`), [
    'POST https://t.test/token',
    'POST https://p.test/v3/applications/app.firstdaystudio.bible/edits',
    'POST https://p.test/upload/v3/applications/app.firstdaystudio.bible/edits/e1/bundles?uploadType=media',
    'PUT https://p.test/v3/applications/app.firstdaystudio.bible/edits/e1/tracks/internal',
    'POST https://p.test/v3/applications/app.firstdaystudio.bible/edits/e1:commit',
  ]);
  assert.equal(s.calls[1].headers.Authorization, 'Bearer tok123');
  assert.equal(s.calls[2].body, AAB);
  assert.deepEqual(JSON.parse(s.calls[3].body), {
    track: 'internal',
    releases: [
      {
        name: '1.0.0',
        versionCodes: ['4'],
        status: 'draft',
        releaseNotes: [{ language: 'en-US', text: 'First public release.' }],
      },
    ],
  });
});

test('a failed step deletes the edit and nothing is committed', async () => {
  const s = stand('/tracks/');
  await assert.rejects(
    upload(OPTS, { urls: URLS, fetchFn: s.fetchFn, log() {} }),
    /Putting version 4 on the internal track failed: HTTP 400/,
  );
  assert.equal(s.calls.at(-1).method, 'DELETE');
  assert.equal(s.calls.at(-1).url, 'https://p.test/v3/applications/app.firstdaystudio.bible/edits/e1');
  assert.ok(!s.calls.some((c) => c.url.endsWith(':commit')));
});

test('a failed sign-in stops before any edit', async () => {
  const s = stand('t.test/token');
  await assert.rejects(upload(OPTS, { urls: URLS, fetchFn: s.fetchFn, log() {} }), /Signing in as the service account failed/);
  assert.equal(s.calls.length, 1);
});

test('refuses bad input before any network call', async () => {
  for (const [bad, re] of [
    [{ pkg: 'com.example.other' }, /PACKAGE/],
    [{ pkg: 'app.firstdaystudio.remote' }, /PACKAGE/],
    [{ track: 'qa' }, /TRACK/],
    [{ track: 'production' }, /TRACK/],
    [{ track: 'beta' }, /TRACK/],
    [{ track: 'alpha' }, /TRACK/],
    [{ status: 'halted' }, /STATUS/],
    [{ name: '1.0' }, /RELEASE_NAME/],
    [{ bundle: Buffer.from('not a zip') }, /not an Android App Bundle/],
    [{ bundle: Buffer.alloc(0) }, /empty/],
    [{ keyJson: '{"type":"authorized_user"}' }, /not a service account key/],
    [{ keyJson: 'nope' }, /not a JSON key file/],
  ]) {
    const s = stand();
    await assert.rejects(upload({ ...OPTS, ...bad }, { urls: URLS, fetchFn: s.fetchFn, log() {} }), re);
    assert.equal(s.calls.length, 0);
  }
});

test('error messages never contain the private key', () => {
  try {
    readKey(JSON.stringify({ type: 'x', private_key: PEM }));
    assert.fail();
  } catch (e) {
    assert.ok(!e.message.includes('PRIVATE KEY'));
  }
});

test('release notes come from the changelog section, plain text, at most 500 characters sent', async () => {
  const log =
    '# Changelog\n\n## [1.0.0] - 2026-12-12\n### Added\n- **Offline Bible**:\n  KJV, BSB, WEB, ASV (issue #1).\n\n## [0.1.0] - 2026-12-07\n- old\n';
  assert.equal(notesFor(log, '1.0.0'), '- Offline Bible: KJV, BSB, WEB, ASV.');
  assert.equal(notesFor(log, '9.9.9'), '');
  const s = stand();
  await upload({ ...OPTS, notes: 'a'.repeat(900) }, { urls: URLS, fetchFn: s.fetchFn, log() {} });
  assert.equal(JSON.parse(s.calls[3].body).releases[0].releaseNotes[0].text.length, 500);
});

test('the token request is a JWT that expires in 10 minutes', () => {
  const a = assertion('e@x', PEM, 'https://t.test/token', 1000);
  const c = JSON.parse(Buffer.from(a.split('.')[1], 'base64url'));
  assert.deepEqual([c.iss, c.iat, c.exp], ['e@x', 1000, 1600]);
});

test('long notes are cut at a line or sentence end', () => {
  const a = '- ' + 'x'.repeat(300) + '.\n- ' + 'y'.repeat(300);
  assert.equal(fit(a, 500), '- ' + 'x'.repeat(300) + '.');
  assert.equal(fit('z'.repeat(600), 500).length, 500);
  assert.equal(fit('short', 500), 'short');
});
