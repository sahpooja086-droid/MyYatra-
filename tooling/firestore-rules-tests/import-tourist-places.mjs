import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { applicationDefault, deleteApp, initializeApp } from 'firebase-admin/app';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';

const production = 'myyatra-8ebf0';
const demo = 'demo-myyatra-place-crud-qa';
const sourceUrls = {
  parichaya: 'https://notes.hintplus.com.np/wp-content/uploads/2025/08/Nepal-Parichaya-English_compressed.pdf#page=442',
  koshi: 'https://ntb.gov.np/en/koshi-province',
  hill: 'https://trade.ntb.gov.np/tourist-destination/hill-stations/',
  terhathum: 'https://visit-nepal.sanothimi.com/en/districts/tehrathum',
  udayapur: 'https://giwmscdnone.gov.np/media/pdf_upload/udayapur_dvb37ts.pdf#page=123',
  siraha: 'https://salahestourism.gov.np/pages/aboutsirha.php',
  pilgrimage: 'https://ntb.gov.np/en/pilgrimage-sites',
  mahottari: 'https://www.risingnepaldaily.com/news/87689',
  bagmati: 'https://ntb.gov.np/en/bagmati-province',
  gandaki: 'https://ntb.gov.np/en/gandaki-province',
  sirubari: 'https://ntb.gov.np/sirubari',
  lumbini: 'https://trade.ntb.gov.np/tourist-destination/lumbini/',
  lumbiniprov: 'https://ntb.gov.np/en/lumbini-province',
  lumbinistudy: 'https://ppc.lumbini.gov.np/media/publications/Resource_Mapping_and_Growth_Diagnostic_Study_OF_Lumbini_Province.pdf#page=143',
  lumbinidc: 'https://tdc.lumbini.gov.np/pages/maindestinations',
  lumbinifed: 'https://www.tourismnpl.gov.np/ProvinceDetail/5/report',
  karnali: 'https://karnali.digital/wp-content/uploads/2025/03/Karnali-Province-Tourism-Master-Plan.pdf',
  west: 'https://giwmscdntwo.gov.np/media/pdf_upload/SP%20Tourism%20Master%20Plan%20Report%20-final%20revised-web%20version%202023_5lvnqot.pdf',
  panchthar: 'https://daopanchthar.moha.gov.np/en/page/pa-rama-kha-para-yataka-ya-sa-thalhara',
  khotang: 'https://diktelrupakotmajhuwagadimun.gov.np/en/node/4',
  saptari: 'https://dor.gov.np/uploads/publication/publication_1580719702.pdf#page=99',
  sindhuli: 'https://daosindhuli.moha.gov.np/en/page/district-profile-2',
};
const categories = {
  N: 'Nature', A: 'Adventure', C: 'Culture', H: 'Historical',
  F: 'Food', R: 'Religious/Spiritual',
};
const slug = (value) => value.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');
const directory = readFileSync(new URL('../../lib/data/nepal_district_directory.dart', import.meta.url), 'utf8');
const districtBlock = directory.match(/districtsByProvince = \{([\s\S]*?)\};/)?.[1] ?? '';
const districts = new Map();
for (const [, province, names] of districtBlock.matchAll(/'([^']+)': \[([^\]]+)\]/g)) {
  for (const [, name] of names.matchAll(/'([^']+)'/g)) {
    const id = { Nawalpur: 'nawalparasi-east', Parasi: 'nawalparasi-west' }[name] ?? slug(name);
    districts.set(id, { name, province });
  }
}
const categoryBlock = directory.match(/experienceCategories = \[([\s\S]*?)\];/)?.[1] ?? '';
const actualCategories = [...categoryBlock.matchAll(/'([^']+)'/g)].map((match) => match[1]);
if (districts.size !== 77 || actualCategories.join('|') !== Object.values(categories).join('|')) {
  throw new Error('The MyYatra district directory or category list changed. Review the importer.');
}

const dataset = readFileSync(new URL('./nepal-tourist-places.psv', import.meta.url), 'utf8');
const places = new Map();
const byDistrict = Object.fromEntries([...districts.keys()].map((id) => [id, []]));
for (const [index, line] of dataset.trimEnd().split(/\r?\n/).entries()) {
  const [districtId, code, name, description, source = 'parichaya', ...extra] = line.split('|');
  const id = name && `${districtId}--${slug(name)}`;
  if (!districts.has(districtId) || !categories[code] || !name || !slug(name) || name.length > 120 ||
      !description || description.length > 2000 || name !== name.trim() ||
      description !== description.trim() || !Object.hasOwn(sourceUrls, source) || extra.length ||
      places.has(id)) {
    throw new Error(`Invalid or duplicate catalog row ${index + 1}: ${id ?? line}`);
  }
  const record = { id, districtId, name, category: categories[code], description, source: sourceUrls[source] };
  places.set(id, record);
  byDistrict[districtId].push(record);
}

// Hash normalized input, including provenance, so approval is portable across line endings.
const sha256 = createHash('sha256').update(JSON.stringify([...places.values()])).digest('hex');
const counts = Object.fromEntries(Object.entries(byDistrict).map(([id, records]) => [id, records.length]));
const coverage = Object.values(counts).filter(Boolean).length;
const summary = { total: places.size, coverage, districtCounts: counts, sha256 };
const args = process.argv.slice(2);
const local = args.includes('--emulator');
const write = args.includes('--apply');
const cli = args.includes('--firebase-cli');
const approved = args.find((arg) => arg.startsWith('--approved-sha256='))?.split('=')[1];
if (args.some((arg) => !['--validate', '--emulator', '--apply', '--firebase-cli'].includes(arg) &&
    !arg.startsWith('--approved-sha256=')) ||
    (args.includes('--validate') && args.length !== 1) ||
    (cli && (local || write)) || (approved && (!write || local))) {
  throw new Error('Invalid flags. See tourist-places-import.md.');
}

if (args.includes('--validate')) {
  console.log(JSON.stringify(summary, null, 2));
} else {
  const loopback = /^(127\.0\.0\.1|localhost):\d+$/;
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  if (local ? !loopback.test(host ?? '') || process.env.GCLOUD_PROJECT !== demo : !!host) {
    throw new Error('Use the expected isolated demo project or unset the Firestore emulator host.');
  }
  if (write && !local && approved !== sha256) {
    throw new Error('Production import requires --approved-sha256 matching the reviewed dataset.');
  }
  const projectId = local ? demo : production;
  const app = cli ? null : initializeApp(local ? { projectId } : { projectId, credential: applicationDefault() });
  const db = app ? getFirestore(app) : null;
  try {
    const ready = db?.doc('internal/placeReferenceIndex');
    const [catalog, existing, counters, index] = cli ? await firebaseCliDryRun() : await Promise.all([
      db.collection('districts').get(), db.collection('places').get(),
      db.collection('districtPlaceCounts').get(), ready.get(),
    ]);
    if (index.get('initialized') !== true) throw new Error('The Place reference index is not initialized.');
    const liveDistricts = new Map(catalog.docs.map((doc) => [doc.id, doc.data()]));
    for (const [id, district] of districts) checkDistrict(id, district, liveDistricts.get(id));

    const existingByDistrict = new Map();
    for (const doc of existing.docs) {
      const districtId = doc.get('districtId');
      const name = doc.get('name');
      if (!districts.has(districtId) || typeof name !== 'string' || !slug(name)) {
        throw new Error(`Existing Place ${doc.id} needs manual review before import.`);
      }
      const records = existingByDistrict.get(districtId) ?? [];
      records.push(doc);
      existingByDistrict.set(districtId, records);
    }
    const counterValues = new Map(counters.docs.map((doc) => [doc.id, doc.get('count')]));
    for (const id of new Set([...districts.keys(), ...counterValues.keys()])) {
      checkCount(id, counterValues.get(id) ?? 0, (existingByDistrict.get(id) ?? []).length);
    }
    const existingIds = new Set(existing.docs.map((doc) => doc.id));
    const conflicts = [...places.values()].filter((row) => existingIds.has(row.id) &&
      !existingByDistrict.get(row.districtId)?.some((doc) => doc.id === row.id && slug(doc.get('name')) === slug(row.name)));
    if (conflicts.length) throw new Error(`Canonical Place IDs conflict: ${conflicts.map((row) => row.id).join(', ')}`);
    let inserted = 0;
    let skipped = 0;
    for (const [districtId, rows] of Object.entries(byDistrict)) {
      if (!rows.length) continue;
      const existingNames = new Set((existingByDistrict.get(districtId) ?? []).map((doc) => slug(doc.get('name'))));
      const wouldInsert = rows.filter((row) => !existingNames.has(slug(row.name))).length;
      const result = write
        ? await db.runTransaction(async (transaction) => {
            const counter = db.doc(`districtPlaceCounts/${districtId}`);
            const districtDoc = db.doc(`districts/${districtId}`);
            const query = db.collection('places').where('districtId', '==', districtId);
            const [liveIndex, liveDistrict, liveCounter, current] = await Promise.all([
              transaction.get(ready), transaction.get(districtDoc), transaction.get(counter), transaction.get(query),
            ]);
            if (liveIndex.get('initialized') !== true) throw new Error('The Place reference index changed.');
            checkDistrict(districtId, districts.get(districtId), liveDistrict.data());
            checkCount(districtId, liveCounter.exists ? liveCounter.get('count') : 0, current.size);
            const names = new Set(current.docs.map((doc) => slug(doc.get('name'))));
            const missing = rows.filter((row) => !names.has(slug(row.name)));
            for (const { id, source, ...fields } of missing) {
              transaction.create(db.doc(`places/${id}`), { ...fields, updatedAt: FieldValue.serverTimestamp() });
            }
            if (missing.length) {
              transaction.set(counter, {
                count: current.size + missing.length,
                placeId: missing.at(-1).id,
              }, { merge: true });
            }
            return missing.length;
          })
        : wouldInsert;
      inserted += result;
      skipped += rows.length - result;
    }
    console.log(JSON.stringify({
      projectId, mode: write ? 'apply' : 'dry-run', canonicalDistricts: districts.size,
      existingPlaces: existing.size, existingCounters: counters.size,
      [write ? 'inserted' : 'wouldInsert']: inserted, skipped, ...summary,
    }, null, 2));
  } finally {
    if (app) {
      await db.terminate();
      await deleteApp(app);
    }
  }
}

function checkDistrict(id, expected, actual) {
  if (actual?.name !== expected.name || actual?.province !== expected.province) {
    throw new Error(`Canonical district does not match Firestore: ${id}`);
  }
}

function checkCount(id, count, actual) {
  if (!districts.has(id) || !Number.isSafeInteger(count) || count !== actual) {
    throw new Error(`Place count mismatch for ${id}: expected ${actual}, stored ${count}`);
  }
}

// Firebase CLI credentials are used only for read-only REST calls.
async function firebaseCliDryRun() {
  const require = createRequire(import.meta.url);
  const root = process.platform === 'win32'
    ? join(process.env.APPDATA, 'npm', 'node_modules')
    : execFileSync('npm', ['root', '-g'], { encoding: 'utf8' }).trim();
  const cliPath = join(root, 'firebase-tools', 'lib');
  const { selectAccount, setActiveAccount } = require(join(cliPath, 'auth.js'));
  const { requireAuth } = require(join(cliPath, 'requireAuth.js'));
  const { getAccessToken } = require(join(cliPath, 'apiv2.js'));
  const options = { project: production };
  const account = selectAccount(undefined, process.cwd());
  if (account) setActiveAccount(options, account);
  await requireAuth(options);
  const headers = { Authorization: `Bearer ${await getAccessToken()}` };
  const database = `https://firestore.googleapis.com/v1/projects/${production}/databases/(default)`;
  async function read(url) {
    const response = await fetch(url, { headers });
    if (!response.ok) throw new Error(`Firestore read failed with HTTP ${response.status}: ${url}`);
    return response.json();
  }
  function snapshot(document) {
    const fields = Object.fromEntries(Object.entries(document.fields ?? {}).map(([key, field]) =>
      [key, field.integerValue === undefined ? field.stringValue ?? field.booleanValue : Number(field.integerValue)]));
    return { id: document.name.split('/').at(-1), get: (key) => fields[key], data: () => fields };
  }
  async function collection(name) {
    const docs = [];
    let nextPageToken = '';
    do {
      const params = new URLSearchParams({ pageSize: '300' });
      if (nextPageToken) params.set('pageToken', nextPageToken);
      const page = await read(`${database}/documents/${name}?${params}`);
      docs.push(...(page.documents ?? []).map(snapshot));
      nextPageToken = page.nextPageToken;
    } while (nextPageToken);
    return { docs, size: docs.length };
  }
  const location = await read(database);
  if (location.locationId !== 'nam5') throw new Error(`Unexpected Firestore location: ${location.locationId}`);
  return Promise.all([
    collection('districts'), collection('places'), collection('districtPlaceCounts'),
    read(`${database}/documents/internal/placeReferenceIndex`).then(snapshot),
  ]);
}
