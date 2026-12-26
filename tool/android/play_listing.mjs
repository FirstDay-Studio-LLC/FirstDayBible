// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Puts FirstDay Bible's Google Play store listing in place with the Google Play Developer API: the texts and contact
// details in tool/android/store/, the icon, the feature graphic and the screenshots. It changes the listing only,
// never a release. Run by .github/workflows/play-listing.yml as:
//   node tool/android/play_listing.mjs <screenshots folder>
// with PLAY_SERVICE_ACCOUNT_JSON (the service account's key file, never printed) and PACKAGE.
//
// Each kind of picture is tried even if another was refused, so one run shows every problem. If any was refused nothing
// is saved: its old pictures were already cleared in the edit, and saving would leave the store without them.

import { readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { GOOGLE, PACKAGES, call, signIn } from './play_upload.mjs';

const LIMITS = { title: 30, shortDescription: 80, fullDescription: 4000 };

/** Reads listing.json and the description beside it, and checks Play's length limits. */
export function readListing(folder) {
  const l = JSON.parse(readFileSync(join(folder, 'listing.json'), 'utf8'));
  l.fullDescription = readFileSync(join(folder, l.fullDescription), 'utf8').trim();
  for (const [key, max] of Object.entries(LIMITS)) {
    if (!l[key]) throw new Error(`The listing has no ${key}.`);
    if ([...l[key]].length > max) throw new Error(`${key} is ${[...l[key]].length} characters; Play allows ${max}.`);
  }
  return l;
}

/** Saves texts, contact details and `images` ({imageType: [PNG buffers]}) in one edit, or nothing if any picture was
    refused; returns what failed. */
export async function putListing(o, { urls = GOOGLE, fetchFn = fetch, log = console.log } = {}) {
  if (!PACKAGES.includes(o.pkg)) throw new Error(`PACKAGE must be one of ${PACKAGES.join(', ')}`);
  const auth = await signIn(o.keyJson, { urls, fetchFn });
  const json = { ...auth, 'Content-Type': 'application/json' };
  const app = `applications/${encodeURIComponent(o.pkg)}`;
  const edit = await call(fetchFn, `${urls.api}/${app}/edits`, { method: 'POST', headers: auth }, 'Starting the edit');
  if (!edit.id || !/^[\w-]+$/.test(String(edit.id))) throw new Error('Starting the edit: no edit id in the answer');
  const ed = `${app}/edits/${edit.id}`;
  const { language, title, shortDescription, fullDescription, contactEmail, contactWebsite } = o.listing;
  const failed = [];
  try {
    await call(
      fetchFn,
      `${urls.api}/${ed}/details`,
      { method: 'PUT', headers: json, body: JSON.stringify({ defaultLanguage: language, contactEmail, contactWebsite }) },
      'Saving the contact details',
    );
    await call(
      fetchFn,
      `${urls.api}/${ed}/listings/${language}`,
      { method: 'PUT', headers: json, body: JSON.stringify({ language, title, shortDescription, fullDescription }) },
      'Saving the texts',
    );
    log('Texts and contact details sent.');
    for (const [type, pictures] of Object.entries(o.images)) {
      try {
        const at = `${ed}/listings/${language}/${type}`;
        await call(fetchFn, `${urls.api}/${at}`, { method: 'DELETE', headers: auth }, `Clearing ${type}`);
        for (const body of pictures) {
          await call(
            fetchFn,
            `${urls.upload}/${at}?uploadType=media`,
            { method: 'POST', headers: { ...auth, 'Content-Type': 'image/png' }, body },
            `Uploading to ${type}`,
          );
        }
        log(`${type}: ${pictures.length} uploaded.`);
      } catch (e) {
        failed.push(`${type}: ${e.message}`);
      }
    }
    if (failed.length) {
      await fetchFn(`${urls.api}/${ed}`, { method: 'DELETE', headers: auth }).catch(() => {});
      log('Nothing was saved, because a picture was refused.');
      return failed;
    }
    await call(fetchFn, `${urls.api}/${ed}:commit`, { method: 'POST', headers: auth }, 'Committing the edit');
    log(`Committed the listing of ${o.pkg}.`);
  } catch (e) {
    await fetchFn(`${urls.api}/${ed}`, { method: 'DELETE', headers: auth }).catch(() => {});
    throw e;
  }
  return failed;
}

function main() {
  const here = dirname(fileURLToPath(import.meta.url));
  const shots = process.argv[2];
  if (!shots) throw new Error('usage: play_listing.mjs <screenshots folder>');
  const pictures = (size) =>
    readdirSync(shots)
      .filter((f) => new RegExp(`^${size}-\\d-.*\\.png$`).test(f))
      .sort()
      .map((f) => readFileSync(join(shots, f)));
  const images = {
    icon: [readFileSync(join(here, '../icon/play-store-512.png'))],
    featureGraphic: [readFileSync(join(here, 'store/feature-graphic.png'))],
    phoneScreenshots: pictures('phone'),
    sevenInchScreenshots: pictures('tablet'),
    tenInchScreenshots: pictures('tablet'),
  };
  for (const [type, p] of Object.entries(images)) if (!p.length) throw new Error(`No pictures for ${type} in ${shots}.`);
  return putListing({
    keyJson: process.env.PLAY_SERVICE_ACCOUNT_JSON,
    pkg: process.env.PACKAGE,
    listing: readListing(join(here, 'store')),
    images,
  });
}

if (import.meta.url === pathToFileURL(process.argv[1] || '').href) {
  const fail = (m) => console.error(`::error::${String(m).replace(/\r?\n/g, ' ')}`);
  try {
    const failed = await main();
    failed.forEach(fail);
    if (failed.length) process.exitCode = 1;
  } catch (e) {
    fail(e.message || e);
    process.exitCode = 1;
  }
}
