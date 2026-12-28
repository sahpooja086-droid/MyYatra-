// Temporary Android integration fixtures only. Run on a fresh local demo database.
import assert from 'node:assert/strict';
import {initializeApp, deleteApp} from 'firebase-admin/app';
import {getFirestore, Timestamp} from 'firebase-admin/firestore';

assert.ok(['127.0.0.1:8080', '127.0.0.1:18080'].includes(process.env.FIRESTORE_EMULATOR_HOST));
assert.equal(process.env.GCLOUD_PROJECT, 'demo-myyatra');
const app = initializeApp({projectId: 'demo-myyatra'});
try {
  const db = getFirestore(app);
  const batch = db.batch();
  const verified = Timestamp.fromDate(new Date('2026-12-20T00:00:00Z'));
  const source = 'https://ntb.gov.np/en/plan-your-trip/before-you-come/heritage-site-entry-fees';
  const permit = 'https://epermit.ntnc.org.np/';
  for (const [id, name, province, placeName, slug] of [
    ['kathmandu','Kathmandu','Bagmati','Pashupatinath Temple','pashupatinath-temple'],
    ['kaski','Kaski','Gandaki','Annapurna Conservation Area','annapurna-conservation-area'],
  ]) {
    batch.create(db.doc('districts/'+id), {name, province, description:'Local test catalog',experienceTypes:['Nature']});
    batch.create(db.doc('places/'+id+'--'+slug), {name:placeName,districtId:id,category:'Test',description:'Local test catalog'});
    batch.create(db.doc('districtPlaceCounts/'+id), {count:1});
  }
  batch.create(db.doc('places/kathmandu--pashupatinath-temple/entryRequirements/foreign'), {
    kind:'Ticket', name:'Pashupatinath Temple', visitor:'Foreign (non-SAARC)', status:'Required',
    fee:1000, currency:'NPR', validity:'Per day, per entry', verified, source,
    instructions:'Tourists can view the temple from the rear premises.',
  });
  const path = 'places/kaski--annapurna-conservation-area/entryRequirements/';
  for (const [id,visitor,fee] of [['foreign','Foreign (non-SAARC)',3000],['saarc','SAARC',1000]]) {
    batch.create(db.doc(path+id), {
      kind:'Permit', name:'Annapurna Conservation Area (age 10+)', visitor, status:'Required',
      fee, currency:'NPR', validity:'Single entry', verified, source:permit,
      documents:'Passport or valid ID for collection',
      instructions:'Carry the permit throughout your visit. Restricted areas may require separate permission.',
    });
  }
  batch.create(db.doc(path+'child'), {
    kind:'Permit', name:'Annapurna Conservation Area (under 10)', visitor:'Child',
    status:'Not Required', verified, source:permit,
  });
  await batch.commit();
} finally {
  await deleteApp(app);
}