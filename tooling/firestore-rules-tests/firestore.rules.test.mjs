import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, test } from 'node:test';
import { fileURLToPath } from 'node:url';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  deleteField,
  doc,
  getDoc,
  getDocs,
  getDocsFromServer,
  orderBy,
  query,
  runTransaction,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';

const rulesPath = fileURLToPath(new URL('../../firestore.rules', import.meta.url));
const projectId =
  process.env.MYYATRA_RULES_TEST_PROJECT_ID ?? 'demo-myyatra';
let testEnvironment;

before(async () => {
  testEnvironment = await initializeTestEnvironment({
    projectId,
    firestore: {
      host: process.env.FIRESTORE_EMULATOR_HOST?.split(':')[0] ?? '127.0.0.1',
      port: Number(process.env.FIRESTORE_EMULATOR_HOST?.split(':')[1] ?? 8080),
      rules: readFileSync(rulesPath, 'utf8'),
    },
  });
});

after(async () => {
  await testEnvironment?.cleanup();
});

beforeEach(async () => {
  await testEnvironment.clearFirestore();
  await testEnvironment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'internal', 'placeReferenceIndex'), {
      initialized: true,
    });
  });
});

test('travel habit origin and numeric budget bounds stay private and validated', async () => {
  const path = ['users', 'traveler', 'travelHabits', 'current'];
  const ref = doc(testEnvironment.authenticatedContext('traveler').firestore(), ...path);
  const data = {travelFrequency: 'Frequently', travelStyle: 'Nature', usualCompanions: 'Solo',
    startingDistrictId: 'kaski', budgetMinimumNpr: 100, budgetMaximumNpr: 500, updatedAt: serverTimestamp()};
  await assertSucceeds(setDoc(ref, data));
  await assertFails(updateDoc(ref, {budgetMinimumNpr: -1}));
  await assertFails(updateDoc(ref, {budgetMaximumNpr: 99}));
  await assertFails(updateDoc(ref, {startingDistrictId: 'bad/path'}));
  await assertFails(getDoc(doc(testEnvironment.authenticatedContext('other').firestore(), ...path)));
});

test('Journey Insights owner can save derived gaps without widening private or catalog access', async () => {
  const owner = testEnvironment.authenticatedContext('traveler').firestore();
  const other = testEnvironment.authenticatedContext('other').firestore();
  const anonymous = testEnvironment.unauthenticatedContext().firestore();
  const insightsPath = ['users', 'traveler', 'insights', 'current'];
  const insights = {
    traits: [],
    dnaSummary: '',
    dnaScores: {},
    gapVisited: 0,
    gapTarget: 0,
    gapUnvisited: [],
    gapMissingTypes: [],
    gapCoverage: 0,
    gapExperienceCounts: {
      Nature: 0,
      Adventure: 0,
      Culture: 0,
      Historical: 0,
      Food: 0,
      'Religious/Spiritual': 0,
    },
    gapRecordedVisits: 0,
    gapLowVisitThreshold: 2,
    recommendations: [],
    updatedAt: serverTimestamp(),
  };

  await assertSucceeds(setDoc(doc(owner, ...insightsPath), insights));
  assert.equal((await assertSucceeds(getDoc(doc(owner, ...insightsPath)))).exists(), true);
  assert.equal((await assertSucceeds(getDocs(collection(owner, 'users', 'traveler', 'insights')))).size, 1);
  await assertFails(getDoc(doc(other, ...insightsPath)));
  await assertFails(getDoc(doc(anonymous, ...insightsPath)));
  await assertFails(setDoc(doc(other, ...insightsPath), insights));
  await assertFails(updateDoc(doc(owner, ...insightsPath), {
    gapExperienceCounts: {Nature: 'two'},
  }));
  await assertFails(updateDoc(doc(owner, ...insightsPath), {gapRecordedVisits: -1}));

  await testEnvironment.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'users', 'traveler', 'visits', 'visit-1'), {districtId: 'kaski'});
    await setDoc(doc(db, 'districts', 'kaski'), {name: 'Kaski'});
    await setDoc(doc(db, 'places', 'p1'), {name: 'Lake'});
  });
  assert.equal((await assertSucceeds(getDocs(collection(owner, 'users', 'traveler', 'visits')))).size, 1);
  await assertFails(getDocs(collection(other, 'users', 'traveler', 'visits')));
  assert.equal((await assertSucceeds(getDoc(doc(anonymous, 'districts', 'kaski')))).exists(), true);
  assert.equal((await assertSucceeds(getDoc(doc(anonymous, 'places', 'p1')))).exists(), true);
});

for (const kind of ['trips', 'treks']) {
  const record = () => ({
    destination: 'Manang', description: 'Trail', status: 'planned',
    startDate: Timestamp.fromMillis(1000), endDate: Timestamp.fromMillis(2000),
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
  });
  const path = ['users', 'traveler', kind, 'journey'];

  test(`${kind} allow owner CRUD and ordered profile reads only`, async () => {
    const db = testEnvironment.authenticatedContext('traveler').firestore();
    const ref = doc(db, ...path);
    await assertSucceeds(setDoc(ref, record()));
    await assertSucceeds(updateDoc(ref, {status: 'completed', updatedAt: serverTimestamp()}));
    assert.equal((await getDoc(ref)).data().status, 'completed');
    assert.equal((await getDocs(query(ref.parent, orderBy('startDate', 'desc')))).size, 1);
    for (const context of [
      testEnvironment.unauthenticatedContext(),
      testEnvironment.authenticatedContext('other'),
      testEnvironment.authenticatedContext('admin', {admin: true}),
    ]) {
      const foreign = doc(context.firestore(), ...path);
      await assertFails(getDoc(foreign));
      await assertFails(getDocs(foreign.parent));
      await assertFails(setDoc(doc(foreign.parent, 'new'), record()));
      await assertFails(updateDoc(foreign, {status: 'planned', updatedAt: serverTimestamp()}));
      await assertFails(deleteDoc(foreign));
    }
    await assertSucceeds(deleteDoc(ref));
  });

  test(`${kind} reject invalid payloads and changed creation dates`, async () => {
    const ref = doc(testEnvironment.authenticatedContext('traveler').firestore(), ...path);
    for (const bad of [
      {destination: '  '}, {destination: 'x'.repeat(121)}, {description: 42},
      {description: 'x'.repeat(1001)}, {status: 'unknown'}, {startDate: 'today'},
      {endDate: Timestamp.fromMillis(0)}, {uid: 'other'},
      {createdAt: Timestamp.fromMillis(1)}, {updatedAt: Timestamp.fromMillis(1)},
    ]) {
      await assertFails(setDoc(ref, {...record(), ...bad}));
    }
    await assertSucceeds(setDoc(ref, record()));
    await assertFails(updateDoc(ref, {createdAt: Timestamp.fromMillis(1), updatedAt: serverTimestamp()}));
    await assertFails(updateDoc(ref, {status: deleteField(), updatedAt: serverTimestamp()}));
  });
}

test('district pages can record a canonical undated visit for the owner only', async () => {
  const owner = testEnvironment.authenticatedContext('traveler').firestore();
  const other = testEnvironment.authenticatedContext('other').firestore();
  const anonymous = testEnvironment.unauthenticatedContext().firestore();
  const path = ['users', 'traveler', 'visits', 'district--kaski'];
  const visit = () => ({
    districtId: 'kaski',
    districtName: 'Kaski',
    visitedAt: null,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
  await assertFails(setDoc(doc(other, ...path), visit()));
  await assertFails(setDoc(doc(anonymous, ...path), visit()));
  await assertFails(setDoc(doc(owner, ...path), { ...visit(), districtName: 'Chitwan' }));
  await assertFails(setDoc(doc(owner, ...path), { ...visit(), visitedAt: serverTimestamp() }));
  await assertSucceeds(setDoc(doc(owner, ...path), visit()));
  const saved = await assertSucceeds(getDoc(doc(owner, ...path)));
  assert.equal(saved.data().visitedAt, null);
  assert.equal(saved.data().districtId, 'kaski');
  await assertFails(setDoc(doc(owner, ...path), visit()));
  await assertFails(getDoc(doc(other, ...path)));
  const marker = await assertSucceeds(
    getDoc(doc(owner, 'users', 'traveler', 'onboarding', 'visitedDistricts')),
  );
  assert.equal(marker.exists(), false);
});

function onboardingWrite(context, uid, districts) {
  const db = context.firestore();
  const batch = writeBatch(db);
  batch.set(doc(db, 'users', uid, 'onboarding', 'visitedDistricts'), {
    completedAt: serverTimestamp(),
  });
  for (const district of districts) {
    batch.set(doc(db, 'users', uid, 'visits', 'district--' + district.id), {
      districtId: district.id, districtName: district.name, visitedAt: null,
      createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
    });
  }
  return batch.commit();
}

test('onboarding saves all 77 undated visits atomically and ordered history includes them', async () => {
  const context = testEnvironment.authenticatedContext('traveler');
  const db = context.firestore();
  const districts = JSON.parse(readFileSync(new URL('./district-content-review.json', import.meta.url), 'utf8'));
  await assertSucceeds(onboardingWrite(context, 'traveler', districts));
  const visits = await getDocs(query(collection(db, 'users', 'traveler', 'visits'), orderBy('visitedAt', 'desc')));
  assert.equal(visits.size, 77);
  assert.equal(new Set(visits.docs.map(visit => visit.get('districtId'))).size, 77);
  assert.ok(visits.docs.every(visit => visit.get('visitedAt') === null &&
    visit.get('createdAt') instanceof Timestamp && visit.get('rating') === undefined));
  await assertFails(onboardingWrite(context, 'traveler', districts.slice(0, 1)));
});

test('onboarding is owner-only and an invalid visit leaves setup incomplete', async () => {
  const owner = testEnvironment.authenticatedContext('traveler');
  const other = testEnvironment.authenticatedContext('another');
  const anonymous = testEnvironment.unauthenticatedContext();
  const path = ['users', 'traveler', 'onboarding', 'visitedDistricts'];
  const kaski = { id: 'kaski', name: 'Kaski' };
  await assertFails(onboardingWrite(owner, 'traveler', [kaski, {id: 'invalid', name: 'Invalid'}]));
  assert.equal((await getDoc(doc(owner.firestore(), ...path))).exists(), false);
  assert.equal((await getDocs(collection(owner.firestore(), 'users', 'traveler', 'visits'))).size, 0);
  await assertFails(onboardingWrite(other, 'traveler', [kaski]));
  await assertFails(onboardingWrite(anonymous, 'traveler', []));
  await assertFails(setDoc(doc(owner.firestore(), 'users', 'traveler', 'visits', 'onboarding--kaski'), {
    districtId: 'kaski', districtName: 'Kaski', visitedAt: null,
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
  }));
  await assertSucceeds(onboardingWrite(owner, 'traveler', []));
  assert.equal((await getDocs(collection(owner.firestore(), 'users', 'traveler', 'visits'))).size, 0);
  await assertFails(getDoc(doc(other.firestore(), ...path)));
});

test('concurrent onboarding and District Page saves share one record and retain dated visits', async () => {
  const db = testEnvironment.authenticatedContext('traveler').firestore();
  const marker = doc(db, 'users', 'traveler', 'onboarding', 'visitedDistricts');
  const visits = collection(db, 'users', 'traveler', 'visits');
  const dated = {
    districtId: 'kaski', placeId: 'kaski--sarangkot', placeName: 'Sarangkot',
    notes: '', rating: 4, visitedAt: Timestamp.fromMillis(1700000000000),
    createdAt: Timestamp.now(), updatedAt: Timestamp.now(),
  };
  await assertSucceeds(setDoc(doc(visits, 'existing-visit'), dated));
  const districtVisit = doc(visits, 'district--chitwan');
  const undated = () => ({
    districtId: 'chitwan', districtName: 'Chitwan', visitedAt: null,
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
  });
  const save = async () => runTransaction(db, async (tx) => {
    if ((await tx.get(marker)).exists()) return false;
    const history = await getDocsFromServer(visits);
    assert.ok(history.docs.some((visit) => visit.get('districtId') === 'kaski'));
    if (!(await tx.get(districtVisit)).exists()) tx.set(districtVisit, undated());
    tx.set(marker, { completedAt: serverTimestamp() });
    return true;
  }).catch(async (error) => {
    if (error.code === 'permission-denied' && (await getDoc(marker)).exists()) return false;
    throw error;
  });
  const fromDistrictPage = () => runTransaction(db, async (tx) => {
    if (!(await tx.get(districtVisit)).exists()) tx.set(districtVisit, undated());
  }).catch(async (error) => {
    if (error.code !== 'permission-denied' || !(await getDoc(districtVisit)).exists()) throw error;
  });
  const commits = (await Promise.all([save(), save(), fromDistrictPage()])).slice(0, 2);
  assert.equal(commits.filter(Boolean).length, 1);
  assert.equal(await save(), false);
  const history = await getDocs(query(visits, orderBy('visitedAt', 'desc')));
  assert.deepEqual(history.docs.map((visit) => visit.id), ['existing-visit', 'district--chitwan']);
  assert.equal(history.docs[0].get('visitedAt').toMillis(), dated.visitedAt.toMillis());
  assert.equal(new Set(history.docs.map((visit) => visit.get('districtId'))).size, 2);
});

test('owner can atomically update profile interests and supported travel preferences', async () => {
  const uid = 'traveler';
  await testEnvironment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'users', uid), {
      uid,
      fullName: 'Test Traveler',
      email: 'traveler@example.com',
      policyAccepted: true,
      createdAt: Timestamp.now(),
    });
  });
  const owner = testEnvironment.authenticatedContext(uid).firestore();
  const other = testEnvironment.authenticatedContext('other').firestore();
  const profile = doc(owner, 'users', uid);
  const preferences = doc(owner, 'users', uid, 'travelHabits', 'current');
  const payload = {
    travelFrequency: 'Frequently',
    travelStyle: 'Nature',
    usualCompanions: 'Family',
    interests: ['Nature', 'Religious / Spiritual'],
    budget: 'Moderate',
    budgetMinimumNpr: 1000,
    budgetMaximumNpr: 12000,
    distance: 'Medium distance',
    startingDistrictId: 'kaski',
    season: 'Autumn',
    updatedAt: serverTimestamp(),
  };
  await assertSucceeds(runTransaction(owner, async (transaction) => {
    transaction.update(profile, { interests: payload.interests });
    transaction.set(preferences, payload);
  }));
  const savedProfile = await assertSucceeds(getDoc(profile));
  assert.equal(savedProfile.get('fullName'), 'Test Traveler');
  assert.deepEqual(savedProfile.get('interests'), payload.interests);
  assert.deepEqual((await assertSucceeds(getDoc(preferences))).data().interests, payload.interests);
  await assertFails(getDoc(doc(other, 'users', uid, 'travelHabits', 'current')));

  await assertFails(setDoc(preferences, {
    ...payload,
    startingDistrictId: 'not-a-district',
    updatedAt: serverTimestamp(),
  }));
});

test('unauthenticated users can read public districts', async () => {
  await seedDistrict('kaski', districtData('Kaski', 'Gandaki'));
  const context = testEnvironment.unauthenticatedContext();
  const snapshot = await assertSucceeds(
    getDocs(collection(context.firestore(), 'districts')),
  );
  assert.equal(snapshot.size, 1);
});

test('both registration payloads work without allowing profile privilege injection', async () => {
  const db = testEnvironment.authenticatedContext('owner').firestore();
  const other = testEnvironment.authenticatedContext('other').firestore();
  const admin = testEnvironment.authenticatedContext('admin', { admin: true }).firestore();
  const ref = doc(db, 'users', 'owner');
  const profile = {
    uid: 'owner', fullName: 'Example Traveler', email: 'owner@example.test',
    policyAccepted: true, policyVersion: '1.0',
    policyAcceptedAt: serverTimestamp(), createdAt: serverTimestamp(),
  };
  await assertFails(setDoc(ref, { ...profile, admin: true }));
  await assertFails(setDoc(doc(other, ref.path), profile));
  await assertSucceeds(setDoc(ref, profile));
  await assertSucceeds(updateDoc(ref, { displayName: 'Example Traveler' }));
  await assertFails(updateDoc(ref, { role: 'admin' }));
  await assertFails(getDoc(doc(other, ref.path)));
  await assertFails(getDoc(doc(admin, ref.path)));
  await assertSucceeds(getDoc(ref));

  await assertSucceeds(updateDoc(ref, {
    ageRange: '18-25',
    occupation: 'Employed',
    travelCompanions: ['Family', 'Friends'],
    recommendationProfileUpdatedAt: serverTimestamp(),
  }));
  const updated = (await getDoc(ref)).data();
  assert.equal(updated.fullName, profile.fullName);
  assert.equal(updated.email, profile.email);
  assert.equal(updated.policyAccepted, true);
  await assertFails(updateDoc(ref, { ageRange: 'invalid-range' }));
  await assertFails(updateDoc(ref, { travelCompanions: ['Family', 'Family'] }));
  await assertFails(deleteDoc(doc(other, ref.path)));
  await assertFails(deleteDoc(doc(admin, ref.path)));
  await assertSucceeds(deleteDoc(ref));
});

test('profile interests accept only valid nonempty owner updates and preserve profile fields', async () => {
  const owner = testEnvironment.authenticatedContext('interest-owner').firestore();
  const other = testEnvironment.authenticatedContext('other').firestore();
  const unauthenticated = testEnvironment.unauthenticatedContext().firestore();
  const ref = doc(owner, 'users', 'interest-owner');
  const photoUrl =
    'http://10.0.2.2:9199/v0/b/demo-myyatra.appspot.com/o/users%2Finterest-owner%2Fphotos%2Fprofile.jpg?alt=media&token=download-token';
  await assertSucceeds(setDoc(ref, {
    uid: 'interest-owner',
    fullName: 'Interest Traveler',
    email: 'interest@example.test',
    photoUrl,
    policyAccepted: true,
    policyVersion: '1.0',
    policyAcceptedAt: serverTimestamp(),
    createdAt: serverTimestamp(),
  }));

  const interests = [
    'Nature', 'Adventure', 'Culture', 'Food', 'Historical',
    'Religious / Spiritual',
  ];
  await assertSucceeds(updateDoc(ref, { interests }));
  const updated = (await getDoc(ref)).data();
  assert.deepEqual(updated.interests, interests);
  assert.equal(updated.fullName, 'Interest Traveler');
  assert.equal(updated.email, 'interest@example.test');
  assert.equal(updated.photoUrl, photoUrl);
  assert.equal(updated.policyAccepted, true);
  assert.ok(updated.createdAt instanceof Timestamp);

  await assertSucceeds(updateDoc(ref, { interests: ['Nature', 'Food'] }));
  assert.deepEqual((await getDoc(ref)).data().interests, ['Nature', 'Food']);
  await assertFails(updateDoc(ref, { interests: [] }));
  await assertFails(updateDoc(ref, { interests: 'Nature' }));
  await assertFails(updateDoc(ref, { interests: ['History'] }));
  await assertFails(updateDoc(ref, { interests: ['Nature', 'Nature'] }));
  await assertFails(updateDoc(doc(other, ref.path), { interests: ['Nature'] }));
  await assertFails(updateDoc(doc(unauthenticated, ref.path), {
    interests: ['Nature'],
  }));
  await assertFails(updateDoc(ref, {
    photoUrl: 'http://storage.example.test/users/interest-owner/photo.jpg',
  }));
  await assertFails(updateDoc(ref, {
    photoUrl: 'http://10.0.2.2:9198/v0/b/demo-myyatra.appspot.com/o/users%2Finterest-owner%2Fphotos%2Fprofile.jpg?alt=media&token=download-token',
  }));
});

test('account owner can remove their profile and visited-district onboarding marker', async () => {
  const owner = testEnvironment.authenticatedContext('traveler').firestore();
  const other = testEnvironment.authenticatedContext('other').firestore();
  const profile = doc(owner, 'users', 'traveler');
  await assertSucceeds(setDoc(profile, {
    uid: 'traveler', fullName: 'Example Traveler',
    email: 'traveler@example.test', policyAccepted: true,
    policyVersion: '1.0', policyAcceptedAt: serverTimestamp(),
    createdAt: serverTimestamp(),
  }));
  const marker = doc(owner, 'users', 'traveler', 'onboarding', 'visitedDistricts');
  await assertSucceeds(setDoc(marker, { completedAt: serverTimestamp() }));
  const review = doc(owner, 'reviews', 'traveler--district--kaski');
  const now = Timestamp.now();
  await assertSucceeds(setDoc(review, {
    ownerUid: 'traveler', displayName: 'Example Traveler',
    targetType: 'district', targetId: 'kaski', rating: 4,
    text: 'A lovely visit.', createdAt: now, updatedAt: now,
  }));

  await assertFails(deleteDoc(doc(other, marker.path)));
  await assertFails(deleteDoc(doc(other, profile.path)));
  await assertFails(deleteDoc(doc(other, review.path)));
  await assertSucceeds(deleteDoc(marker));
  await assertSucceeds(deleteDoc(review));
  await assertSucceeds(deleteDoc(profile));
  assert.equal((await getDoc(profile)).exists(), false);
  assert.equal((await getDoc(marker)).exists(), false);
  assert.equal((await getDoc(review)).exists(), false);
});

test('traveler records remain owner-private and review changes author-only', async () => {
  const owner = testEnvironment.authenticatedContext('owner').firestore();
  const other = testEnvironment.authenticatedContext('other').firestore();
  const admin = testEnvironment.authenticatedContext('admin', { admin: true }).firestore();
  const signedOut = testEnvironment.unauthenticatedContext().firestore();
  const time = Timestamp.now();
  const location = { placeId: 'kaski--sarangkot', districtId: 'kaski' };
  const timestamps = { createdAt: time, updatedAt: time };
  const entries = {
    'visits/v': { ...location, placeName: 'Sarangkot', visitedAt: time, notes: '', rating: 4, ...timestamps },
    'journalEntries/j': journalData(),
    'photos/p': { ...location, downloadUrl: 'https://example.test/photo.jpg',
      storagePath: 'users/owner/photos/photo.jpg', caption: 'Photo', capturedAt: time, ...timestamps },
    'journeyDna/current': { traits: ['Nature', 'Photography'], summary: 'Trip', updatedAt: time },
  };
  for (const [relative, data] of Object.entries(entries)) {
    const path = 'users/owner/' + relative;
    const ref = doc(owner, path);
    await assertFails(setDoc(doc(other, path), data));
    await assertSucceeds(setDoc(ref, data));
    await assertSucceeds(getDoc(ref));
    for (const unauthorized of [other, admin, signedOut]) {
      await assertFails(getDoc(doc(unauthorized, path)));
      await assertFails(deleteDoc(doc(unauthorized, path)));
    }
    await assertSucceeds(deleteDoc(ref));
  }
  await assertFails(setDoc(doc(owner, 'users', 'owner', 'photos', 'foreign'), {
    ...entries['photos/p'], storagePath: 'users/other/photos/photo.jpg',
  }));

  const review = doc(owner, 'reviews', 'owner--district--kaski');
  const reviewData = {
    ownerUid: 'owner', displayName: 'Traveler', targetType: 'district',
    targetId: 'kaski', rating: 4, text: 'Good visit', ...timestamps,
  };
  await assertFails(setDoc(doc(other, review.path), reviewData));
  await assertSucceeds(setDoc(review, reviewData));
  await assertSucceeds(getDoc(doc(signedOut, review.path)));
  await assertFails(updateDoc(doc(other, review.path), { text: 'Changed' }));
  await assertFails(deleteDoc(doc(admin, review.path)));
  await assertSucceeds(updateDoc(review, { text: 'Updated' }));
  await assertSucceeds(deleteDoc(review));
});

test('current Journey DNA summary round-trips and is owner-private', async () => {
  const owner = testEnvironment.authenticatedContext('traveler').firestore();
  const other = testEnvironment.authenticatedContext('other').firestore();
  const signedOut = testEnvironment.unauthenticatedContext().firestore();
  const path = 'users/traveler/journeyDna/current';
  const ref = doc(owner, path);
  assert.equal((await assertSucceeds(getDoc(ref))).exists(), false);

  const payload = { traits: ['History'], summary: 'Spiritual Explorer', updatedAt: serverTimestamp() };
  await assertFails(setDoc(doc(other, path), payload));
  await assertSucceeds(setDoc(ref, payload));
  const saved = (await assertSucceeds(getDoc(ref))).data();
  assert.deepEqual(Object.keys(saved).sort(), ['summary', 'traits', 'updatedAt']);
  assert.deepEqual(saved.traits, ['History']);
  assert.equal(saved.summary, 'Spiritual Explorer');
  assert.ok(saved.updatedAt instanceof Timestamp);
  await assertFails(getDoc(doc(other, path)));
  await assertFails(getDoc(doc(signedOut, path)));
  await assertFails(updateDoc(doc(other, path), { summary: 'Changed' }));
  await assertFails(setDoc(ref, { ...payload, traits: ['Religious/Spiritual'] }));
  await assertFails(setDoc(ref, { ...payload, scores: {} }));
  await assertSucceeds(setDoc(ref, { ...payload, traits: [], summary: 'Spiritual Explorer' }));
  assert.deepEqual((await getDoc(ref)).data().traits, []);
});

test('district provenance is protected and unknown travel fields can remain absent', async () => {
  const path = 'districts/kaski';
  const research = { source: 'https://example.test/district', reviewedOn: '2026-11-29' };
  const district = districtData('Kaski', 'Gandaki');
  const db = testEnvironment.authenticatedContext('admin', { admin: true }).firestore();
  const ref = doc(db, path);
  await assertFails(setDoc(ref, { ...district, research }));
  await testEnvironment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), path), { ...district, research });
  });
  await assertSucceeds(updateDoc(ref, { bestSeason: 'Autumn', lessExplored: true }));
  await assertSucceeds(updateDoc(ref, { bestSeason: deleteField(), lessExplored: deleteField() }));
  await assertFails(updateDoc(ref, { research: deleteField() }));
  await assertFails(updateDoc(ref, { research: { ...research, reviewedOn: '2030-01-01' } }));
  const saved = (await getDoc(ref)).data();
  assert.deepEqual(saved.research, research);
  assert.equal(Object.hasOwn(saved, 'lessExplored'), false);
  assert.equal(Object.hasOwn(saved, 'bestSeason'), false);
});

test('district travel fields are validated and only boolean admin can write', async () => {
  const admin = testEnvironment.authenticatedContext('admin', { admin: true });
  const impostor = testEnvironment.authenticatedContext('impostor', { admin: 'true' });
  const record = {
    ...districtData('Kaski', 'Gandaki'),
    bestSeason: 'Spring and autumn',
    estimatedCost: 'NPR 1000–2000 per day',
    transportNotes: 'General routes',
    safetyTips: 'Check local conditions',
    festivals: 'No entry in this test fixture',
    localFood: 'No entry in this test fixture',
    lessExplored: false,
  };
  const ref = doc(admin.firestore(), 'districts', 'kaski');
  await assertFails(setDoc(doc(impostor.firestore(), 'districts', 'kaski'), record));
  await assertFails(setDoc(ref, { ...record, bestSeason: ' ' }));
  await assertFails(setDoc(ref, { ...record, lessExplored: 'false' }));
  await assertSucceeds(setDoc(ref, record));
});

test('cultural documents validate fields and reject invalid values', async () => {
  const admin = testEnvironment.authenticatedContext('culture-admin', {
    admin: true,
  }).firestore();
  const ref = doc(admin, 'districts', 'kaski');
  const base = districtData('Kaski', 'Gandaki');
  const validFestival = {
    name: 'Festival',
    usualMonth: 'May',
    description: 'A local celebration',
  };
  const validFood = { name: 'Dish', description: 'A local dish' };

  await assertSucceeds(setDoc(ref, base));
  const festivals = collection(admin, 'districts', 'kaski', 'culturalFestivals');
  const foods = collection(admin, 'districts', 'kaski', 'localFoods');
  await assertSucceeds(setDoc(doc(festivals, '01'), validFestival));
  await assertSucceeds(setDoc(doc(foods, '01'), validFood));

  for (const [id, value] of [
    ['02', { ...validFestival, name: '' }],
    ['03', { ...validFestival, name: '   ' }],
    ['04', { ...validFestival, name: 42 }],
    ['05', { ...validFestival, name: 'x'.repeat(121) }],
    ['06', { ...validFestival, usualMonth: '' }],
    ['07', { ...validFestival, usualMonth: '   ' }],
    ['08', { ...validFestival, usualMonth: 5 }],
    ['09', { ...validFestival, usualMonth: 'x'.repeat(81) }],
    ['10', { ...validFestival, description: 5 }],
    ['11', { ...validFestival, description: 'x'.repeat(501) }],
    ['12', { ...validFestival, extra: true }],
  ]) {
    await assertFails(setDoc(doc(festivals, id), value));
  }
  for (const [id, value] of [
    ['02', { name: '' }],
    ['03', { name: '   ' }],
    ['04', { name: 42 }],
    ['05', { name: 'x'.repeat(121) }],
    ['06', { name: 'Dish', description: 5 }],
    ['07', { name: 'Dish', description: 'x'.repeat(501) }],
    ['08', { name: 'Dish', extra: true }],
  ]) {
    await assertFails(setDoc(doc(foods, id), value));
  }
});

test('festival subcollection accepts 30 documents and rejects a 31st slot', async () => {
  const admin = testEnvironment.authenticatedContext('festival-admin', {
    admin: true,
  }).firestore();
  const ref = doc(admin, 'districts', 'kaski');
  await assertSucceeds(setDoc(ref, districtData('Kaski', 'Gandaki')));
  const festivals = collection(admin, 'districts', 'kaski', 'culturalFestivals');
  for (let index = 1; index <= 30; index++) {
    await assertSucceeds(setDoc(doc(festivals, String(index).padStart(2, '0')), {
      name: `Festival ${index}`,
      usualMonth: 'May',
    }));
  }
  assert.equal((await getDocs(festivals)).size, 30);
  await assertFails(setDoc(doc(festivals, '31'), {
    name: 'Festival 31',
    usualMonth: 'May',
  }));
});

test('food subcollection accepts 30 documents and rejects a 31st slot', async () => {
  const admin = testEnvironment.authenticatedContext('food-admin', {
    admin: true,
  }).firestore();
  const ref = doc(admin, 'districts', 'kaski');
  await assertSucceeds(setDoc(ref, districtData('Kaski', 'Gandaki')));
  const foods = collection(admin, 'districts', 'kaski', 'localFoods');
  for (let index = 1; index <= 30; index++) {
    await assertSucceeds(setDoc(doc(foods, String(index).padStart(2, '0')), {
      name: `Dish ${index}`,
    }));
  }
  assert.equal((await getDocs(foods)).size, 30);
  await assertFails(setDoc(doc(foods, '31'), { name: 'Dish 31' }));
});

test('cultural documents are public to read and require an existing district', async () => {
  const admin = testEnvironment.authenticatedContext('culture-admin', {
    admin: true,
  }).firestore();
  const festival = doc(admin, 'districts', 'kaski', 'culturalFestivals', '01');
  await assertFails(setDoc(festival, { name: 'Festival', usualMonth: 'May' }));
  await assertSucceeds(setDoc(doc(admin, 'districts', 'kaski'), districtData('Kaski', 'Gandaki')));
  await assertSucceeds(setDoc(festival, { name: 'Festival', usualMonth: 'May' }));

  const traveler = testEnvironment.unauthenticatedContext().firestore();
  const visible = await assertSucceeds(getDoc(
    doc(traveler, 'districts', 'kaski', 'culturalFestivals', '01'),
  ));
  assert.equal(visible.exists(), true);
});

test('normal authenticated users can read public districts', async () => {
  await seedDistrict('kaski', districtData('Kaski', 'Gandaki'));
  const context = testEnvironment.authenticatedContext('traveler-uid');
  const snapshot = await assertSucceeds(
    getDocs(collection(context.firestore(), 'districts')),
  );
  assert.equal(snapshot.size, 1);
});

test('admin users can read public districts', async () => {
  await seedDistrict('kaski', districtData('Kaski', 'Gandaki'));
  const context = testEnvironment.authenticatedContext('admin-uid', {
    admin: true,
  });
  const snapshot = await assertSucceeds(
    getDocs(collection(context.firestore(), 'districts')),
  );
  assert.equal(snapshot.size, 1);
});

test('non-admin users cannot create, update, or delete districts', async () => {
  await seedDistrict('kaski', districtData('Kaski', 'Gandaki'));
  const adminDatabase = testEnvironment.authenticatedContext('culture-admin', {
    admin: true,
  }).firestore();
  const existingFestival = doc(
    adminDatabase,
    'districts',
    'kaski',
    'culturalFestivals',
    '01',
  );
  await assertSucceeds(setDoc(existingFestival, {
    name: 'Festival',
    usualMonth: 'May',
  }));
  const context = testEnvironment.authenticatedContext('traveler-uid');
  const database = context.firestore();

  await assertFails(
    setDoc(doc(database, 'districts', 'kathmandu'),
      districtData('Kathmandu', 'Bagmati')),
  );
  await assertFails(
    updateDoc(doc(database, 'districts', 'kaski'), {
      description: 'Changed by traveler',
      updatedAt: Timestamp.now(),
    }),
  );
  await assertFails(setDoc(doc(database, 'districts', 'kaski', 'culturalFestivals', '01'), {
    name: 'Changed by traveler', usualMonth: 'May',
  }));
  await assertFails(setDoc(doc(database, 'districts', 'kaski', 'localFoods', '01'), {
    name: 'Changed by traveler',
  }));
  await assertFails(updateDoc(doc(database, 'districts', 'kaski', 'culturalFestivals', '01'), {
    name: 'Changed by traveler',
  }));
  await assertFails(deleteDoc(doc(database, 'districts', 'kaski', 'culturalFestivals', '01')));
  await assertFails(deleteDoc(doc(database, 'districts', 'kaski')));

  const unauthenticated = testEnvironment.unauthenticatedContext().firestore();
  await assertFails(
    setDoc(
      doc(unauthenticated, 'districts', 'kathmandu'),
      districtData('Kathmandu', 'Bagmati'),
    ),
  );
  await assertFails(
    updateDoc(doc(unauthenticated, 'districts', 'kaski'), {
      description: 'Changed without authentication',
      updatedAt: Timestamp.now(),
    }),
  );
  await assertFails(deleteDoc(doc(unauthenticated, 'districts', 'kaski')));
});

test('admin can create, update, and delete a valid district', async () => {
  await seedDistrict('kaski', districtData('Kaski', 'Gandaki'));
  const context = testEnvironment.authenticatedContext('admin-uid', {
    admin: true,
  });
  const database = context.firestore();

  const kathmanduReference = doc(database, 'districts', 'kathmandu');
  await assertSucceeds(
    setDoc(kathmanduReference, districtData('Kathmandu', 'Bagmati')),
  );
  const created = await assertSucceeds(getDoc(kathmanduReference));
  assert.equal(created.data().name, 'Kathmandu');
  assert.equal(created.data().province, 'Bagmati');

  await assertSucceeds(
    updateDoc(doc(database, 'districts', 'kaski'), {
      description: 'Updated by admin',
      updatedAt: Timestamp.now(),
    }),
  );
  const updated = await assertSucceeds(
    getDoc(doc(database, 'districts', 'kaski')),
  );
  assert.equal(updated.data().description, 'Updated by admin');

  const kaskiReference = doc(database, 'districts', 'kaski');
  await assertSucceeds(deleteDoc(kaskiReference));
  const deleted = await assertSucceeds(getDoc(kaskiReference));
  assert.equal(deleted.exists(), false);
});

test('admin can create canonical districts with special stable IDs', async () => {
  const context = testEnvironment.authenticatedContext('admin-uid', {
    admin: true,
  });
  const database = context.firestore();

  await assertSucceeds(
    setDoc(
      doc(database, 'districts', 'nawalparasi-east'),
      districtData('Nawalpur', 'Gandaki'),
    ),
  );
  await assertSucceeds(
    setDoc(
      doc(database, 'districts', 'nawalparasi-west'),
      districtData('Parasi', 'Lumbini'),
    ),
  );
  await assertSucceeds(
    setDoc(
      doc(database, 'districts', 'rukum-east'),
      districtData('Rukum East', 'Lumbini'),
    ),
  );
  await assertSucceeds(
    setDoc(
      doc(database, 'districts', 'rukum-west'),
      districtData('Rukum West', 'Karnali'),
    ),
  );
});

test('admin cannot create a second document for a canonical district name',
  async () => {
    const context = testEnvironment.authenticatedContext('admin-uid', {
      admin: true,
    });
    const database = context.firestore();
    await seedDistrict('kaski', districtData('Kaski', 'Gandaki'));

    await assertFails(
      setDoc(
        doc(database, 'districts', 'another-kaski'),
        districtData('Kaski', 'Gandaki'),
      ),
    );
  },
);

test('admin cannot write invalid district, province, category, or extra fields',
  async () => {
    const context = testEnvironment.authenticatedContext('admin-uid', {
      admin: true,
    });
    const database = context.firestore();

    await assertFails(
      setDoc(
        doc(database, 'districts', 'kaski'),
        districtData('Kaski', 'Bagmati'),
      ),
    );
    await assertFails(
      setDoc(
        doc(database, 'districts', 'unknown-district'),
        districtData('Unknown District', 'Gandaki'),
      ),
    );

    const invalidCategory = districtData('Kaski', 'Gandaki');
    invalidCategory.experienceTypes = ['Nature', 'Other'];
    await assertFails(
      setDoc(doc(database, 'districts', 'kaski'), invalidCategory),
    );

    const extraField = districtData('Kaski', 'Gandaki');
    extraField.internalNote = 'Must not be public';
    await assertFails(setDoc(doc(database, 'districts', 'kaski'), extraField));
  },
);

test('admin cannot create a district with a whitespace-only description',
  async () => {
    const context = testEnvironment.authenticatedContext('admin-uid', {
      admin: true,
    });
    const data = districtData('Kaski', 'Gandaki');
    data.description = '  \t\n  ';

    await assertFails(
      setDoc(doc(context.firestore(), 'districts', 'kaski'), data),
    );
  },
);

test('admin cannot create districts missing required data or exceeding limits',
  async () => {
    const context = testEnvironment.authenticatedContext('admin-uid', {
      admin: true,
    });
    const database = context.firestore();
    const missingDescription = districtData('Kaski', 'Gandaki');
    delete missingDescription.description;

    await assertFails(
      setDoc(doc(database, 'districts', 'kaski'), missingDescription),
    );

    const tooLongDescription = districtData('Kaski', 'Gandaki');
    tooLongDescription.description = 'x'.repeat(2001);
    await assertFails(
      setDoc(doc(database, 'districts', 'kaski'), tooLongDescription),
    );
  },
);

test('admin cannot create a district with duplicate experience categories',
  async () => {
    const context = testEnvironment.authenticatedContext('admin-uid', {
      admin: true,
    });
    const data = districtData('Kaski', 'Gandaki');
    data.experienceTypes = ['Nature', 'Nature'];

    await assertFails(
      setDoc(doc(context.firestore(), 'districts', 'kaski'), data),
    );
  },
);

test('admin cannot change a district document to another canonical identity',
  async () => {
    await seedDistrict('kaski', districtData('Kaski', 'Gandaki'));
    const context = testEnvironment.authenticatedContext('admin-uid', {
      admin: true,
    });

    await assertFails(
      updateDoc(doc(context.firestore(), 'districts', 'kaski'), {
        name: 'Kathmandu',
        province: 'Bagmati',
        description: 'Reassigned record',
        experienceTypes: ['Culture'],
        updatedAt: Timestamp.now(),
      }),
    );
  },
);

test('admin cannot update a legacy record with a non-canonical document ID',
  async () => {
    // Existing records are never migrated implicitly. Admin updates are
    // blocked until a legacy ID has been reviewed through a separate process.
    await seedDistrict('legacy-kaski-id', districtData('Kaski', 'Gandaki'));
    const context = testEnvironment.authenticatedContext('admin-uid', {
      admin: true,
    });

    await assertFails(
      updateDoc(doc(context.firestore(), 'districts', 'legacy-kaski-id'), {
        description: 'Updated by admin',
        updatedAt: Timestamp.now(),
      }),
    );
  },
);

test('admin cannot delete a legacy record with a non-canonical document ID',
  async () => {
    // Legacy records stay readable and require a separate review process.
    await seedDistrict('legacy-kaski-id', districtData('Kaski', 'Gandaki'));
    const context = testEnvironment.authenticatedContext('admin-uid', {
      admin: true,
    });

    await assertFails(
      deleteDoc(doc(context.firestore(), 'districts', 'legacy-kaski-id')),
    );
  },
);

test('admin cannot delete a malformed record at a canonical document ID',
  async () => {
    const malformed = districtData('Kaski', 'Gandaki');
    malformed.description = '   ';
    await seedDistrict('kaski', malformed);
    const context = testEnvironment.authenticatedContext('admin-uid', {
      admin: true,
    });

    await assertFails(
      deleteDoc(doc(context.firestore(), 'districts', 'kaski')),
    );
  },
);

test('unauthenticated users can read public places', async () => {
  await seedDistrict('kaski', districtData('Kaski', 'Gandaki'));
  await seedPlace(
    'kaski--sarangkot',
    placeData('Sarangkot', 'Nature', 'kaski'),
  );
  const context = testEnvironment.unauthenticatedContext();
  const snapshot = await assertSucceeds(
    getDocs(collection(context.firestore(), 'places')),
  );
  assert.equal(snapshot.size, 1);
});

test('admin can create, update, and delete a canonical place', async () => {
  await seedDistrict('kaski', districtData('Kaski', 'Gandaki'));
  const context = testEnvironment.authenticatedContext('admin-uid', {
    admin: true,
  });
  const database = context.firestore();
  const placeReference = doc(database, 'places', 'kaski--sarangkot');

  await assertSucceeds(
    createPlace(placeReference, placeData('Sarangkot', 'Nature', 'kaski')),
  );
  const created = await assertSucceeds(getDoc(placeReference));
  assert.equal(created.data().districtId, 'kaski');
  assert.equal(created.data().category, 'Nature');

  await assertSucceeds(
    updateDoc(placeReference, {
      category: 'Adventure',
      description: 'Updated place details',
      imageUrl: 'https://example.com/sarangkot.jpg',
      updatedAt: Timestamp.now(),
    }),
  );
  const updated = await assertSucceeds(getDoc(placeReference));
  assert.equal(updated.data().category, 'Adventure');
  assert.equal(updated.data().imageUrl, 'https://example.com/sarangkot.jpg');

  await assertSucceeds(updateDoc(placeReference, { imageUrl: deleteField() }));
  const cleared = await assertSucceeds(getDoc(placeReference));
  assert.equal(Object.hasOwn(cleared.data(), 'imageUrl'), false);
  assert.equal(cleared.data().category, 'Adventure');

  const removal = writeBatch(database);
  removal.delete(placeReference);
  removal.set(doc(database, 'districtPlaceCounts', 'kaski'), {
    count: 0, placeId: placeReference.id,
  });
  await assertSucceeds(removal.commit());
  const deleted = await assertSucceeds(getDoc(placeReference));
  assert.equal(deleted.exists(), false);
});

test('normal authenticated and unauthenticated users cannot mutate places',
  async () => {
    await seedDistrict('kaski', districtData('Kaski', 'Gandaki'));
    await seedPlace(
      'kaski--sarangkot',
      placeData('Sarangkot', 'Nature', 'kaski'),
    );
    const normalDatabase = testEnvironment
      .authenticatedContext('traveler-uid')
      .firestore();
    const signedOutDatabase = testEnvironment.unauthenticatedContext().firestore();

    for (const database of [normalDatabase, signedOutDatabase]) {
      await assertFails(
        createPlace(
          doc(database, 'places', 'kaski--devis-falls'),
          placeData('Devis Falls', 'Nature', 'kaski'),
          2,
        ),
      );
      await assertFails(
        updateDoc(doc(database, 'places', 'kaski--sarangkot'), {
          description: 'Unauthorized change',
          updatedAt: Timestamp.now(),
        }),
      );
      await assertFails(deleteDoc(doc(database, 'places', 'kaski--sarangkot')));
    }
  },
);

test('admin place writes reject invalid IDs, fields, URLs, and districts',
  async () => {
    await seedDistrict('kaski', districtData('Kaski', 'Gandaki'));
    const database = testEnvironment
      .authenticatedContext('admin-uid', { admin: true })
      .firestore();

    await assertFails(
      createPlace(
        doc(database, 'places', 'wrong-place-id'),
        placeData('Sarangkot', 'Nature', 'kaski'),
      ),
    );

    const whitespaceCategory = placeData('Sarangkot', 'Nature', 'kaski');
    whitespaceCategory.category = '   ';
    await assertFails(
      createPlace(doc(database, 'places', 'kaski--sarangkot'), whitespaceCategory),
    );

    const whitespaceDescription = placeData('Sarangkot', 'Nature', 'kaski');
    whitespaceDescription.description = '   ';
    await assertFails(
      createPlace(
        doc(database, 'places', 'kaski--sarangkot'),
        whitespaceDescription,
      ),
    );

    const insecureImage = placeData('Sarangkot', 'Nature', 'kaski');
    insecureImage.imageUrl = 'http://example.com/image.jpg';
    await assertFails(
      createPlace(doc(database, 'places', 'kaski--sarangkot'), insecureImage),
    );

    const extraField = placeData('Sarangkot', 'Nature', 'kaski');
    extraField.privateNote = 'must not be public';
    await assertFails(
      createPlace(doc(database, 'places', 'kaski--sarangkot'), extraField),
    );

    await assertFails(
      createPlace(
        doc(database, 'places', 'missing-district--some-place'),
        placeData('Some Place', 'Historical', 'missing-district'),
      ),
    );
  },
);

test('admin cannot associate a place with a legacy district document ID',
  async () => {
    await seedDistrict(
      'legacy-kaski',
      districtData('Kaski', 'Gandaki'),
    );
    const database = testEnvironment
      .authenticatedContext('admin-uid', { admin: true })
      .firestore();

    await assertFails(
      createPlace(
        doc(database, 'places', 'legacy-kaski--sarangkot'),
        placeData('Sarangkot', 'Nature', 'legacy-kaski'),
      ),
    );
  },
);

test('admin cannot change a place name or district after creation', async () => {
  await seedDistrict('kaski', districtData('Kaski', 'Gandaki'));
  await seedDistrict('kathmandu', districtData('Kathmandu', 'Bagmati'));
  await seedPlace(
    'kaski--sarangkot',
    placeData('Sarangkot', 'Nature', 'kaski'),
  );
  const database = testEnvironment
    .authenticatedContext('admin-uid', { admin: true })
    .firestore();

  await assertFails(
    updateDoc(doc(database, 'places', 'kaski--sarangkot'), {
      name: 'Renamed viewpoint',
      updatedAt: Timestamp.now(),
    }),
  );
  await assertFails(
    updateDoc(doc(database, 'places', 'kaski--sarangkot'), {
      districtId: 'kathmandu',
      updatedAt: Timestamp.now(),
    }),
  );
});

test('a district cannot be deleted until its final place is removed', async () => {
  await seedDistrict('kaski', districtData('Kaski', 'Gandaki'));
  const database = testEnvironment
    .authenticatedContext('admin-uid', { admin: true }).firestore();
  const district = doc(database, 'districts', 'kaski');
  const count = doc(database, 'districtPlaceCounts', 'kaski');
  const first = doc(database, 'places', 'kaski--sarangkot');
  const second = doc(database, 'places', 'kaski--devis-falls');
  await assertSucceeds(createPlace(first, placeData('Sarangkot', 'Nature', 'kaski')));
  await assertSucceeds(createPlace(second, placeData('Devis Falls', 'Nature', 'kaski'), 2));

  await assertFails(deleteDoc(district));
  await assertFails(setDoc(count, { count: 0, placeId: first.id }));
  await assertFails(deleteDoc(count));
  await assertFails(deleteDoc(first));
  const forgedRemoval = writeBatch(database);
  forgedRemoval.delete(first);
  forgedRemoval.set(count, { count: 0, placeId: first.id });
  await assertFails(forgedRemoval.commit());

  for (const [reference, remaining] of [[first, 1], [second, 0]]) {
    await assertFails(deleteDoc(district));
    const removal = writeBatch(database);
    removal.delete(reference);
    removal.set(count, { count: remaining, placeId: reference.id });
    await assertSucceeds(removal.commit());
  }
  await assertSucceeds(deleteDoc(district));
  assert.equal((await getDoc(district)).exists(), false);
});

test('place count rules reject untracked and conflicting batched creates', async () => {
  await seedDistrict('kaski', districtData('Kaski', 'Gandaki'));
  const database = testEnvironment
    .authenticatedContext('admin-uid', { admin: true }).firestore();
  const district = doc(database, 'districts', 'kaski');
  const count = doc(database, 'districtPlaceCounts', 'kaski');
  const first = doc(database, 'places', 'kaski--sarangkot');
  const second = doc(database, 'places', 'kaski--devis-falls');
  const sarangkot = placeData('Sarangkot', 'Nature', 'kaski');
  await assertFails(setDoc(first, sarangkot));
  for (const competingWrite of [
    (batch) => batch.delete(district),
    (batch) => batch.set(second, placeData('Devis Falls', 'Nature', 'kaski')),
  ]) {
    const batch = writeBatch(database);
    batch.set(first, sarangkot);
    batch.set(count, { count: 1, placeId: first.id });
    competingWrite(batch);
    await assertFails(batch.commit());
  }
  assert.equal((await getDoc(district)).exists(), true);
  assert.equal((await getDoc(first)).exists(), false);
  assert.equal((await getDoc(second)).exists(), false);
});

test('an uninitialized reference index blocks deletion of pre-existing districts', async () => {
  await seedDistrict('kaski', districtData('Kaski', 'Gandaki'));
  await testEnvironment.withSecurityRulesDisabled(async (context) => {
    const database = context.firestore();
    await deleteDoc(doc(database, 'internal', 'placeReferenceIndex'));
    await setDoc(doc(database, 'places', 'legacy-place'), placeData('Old place', 'Nature', 'kaski'));
  });
  const database = testEnvironment
    .authenticatedContext('admin-uid', { admin: true }).firestore();
  const district = doc(database, 'districts', 'kaski');
  await assertSucceeds(updateDoc(district, { description: 'Still editable' }));
  await assertFails(setDoc(doc(database, 'internal', 'placeReferenceIndex'), { initialized: true }));
  await assertFails(deleteDoc(district));
});

test('a user can read and write only their own profile', async () => {
  const owner = testEnvironment.authenticatedContext('traveler-uid').firestore();
  const profile = doc(owner, 'users', 'traveler-uid');
  await assertSucceeds(setDoc(profile, userProfile('traveler-uid')));

  const other = testEnvironment.authenticatedContext('other-uid').firestore();
  await assertFails(getDoc(doc(other, 'users', 'traveler-uid')));
  await assertFails(
    setDoc(doc(other, 'users', 'traveler-uid'), userProfile('other-uid')),
  );

  const signedOut = testEnvironment.unauthenticatedContext().firestore();
  await assertFails(getDoc(doc(signedOut, 'users', 'traveler-uid')));
});

test('visits, journal entries, photos, and Journey DNA stay private', async () => {
  const owner = testEnvironment.authenticatedContext('traveler-uid').firestore();
  const visitId = 'visit-1';
  const entryId = 'entry-1';
  const photoId = 'photo-1';
  await assertSucceeds(
    setDoc(doc(owner, 'users/traveler-uid/visits', visitId), visitData()),
  );
  await assertSucceeds(
    setDoc(
      doc(owner, 'users/traveler-uid/journalEntries', entryId),
      journalData(),
    ),
  );
  await assertSucceeds(
    setDoc(doc(owner, 'users/traveler-uid/photos', photoId), photoData()),
  );
  await assertSucceeds(
    setDoc(
      doc(owner, 'users/traveler-uid/journeyDna', 'current'),
      journeyDnaData(),
    ),
  );

  await assertSucceeds(
    getDoc(doc(owner, 'users/traveler-uid/visits', visitId)),
  );
  await assertSucceeds(
    deleteDoc(doc(owner, 'users/traveler-uid/journalEntries', entryId)),
  );

  const other = testEnvironment.authenticatedContext('other-uid').firestore();
  for (const path of [
    ['visits', visitId],
    ['journalEntries', entryId],
    ['photos', photoId],
    ['journeyDna', 'current'],
  ]) {
    await assertFails(getDoc(doc(other, `users/traveler-uid/${path[0]}`, path[1])));
    await assertFails(
      getDocs(collection(other, `users/traveler-uid/${path[0]}`)),
    );
  }
  await assertFails(
    setDoc(doc(other, 'users/traveler-uid/visits', 'intruder'), visitData()),
  );
  await assertFails(
    setDoc(
      doc(other, 'users/traveler-uid/photos', 'intruder'),
      photoData('users/traveler-uid/photos/intruder.jpg'),
    ),
  );

  const signedOut = testEnvironment.unauthenticatedContext().firestore();
  await assertFails(
    getDoc(doc(signedOut, 'users/traveler-uid/visits', visitId)),
  );
});

test('private travel records reject malformed data and foreign photo paths',
  async () => {
    const owner = testEnvironment.authenticatedContext('traveler-uid').firestore();
    const invalidVisit = visitData();
    invalidVisit.rating = 9;
    await assertFails(
      setDoc(doc(owner, 'users/traveler-uid/visits', 'bad'), invalidVisit),
    );

    const foreignPhoto = photoData('users/other-uid/photos/stolen.jpg');
    await assertFails(
      setDoc(doc(owner, 'users/traveler-uid/photos', 'bad'), foreignPhoto),
    );

    const profileRef = doc(owner, 'users', 'traveler-uid');
    const legacyProfile = userProfile('traveler-uid');
    delete legacyProfile.displayName;
    await assertSucceeds(setDoc(profileRef, legacyProfile));

    const missingFullName = userProfile('traveler-uid');
    delete missingFullName.fullName;
    await assertFails(setDoc(profileRef, missingFullName));

    const invalidDisplayName = userProfile('traveler-uid');
    invalidDisplayName.displayName = 42;
    await assertFails(setDoc(profileRef, invalidDisplayName));
  },
);

test('reviews are public but only the author can write and edit them', async () => {
  const reviewId = 'traveler-uid--place--kaski--sarangkot';
  const owner = testEnvironment.authenticatedContext('traveler-uid').firestore();
  await assertSucceeds(
    setDoc(doc(owner, 'reviews', reviewId), reviewData('traveler-uid')),
  );

  const reader = testEnvironment.authenticatedContext('other-uid').firestore();
  const visible = await assertSucceeds(getDoc(doc(reader, 'reviews', reviewId)));
  assert.equal(visible.data().displayName, 'Pooja Traveler');
  assert.equal(Object.hasOwn(visible.data(), 'email'), false);

  const signedOut = testEnvironment.unauthenticatedContext().firestore();
  await assertSucceeds(getDoc(doc(signedOut, 'reviews', reviewId)));

  await assertFails(
    updateDoc(doc(reader, 'reviews', reviewId), {
      text: 'Edited by someone else',
      updatedAt: Timestamp.now(),
    }),
  );
  await assertFails(deleteDoc(doc(reader, 'reviews', reviewId)));
  await assertFails(
    setDoc(
      doc(owner, 'reviews', reviewId),
      { ...reviewData('traveler-uid'), email: 'private@example.com' },
    ),
  );
  await assertFails(
    setDoc(
      doc(owner, 'reviews', 'traveler-uid--place--kaski--sarangkot'),
      { ...reviewData('traveler-uid'), displayName: 'private@example.com' },
    ),
  );
});

test('reviews cannot be posted under another user or at a forged ID', async () => {
  const owner = testEnvironment.authenticatedContext('traveler-uid').firestore();
  await assertFails(
    setDoc(
      doc(owner, 'reviews', 'traveler-uid--place--kaski--sarangkot'),
      reviewData('other-uid'),
    ),
  );
  await assertFails(
    setDoc(doc(owner, 'reviews', 'arbitrary-review-id'), reviewData('traveler-uid')),
  );
});

async function seedDistrict(id, data) {
  await testEnvironment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'districts', id), data);
  });
}

async function seedPlace(id, data) {
  await testEnvironment.withSecurityRulesDisabled(async (context) => {
    const database = context.firestore();
    const counter = await getDoc(doc(database, 'districtPlaceCounts', data.districtId));
    await createPlace(doc(database, 'places', id), data, (counter.data()?.count ?? 0) + 1);
  });
}

function createPlace(reference, data, count = 1) {
  const database = reference.firestore;
  const batch = writeBatch(database);
  batch.set(reference, data);
  batch.set(doc(database, 'districtPlaceCounts', data.districtId), {
    count, placeId: reference.id,
  });
  return batch.commit();
}

function districtData(name, province) {
  return {
    name,
    province,
    description: `${name} travel information`,
    experienceTypes: ['Nature'],
    updatedAt: Timestamp.now(),
  };
}

function placeData(name, category, districtId) {
  return {
    name,
    category,
    districtId,
    description: `${name} travel information`,
    updatedAt: Timestamp.now(),
  };
}

function userProfile(uid) {
  return {
    uid,
    fullName: 'Pooja Traveler',
    displayName: 'Pooja Traveler',
    email: 'pooja@example.com',
    policyAccepted: true,
    policyVersion: '1.0',
    policyAcceptedAt: Timestamp.now(),
    createdAt: Timestamp.now(),
  };
}

function visitData() {
  return {
    placeId: 'kaski--sarangkot',
    placeName: 'Sarangkot',
    districtId: 'kaski',
    visitedAt: Timestamp.now(),
    notes: 'Sunrise hike',
    rating: 5,
    createdAt: Timestamp.now(),
    updatedAt: Timestamp.now(),
  };
}

function journalData() {
  return {
    title: 'Sunrise at Sarangkot',
    body: 'The mountains were clear this morning.',
    placeId: '',
    districtId: '',
    entryDate: Timestamp.now(),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

function photoData(storagePath = 'users/traveler-uid/photos/sunrise.jpg') {
  return {
    downloadUrl: 'https://example.com/sunrise.jpg',
    storagePath,
    caption: 'First light over the Annapurnas',
    placeId: 'kaski--sarangkot',
    districtId: 'kaski',
    capturedAt: Timestamp.now(),
    createdAt: Timestamp.now(),
    updatedAt: Timestamp.now(),
  };
}

function journeyDnaData() {
  return {
    traits: ['Nature', 'Photography'],
    summary: 'You seek quiet mountain mornings.',
    updatedAt: Timestamp.now(),
  };
}

function reviewData(ownerUid) {
  return {
    ownerUid,
    displayName: 'Pooja Traveler',
    targetType: 'place',
    targetId: 'kaski--sarangkot',
    rating: 5,
    text: 'Beautiful sunrise viewpoint.',
    createdAt: Timestamp.now(),
    updatedAt: Timestamp.now(),
  };
}

async function seedJournalCatalog() {
  await testEnvironment.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'districts/kaski'), {name:'Kaski', province:'Gandaki'});
    await setDoc(doc(db, 'places/kaski--sarangkot'), {districtId:'kaski', name:'Sarangkot'});
  });
}

test('catalog ticket and permit access, parent checks and metadata validation', async () => {
  await seedJournalCatalog();
  const admin = testEnvironment.authenticatedContext('admin', {admin:true}).firestore();
  const traveler = testEnvironment.authenticatedContext('traveler').firestore();
  const guest = testEnvironment.unauthenticatedContext().firestore();
  // Synthetic rules fixtures only.
  const row = {kind:'Ticket', name:'Test', status:'Required', visitor:'Nepali',
    verified:serverTimestamp(), source:'https://ntb.gov.np/en/plan-your-trip/before-you-come/heritage-site-entry-fees'};
  for (const parent of ['districts/kaski','places/kaski--sarangkot']) {
    const path = parent + '/entryRequirements/sample';
    const ref = doc(admin,path);
    await assertSucceeds(setDoc(ref,row));
    await assertSucceeds(getDocs(collection(traveler,parent+'/entryRequirements')));
    for (const db of [traveler,guest]) {
      await assertFails(setDoc(doc(db,path),row));
      await assertFails(deleteDoc(doc(db,path)));
    }
    await assertFails(getDoc(doc(guest,path)));
    await assertSucceeds(updateDoc(ref,{fee:20,currency:'NPR'}));
    for (const patch of [{fee:-1},{currency:'XYZ'},{visitor:'invalid'},{kind:'unknown'},
      {verified:Timestamp.fromMillis(Date.now()+86400000)},{source:'https://ntb.gov.np.invalid/'},
      {status:'unknown'},{name:' '},{documents:''},{extra:1}]) {
      await assertFails(updateDoc(ref,patch));
    }
    await assertSucceeds(setDoc(ref,{...row,kind:'Permit',status:'Not Required'}));
    await assertSucceeds(deleteDoc(ref));
  }
  await assertFails(setDoc(doc(admin,'districts/unknown/entryRequirements/x'),row));
  await assertFails(setDoc(doc(admin,'users/traveler/entryRequirements/x'),row));
});

test('journal creation validates owner, timestamps, location, content and date', async () => {
  await seedJournalCatalog();
  const owner = testEnvironment.authenticatedContext('writer').firestore();
  const ref = doc(owner,'users/writer/journalEntries/travel');
  for (const patch of [{title:' '},{body:'  '},{title:'x'.repeat(121)},{body:'x'.repeat(5001)},
    {entryDate:Timestamp.fromMillis(Date.now()+86400000)},{createdAt:Timestamp.fromMillis(1)},
    {updatedAt:Timestamp.fromMillis(1)},{districtId:'missing'},{placeId:'missing'},
    {activities:42},{activities:'x'.repeat(501)},
    {districtId:'kaski',placeId:'other'},{owner:'someone'}]) {
    await assertFails(setDoc(ref,{...journalData(),...patch}));
  }
  await assertSucceeds(setDoc(ref,{...journalData(),districtId:'kaski',placeId:'kaski--sarangkot'}));
  assert.equal((await getDoc(ref)).data().placeId,'kaski--sarangkot');
  await assertSucceeds(updateDoc(ref, {body:'', activities:'Hiking', updatedAt:serverTimestamp()}));
  assert.equal((await getDoc(ref)).data().activities, 'Hiking');
});

test('journal edits persist, preserve creation time and reject other accounts and missing updates', async () => {
  const owner = testEnvironment.authenticatedContext('writer').firestore();
  const path='users/writer/journalEntries/private';
  const ref=doc(owner,path);
  await assertSucceeds(setDoc(ref,journalData()));
  const original=(await getDoc(ref)).data();
  const edit={title:'Revised',updatedAt:serverTimestamp()};
  for (const ctx of [testEnvironment.unauthenticatedContext(),testEnvironment.authenticatedContext('other'),
    testEnvironment.authenticatedContext('admin',{admin:true})]) {
    const foreign=doc(ctx.firestore(),path);
    await assertFails(getDoc(foreign));
    await assertFails(setDoc(foreign,journalData()));
    await assertFails(updateDoc(foreign,edit));
    await assertFails(deleteDoc(foreign));
  }
  await assertFails(updateDoc(ref,{...edit,body:' '}));
  await assertFails(updateDoc(ref,{...edit,createdAt:serverTimestamp()}));
  await assertFails(updateDoc(ref,{title:'No timestamp'}));
  assert.equal((await getDoc(ref)).data().title,original.title);
  await assertSucceeds(updateDoc(ref,edit));
  const saved=(await getDoc(ref)).data();
  assert.equal(saved.title,'Revised');
  assert.ok(saved.createdAt.isEqual(original.createdAt));
  assert.ok(saved.updatedAt.toMillis()>original.updatedAt.toMillis());
  await assertSucceeds(deleteDoc(ref));
  assert.equal((await getDoc(ref)).exists(),false);
  await assert.rejects(updateDoc(ref,edit));
});
