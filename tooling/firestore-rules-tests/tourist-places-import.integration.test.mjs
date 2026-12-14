import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { test } from 'node:test';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';

const projectId = 'demo-myyatra-place-crud-qa';
assert.equal(process.env.GCLOUD_PROJECT, projectId);
assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^127\.0\.0\.1:\d+$/);
const importer = fileURLToPath(new URL('./import-tourist-places.mjs', import.meta.url));
const districts = JSON.parse(readFileSync(new URL('./district-content-template.json', import.meta.url)));
const run = (...args) => JSON.parse(execFileSync(process.execPath, [importer, ...args], { encoding: 'utf8' }));

test('catalog dry run, existing record preservation, counters, and repeat import', async () => {
  const app = initializeApp({ projectId });
  const db = getFirestore(app);
  try {
    const catalog = run('--validate');
    assert.equal(catalog.coverage, 77);
    assert.equal((await db.collection('places').limit(1).get()).empty, true);
    const setup = db.batch();
    for (const { id, name, province } of districts) {
      setup.create(db.doc(`districts/${id}`), { name, province });
    }
    setup.create(db.doc('internal/placeReferenceIndex'), { initialized: true });
    const existing = db.doc('places/kaski--phewa-lake');
    setup.create(existing, {
      districtId: 'kaski', name: 'Phewa Lake', category: 'Nature',
      description: 'Existing administrator content', updatedAt: FieldValue.serverTimestamp(),
    });
    setup.create(db.doc('districtPlaceCounts/kaski'), { count: 1, placeId: existing.id });
    await setup.commit();
    const original = (await existing.get()).data();
    const dry = run('--emulator');
    assert.equal(dry.wouldInsert, catalog.total - 1);
    assert.equal((await db.collection('places').get()).size, 1);
    assert.equal(run('--emulator', '--apply').inserted, catalog.total - 1);
    const repeat = run('--emulator', '--apply');
    assert.equal(repeat.inserted, 0);
    assert.equal(repeat.skipped, catalog.total);
    assert.deepEqual((await existing.get()).data(), original);
    const imported = await db.collection('places').get();
    assert.equal(imported.size, catalog.total);
    for (const doc of imported.docs) {
      assert.ok(doc.get('updatedAt')?.toDate() instanceof Date);
      assert.equal(doc.get('source'), undefined);
    }
    const kaski = await db.collection('places').where('districtId', '==', 'kaski').get();
    assert.equal(kaski.size, catalog.districtCounts.kaski);
    const counters = await db.collection('districtPlaceCounts').get();
    assert.deepEqual(Object.fromEntries(counters.docs.map((doc) => [doc.id, doc.get('count')])), catalog.districtCounts);
  } finally {
    await db.terminate();
    await deleteApp(app);
  }
});
