import { getApps, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';

const projectId = process.env.GCLOUD_PROJECT;
const authEmulatorHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
const firestoreEmulatorHost = process.env.FIRESTORE_EMULATOR_HOST;

if (projectId !== 'demo-myyatra') {
  throw new Error(
    'Refusing to provision users unless GCLOUD_PROJECT is demo-myyatra.',
  );
}
if (!['127.0.0.1:9099', 'localhost:9099'].includes(authEmulatorHost)) {
  throw new Error(
    'Refusing to provision users unless Auth Emulator host is local port 9099.',
  );
}
if (!['127.0.0.1:8080', 'localhost:8080'].includes(firestoreEmulatorHost)) {
  throw new Error(
    'Refusing to provision users unless Firestore Emulator host is local port 8080.',
  );
}

if (getApps().length > 0) {
  throw new Error('Start this provisioning script in a fresh Node process.');
}

const app = initializeApp({ projectId: 'demo-myyatra' });
const auth = getAuth(app);
class SetupError extends Error {}

const accounts = [
  { prefix: 'MYYATRA_EMULATOR_ADMIN', isAdministrator: true },
  { prefix: 'MYYATRA_EMULATOR_USER', isAdministrator: false },
].map((account) => ({
  ...account,
  email: process.env[`${account.prefix}_EMAIL`]?.trim().toLowerCase(),
}));

async function findAccount({ email }) {
  try {
    return await auth.getUserByEmail(email);
  } catch (error) {
    if (error.code === 'auth/user-not-found') return null;
    throw error;
  }
}

try {
  if (accounts.some(({email}) => !email) || accounts[0].email === accounts[1].email) {
    throw new SetupError('Set distinct administrator and traveler emails.');
  }
  const existing = await Promise.all(accounts.map(findAccount));
  for (const [index, account] of accounts.entries()) {
    const user = existing[index];
    if (user && (user.disabled || (user.customClaims?.admin === true) !== account.isAdministrator)) {
      throw new SetupError(`Existing emulator account needs review: ${account.email}. No accounts were changed.`);
    }
    if (!user && (process.env[`${account.prefix}_PASSWORD`]?.length ?? 0) < 6) {
      throw new SetupError(`Supply ${account.prefix}_PASSWORD for the missing account using a hidden prompt.`);
    }
  }
  for (const [index, { email, prefix, isAdministrator }] of accounts.entries()) {
    if (existing[index]) {
      console.log(`Existing emulator user preserved: ${email}`);
      continue;
    }
    const user = await auth.createUser({
      email, password: process.env[`${prefix}_PASSWORD`], emailVerified: true,
    });
    if (isAdministrator) await auth.setCustomUserClaims(user.uid, { admin: true });
    console.log(`Emulator user created: ${email}`);
  }
} catch (error) {
  const code = typeof error.code === 'string' && /^auth\/[a-z-]+$/.test(error.code)
    ? error.code
    : null;
  console.error(error instanceof SetupError ? error.message :
    code ? `Auth Emulator setup failed (${code}).` : 'Could not reach or verify the local Auth Emulator.');
  process.exitCode = 1;
} finally {
  await app.delete();
}
