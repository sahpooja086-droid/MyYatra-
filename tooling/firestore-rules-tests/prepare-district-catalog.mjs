import { readFile } from 'node:fs/promises';
import { applicationDefault, deleteApp, initializeApp } from 'firebase-admin/app';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';

const [mode, dataset, project, ...extra] = process.argv.slice(2);
const offline = mode === '--validate' || mode === '--review';
if (!['--review', '--validate', '--dry-run', '--apply'].includes(mode) || !dataset ||
    extra.length || (offline ? project : !project)) {
  throw new Error('Use --review/--validate DATASET or --dry-run/--apply DATASET PROJECT.');
}

const rules = await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8');
const catalog = new Map([...rules.matchAll(/'([^']+)': \{'id': '([^']+)', 'province': '([^']+)'\}/g)]
  .map(([, name, id, province]) => [id, { name, province }]));
const allowedCategories = new Set(['Nature', 'Adventure', 'Culture', 'Historical', 'Food', 'Religious/Spiritual']);
const travelFields = [
  'description', 'bestSeason', 'estimatedCost', 'transportNotes',
  'safetyTips', 'festivals', 'localFood',
];
const structuredFields = ['estimatedCostMin', 'estimatedCostMax', 'seasonTags'];
const seasonOptions = new Set(['spring', 'monsoon', 'summer', 'winter']);
const rows = JSON.parse(await readFile(dataset, 'utf8'));
const seen = new Set();
if (catalog.size !== 77 || !Array.isArray(rows) || rows.length !== 77) {
  throw new Error('The dataset must cover all 77 canonical districts.');
}
for (const row of rows) {
  const district = catalog.get(row?.id);
  if (!district || seen.has(row.id) || row.name !== district.name || row.province !== district.province) {
    throw new Error('Dataset has an invalid or duplicate canonical identity.');
  }
  seen.add(row.id);
}
const reviewedFields = [...travelFields, 'experienceTypes', 'lessExplored'];
const missing = Object.fromEntries(reviewedFields.map((key) => [key, 0]));
const mustHave = new Set(['description', 'experienceTypes']);
function isHttps(value) {
  if (typeof value !== 'string' || value.length > 2048) return false;
  try {
    const url = new URL(value);
    return url.protocol === 'https:' && !!url.hostname && !url.username && !url.password;
  } catch {
    return false;
  }
}
for (const row of rows) {
  const date = row.reviewedOn;
  if (typeof date !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(date) ||
      Number.isNaN(Date.parse(date)) || new Date(date).toISOString().slice(0, 10) !== date ||
      !isHttps(row.source) || !Array.isArray(row.experienceTypes) ||
      new Set(row.experienceTypes).size !== row.experienceTypes.length ||
      row.experienceTypes.some((category) => !allowedCategories.has(category)) ||
      (row.lessExplored !== null && typeof row.lessExplored !== 'boolean')) {
    throw new Error(`Invalid review data for ${row.id}.`);
  }
  for (const key of reviewedFields) {
    const value = row[key];
    if (travelFields.includes(key) &&
        (typeof value !== 'string' || value.length > 2000 || value.trim() !== value)) {
      throw new Error(`Invalid ${key} for ${row.id}.`);
    }
    const absent = value === '' || value === null || (Array.isArray(value) && !value.length);
    if (absent) {
      missing[key]++;
      if ((mode !== '--review' && mustHave.has(key)) ||
          typeof row.gaps?.[key] !== 'string' || !row.gaps[key].trim()) {
        throw new Error(`Missing ${key} or review reason for ${row.id}.`);
      }
    } else if (!isHttps(row.fieldSources?.[key])) {
      throw new Error(`Missing field source for ${row.id}.${key}.`);
    }
  }
  if (row.reviewNotes !== undefined &&
      (typeof row.reviewNotes !== 'string' || !row.reviewNotes.trim() || row.reviewNotes.length > 2000)) {
    throw new Error(`Invalid review note for ${row.id}.`);
  }
  const hasMin = row.estimatedCostMin !== undefined && row.estimatedCostMin !== null;
  const hasMax = row.estimatedCostMax !== undefined && row.estimatedCostMax !== null;
  if (hasMin !== hasMax) {
    throw new Error(`Both estimated costs or neither are required for ${row.id}.`);
  }
  if (hasMin && (!Number.isInteger(row.estimatedCostMin) || row.estimatedCostMin < 0 ||
      !Number.isInteger(row.estimatedCostMax) || row.estimatedCostMax < row.estimatedCostMin ||
      row.estimatedCostMax > 1000000)) {
    throw new Error(`Invalid structured cost for ${row.id}.`);
  }
  if (row.seasonTags !== undefined &&
      (!Array.isArray(row.seasonTags) || row.seasonTags.length > 4 ||
       new Set(row.seasonTags).size !== row.seasonTags.length ||
       row.seasonTags.some((season) => !seasonOptions.has(season)))) {
    throw new Error(`Invalid season tags for ${row.id}.`);
  }
}
console.log(JSON.stringify({ canonicalDistricts: seen.size, missing }));
if (!offline) {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  const cloud = project === 'myyatra-8ebf0' && !host;
  const demo = /^demo-myyatra(?:-[a-z0-9-]+)?$/.test(project) &&
    /^(?:127\.0\.0\.1|localhost):[0-9]{1,5}$/.test(host ?? '');
  if (!cloud && !demo) throw new Error('Target must be myyatra-8ebf0 or an isolated loopback demo emulator.');
  if (cloud && mode === '--apply' && process.env.MYYATRA_APPROVED_CLOUD_PROJECT !== project) {
    throw new Error('Cloud apply requires explicit approval for the named project.');
  }

  const app = initializeApp(cloud ? { projectId: project, credential: applicationDefault() } : { projectId: project });
  const db = getFirestore(app);
  try {
    const plan = await db.runTransaction(async (tx) => {
      const marker = db.doc('internal/placeReferenceIndex');
      const [districts, places, counters, currentMarker] = await Promise.all([
        tx.get(db.collection('districts')), tx.get(db.collection('places')),
        tx.get(db.collection('districtPlaceCounts')), tx.get(marker),
      ]);
      const exists = new Set();
      for (const doc of districts.docs) {
        const expected = catalog.get(doc.id);
        if (!expected || doc.get('name') !== expected.name || doc.get('province') !== expected.province) {
          throw new Error('Existing district identity needs manual review.');
        }
        exists.add(doc.id);
      }
      const totals = new Map();
      for (const doc of places.docs) {
        const districtId = doc.get('districtId');
        if (!exists.has(districtId)) throw new Error('Existing place has a missing or noncanonical district.');
        totals.set(districtId, (totals.get(districtId) ?? 0) + 1);
      }
      if (currentMarker.exists) {
        const actual = new Map(counters.docs.map((doc) => [doc.id, doc.get('count')]));
        if (currentMarker.get('initialized') !== true ||
            counters.docs.some((doc) => !catalog.has(doc.id) || doc.get('count') !== (totals.get(doc.id) ?? 0)) ||
            [...totals].some(([id, count]) => actual.get(id) !== count)) {
          throw new Error('Existing place reference index needs manual review.');
        }
      } else if (!counters.empty) {
        throw new Error('Existing counters without a marker need manual review.');
      }

      const missing = rows.filter((row) => !exists.has(row.id));
      if (mode === '--apply') {
        for (const row of missing) {
          const { id, name, province, experienceTypes, lessExplored } = row;
          const details = Object.fromEntries(
            travelFields.filter((key) => row[key] !== '').map((key) => [key, row[key]]),
          );
          const structured = Object.fromEntries(
            structuredFields.filter((key) => row[key] !== undefined && row[key] !== null)
              .filter((key) => key !== 'seasonTags' || row[key].length)
              .map((key) => [key, row[key]]),
          );
          tx.create(db.doc(`districts/${id}`), {
            name, province, experienceTypes, ...details, ...structured,
            ...(lessExplored === null ? {} : { lessExplored }),
            research: {
              source: row.source,
              reviewedOn: row.reviewedOn,
              fieldSources: row.fieldSources,
              ...(row.reviewNotes ? { reviewNotes: row.reviewNotes } : {}),
            },
            updatedAt: FieldValue.serverTimestamp(),
          });
        }
        if (!currentMarker.exists) {
          for (const [id, count] of totals) tx.create(db.doc(`districtPlaceCounts/${id}`), { count });
          tx.create(marker, { initialized: true });
        }
      }
      return { project, mode, districtsToCreate: missing.length, existingDistrictsPreserved: exists.size,
        countersToCreate: currentMarker.exists ? 0 : totals.size, initializePlaceIndex: !currentMarker.exists };
    }, mode === '--dry-run' ? { readOnly: true } : undefined);
    console.log(JSON.stringify(plan));
  } finally {
    await db.terminate();
    await deleteApp(app);
  }
}
