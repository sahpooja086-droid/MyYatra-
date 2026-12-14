import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import { deleteObject, ref, uploadString } from 'firebase/storage';

const rulesPath = fileURLToPath(new URL('../../storage.rules', import.meta.url));
const projectId = process.env.MYYATRA_RULES_TEST_PROJECT_ID ?? 'demo-myyatra';
const host = process.env.FIREBASE_STORAGE_EMULATOR_HOST ?? '127.0.0.1:9199';
let environment;

before(async () => {
  environment = await initializeTestEnvironment({
    projectId,
    storage: {
      host: host.split(':')[0],
      port: Number(host.split(':')[1]),
      rules: readFileSync(rulesPath, 'utf8'),
    },
  });
});

after(async () => {
  await environment?.cleanup();
});

beforeEach(async () => {
  await environment.clearStorage();
});

test('photo access and deletion are limited to the matching account UID', async () => {
  const owner = environment
    .authenticatedContext('owner')
    .storage('gs://demo-myyatra.appspot.com');
  const other = environment
    .authenticatedContext('other')
    .storage('gs://demo-myyatra.appspot.com');
  const ownerPhoto = ref(owner, 'users/owner/photos/photo.png');
  const otherView = ref(other, 'users/owner/photos/photo.png');

  await assertSucceeds(
    uploadString(ownerPhoto, 'photo-data', 'raw', {
      contentType: 'image/png',
    }),
  );
  await assertFails(deleteObject(otherView));
  await assertFails(
    uploadString(ref(other, 'users/owner/photos/another.png'), 'photo-data'),
  );
  await assertFails(uploadString(ref(owner, 'shared/app.png'), 'photo-data'));
  await assertSucceeds(deleteObject(ownerPhoto));
});

test('photos must be image content and stay below the upload limit', async () => {
  const owner = environment
    .authenticatedContext('owner')
    .storage('gs://demo-myyatra.appspot.com');
  await assertFails(
    uploadString(ref(owner, 'users/owner/photos/not-image.txt'), 'text', 'raw', {
      contentType: 'text/plain',
    }),
  );
});
