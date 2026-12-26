// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Tests for play_listing.mjs against a stand-in Google Play API (no network):
//   node --test tool/android/play_listing.test.mjs

import test from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { putListing, readListing } from './play_listing.mjs';

const { privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const keyJson = JSON.stringify({
  type: 'service_account',
  client_email: 'play@x.iam.gserviceaccount.com',
  private_key: privateKey.export({ type: 'pkcs8', format: 'pem' }),
});
const urls = { token: 'https://t.test/token', api: 'https://p.test/v3', upload: 'https://p.test/upload/v3' };
const listing = readListing(fileURLToPath(new URL('./store', import.meta.url)));
const png = Buffer.from('png');
const opts = { keyJson, pkg: 'app.firstdaystudio.bible', listing, images: { icon: [png], phoneScreenshots: [png, png] } };

function stand(fail) {
  const calls = [];
  const fetchFn = async (url, init = {}) => {
    calls.push(`${init.method} ${url.replace('/applications/app.firstdaystudio.bible', '')}`);
    if (fail && url.includes(fail)) return new Response('{"error":"no"}', { status: 400 });
    if (url === urls.token) return new Response('{"access_token":"tok"}');
    if (url.endsWith('/edits')) return new Response('{"id":"e1"}');
    return new Response('{}');
  };
  return { calls, fetchFn };
}

test('the listing in the repository fits Play and is complete', () => {
  assert.equal(listing.title, 'FirstDay Bible');
  assert.ok(listing.fullDescription.length > 500);
});

test('saves texts and pictures, then commits', async () => {
  const s = stand();
  assert.deepEqual(await putListing(opts, { urls, fetchFn: s.fetchFn, log() {} }), []);
  assert.deepEqual(s.calls, [
    'POST https://t.test/token',
    'POST https://p.test/v3/edits',
    'PUT https://p.test/v3/edits/e1/details',
    'PUT https://p.test/v3/edits/e1/listings/en-US',
    'DELETE https://p.test/v3/edits/e1/listings/en-US/icon',
    'POST https://p.test/upload/v3/edits/e1/listings/en-US/icon?uploadType=media',
    'DELETE https://p.test/v3/edits/e1/listings/en-US/phoneScreenshots',
    'POST https://p.test/upload/v3/edits/e1/listings/en-US/phoneScreenshots?uploadType=media',
    'POST https://p.test/upload/v3/edits/e1/listings/en-US/phoneScreenshots?uploadType=media',
    'POST https://p.test/v3/edits/e1:commit',
  ]);
});

test('a refused picture is reported, the others are tried, and nothing is saved', async () => {
  const s = stand('/icon');
  const failed = await putListing(opts, { urls, fetchFn: s.fetchFn, log() {} });
  assert.equal(failed.length, 1);
  assert.match(failed[0], /^icon: /);
  assert.ok(s.calls.some((c) => c.includes('/phoneScreenshots?')));
  assert.ok(!s.calls.some((c) => c.endsWith(':commit')));
  assert.equal(s.calls.at(-1), 'DELETE https://p.test/v3/edits/e1');
});

test('refused texts commit nothing', async () => {
  const s = stand('/details');
  await assert.rejects(putListing(opts, { urls, fetchFn: s.fetchFn, log() {} }), /contact details/);
  assert.equal(s.calls.at(-1), 'DELETE https://p.test/v3/edits/e1');
});
