import {readFile} from 'node:fs/promises';
import assert from 'node:assert/strict';
import {after, before, beforeEach, test} from 'node:test';
import {initializeTestEnvironment, assertFails, assertSucceeds} from '@firebase/rules-unit-testing';
import {doc, setDoc, getDoc, deleteDoc, updateDoc, serverTimestamp, Timestamp, Bytes, collection, getDocs, query, where, orderBy, limit} from 'firebase/firestore';
let env;
const path = 'users/alice/notes/test-note';
const sample = () => ({id: 'test-note', title: 'Hello', blocks: [], labels: [], color: 'violet', isPinned: false, isArchived: false, isDeleted: false, isPurged: false, tileSize: 'auto', createdAt: 100, updatedAt: 200, deletedAt: null});
before(async () => {
  env = await initializeTestEnvironment({projectId: 'demo-nexa-notes', firestore: {rules: await readFile('../../firebase/firestore.rules', 'utf8')}});
});
beforeEach(async () => { await env.clearFirestore(); });
after(async () => { await env?.cleanup(); });
test('owner can write and restore their note', async () => {
  const db = env.authenticatedContext('alice').firestore();
  await assertSucceeds(setDoc(doc(db, path), sample()));
  await assertSucceeds(getDoc(doc(db, path)));
});
test('login fields and version payloads persist under existing owner-only rules', async () => {
  const db = env.authenticatedContext('alice').firestore();
  const blocks = [{id: 'login-1', kind: 'login', delta: [{insert: '\n'}], checked: false, depth: 0, gapAfter: 0,
    login: {platform: 'Steam', account: 'player', password: '  sample: =  '}}];
  await assertSucceeds(setDoc(doc(db, path), {...sample(), blocks}));
  assert.deepEqual((await getDoc(doc(db, path))).data().blocks, blocks);
  const version = {...revision(), contentJson: JSON.stringify({title: 'Accounts', blocks, labels: []})};
  await assertSucceeds(setDoc(doc(db, revisionPath), version));
  assert.deepEqual(JSON.parse((await getDoc(doc(db, revisionPath))).data().contentJson).blocks, blocks);
  const other = env.authenticatedContext('bob').firestore();
  await assertFails(getDoc(doc(other, path)));
  await assertFails(getDoc(doc(other, revisionPath)));
});
test('unauthenticated and other-account reads/writes are denied', async () => {
  await assertFails(setDoc(doc(env.unauthenticatedContext().firestore(), path), sample()));
  await assertFails(getDoc(doc(env.authenticatedContext('bob').firestore(), path)));
  await assertFails(setDoc(doc(env.authenticatedContext('bob').firestore(), path), sample()));
});
test('visible encrypted-card name round-trips under the existing owner-only rules', async () => {
  const db = env.authenticatedContext('alice').firestore();
  const sealed = {version: 2, kdf: 'random-256', iterations: 0, recovery: 'google',
    salt: 'AAAAAAAAAAAAAAAAAAAAAA==', payload: 'opaque authenticated ciphertext', images: [], label: 'Union Bank card'};
  const note = {...sample(), title: '', labels: [], blocks: [{id: 'encrypted', kind: 'encrypted', delta: [{insert: '\n'}], sealed}]};
  await assertSucceeds(setDoc(doc(db, path), note));
  assert.deepEqual((await getDoc(doc(db, path))).data(), note);
  await assertSucceeds(updateDoc(doc(db, path), {blocks: [{...note.blocks[0], sealed: {...sealed, label: 'Travel documents'}}], updatedAt: 300}));
  for (const stranger of [env.unauthenticatedContext(), env.authenticatedContext('bob')]) {
    await assertFails(getDoc(doc(stranger.firestore(), path)));
    await assertFails(updateDoc(doc(stranger.firestore(), path), {blocks: note.blocks, updatedAt: 400}));
  }
});
test('older updates and hard deletes are rejected', async () => {
  const db = env.authenticatedContext('alice').firestore();
  await setDoc(doc(db, path), sample());
  await assertFails(updateDoc(doc(db, path), {updatedAt: 150, title: 'Old offline version'}));
  await assertFails(deleteDoc(doc(db, path)));
});
test('trash restores, but a purged note cannot be resurrected', async () => {
  const db = env.authenticatedContext('alice').firestore();
  await setDoc(doc(db, path), sample());
  await assertSucceeds(updateDoc(doc(db, path), {isDeleted: true, deletedAt: 300, updatedAt: 300}));
  await assertSucceeds(updateDoc(doc(db, path), {isDeleted: false, updatedAt: 400}));
  await assertSucceeds(updateDoc(doc(db, path), {title: '', isDeleted: true, deletedAt: 500, isPurged: true, updatedAt: 500}));
  await assertFails(updateDoc(doc(db, path), {title: 'Resurrected', isDeleted: false, isPurged: false, updatedAt: 600}));
});
test('invalid shapes, note IDs and deletion timestamps are rejected', async () => {
  const db = env.authenticatedContext('alice').firestore();
  await assertFails(setDoc(doc(db, path), {...sample(), id: 'different-id'}));
  await assertFails(setDoc(doc(db, path), {...sample(), isDeleted: true}));
  await assertFails(setDoc(doc(db, path), {...sample(), blocks: 'invalid'}));
});

const revisionPath = `${path}/versions/200_${'a'.repeat(24)}`;
const revision = () => ({id: `200_${'a'.repeat(24)}`, noteId: 'test-note', contentJson: '{"title":"Saved","blocks":[],"labels":[]}', contentHash: 'a'.repeat(64), editedAt: 200, capturedAt: 300, reason: 'automatic', storedAt: serverTimestamp()});
async function withParent() {
  const db = env.authenticatedContext('alice').firestore();
  await setDoc(doc(db, path), sample());
  return db;
}
test('owner creates, queries and deletes history; other accounts and guests cannot', async () => {
  const db = await withParent();
  await assertSucceeds(setDoc(doc(db, revisionPath), revision()));
  await assertSucceeds(getDoc(doc(db, revisionPath)));
  await assertSucceeds(getDocs(query(collection(db, `${path}/versions`), orderBy('capturedAt', 'desc'), limit(30))));
  for (const stranger of [env.unauthenticatedContext(), env.authenticatedContext('bob')]) {
    const other = stranger.firestore();
    await assertFails(getDoc(doc(other, revisionPath)));
    await assertFails(getDocs(collection(other, `${path}/versions`)));
    await assertFails(setDoc(doc(other, revisionPath), revision()));
    await assertFails(deleteDoc(doc(other, revisionPath)));
  }
  await assertSucceeds(deleteDoc(doc(db, revisionPath)));
});
test('history requires an existing parent and purged notes reject new versions', async () => {
  const db = env.authenticatedContext('alice').firestore();
  await assertFails(setDoc(doc(db, revisionPath), revision()));
  await setDoc(doc(db, path), sample());
  await setDoc(doc(db, revisionPath), revision());
  await updateDoc(doc(db, path), {title: '', blocks: [], labels: [], isDeleted: true, isPurged: true, deletedAt: 400, updatedAt: 400});
  await assertSucceeds(getDocs(collection(db, `${path}/versions`)));
  await assertFails(setDoc(doc(db, `${path}/versions/201_${'b'.repeat(24)}`), {...revision(), id: `201_${'b'.repeat(24)}`, editedAt: 201}));
  await assertSucceeds(deleteDoc(doc(db, revisionPath)));
  await assertFails(setDoc(doc(db, revisionPath), revision()));
});
test('history is immutable, including timestamp, payload and identity', async () => {
  const db = await withParent();
  await setDoc(doc(db, revisionPath), revision());
  const saved = (await getDoc(doc(db, revisionPath))).data();
  await assertSucceeds(setDoc(doc(db, revisionPath), saved));
  for (const change of [{contentJson: 'replaced'}, {noteId: 'other'}, {reason: 'remote'}, {capturedAt: 900}, {storedAt: serverTimestamp()}, {extra: true}]) {
    await assertFails(updateDoc(doc(db, revisionPath), change));
  }
});
test('history rejects malformed fields, large payloads and forged storage times', async () => {
  const db = await withParent();
  for (const change of [{id: 'other'}, {noteId: 'other'}, {contentJson: []}, {contentJson: 'x'.repeat(800001)}, {contentHash: 'oops'}, {editedAt: -1}, {capturedAt: 100}, {reason: 'unknown'}, {storedAt: Timestamp.fromMillis(1)}, {extra: true}]) {
    await assertFails(setDoc(doc(db, revisionPath), {...revision(), ...change}));
  }
  const missing = revision(); delete missing.contentHash;
  await assertFails(setDoc(doc(db, revisionPath), missing));
});


test('new palette IDs round-trip on owner creates and updates without weakening access', async () => {
  const db = env.authenticatedContext('alice').firestore();
  const stranger = env.authenticatedContext('bob').firestore();
  for (const color of ['mint', 'peach', 'coral', 'slate']) {
    const id = `palette-${color}`;
    const ref = doc(db, `users/alice/notes/${id}`);
    await assertSucceeds(setDoc(ref, {...sample(), id, color}));
    assert.equal((await getDoc(ref)).data().color, color);
    await assertSucceeds(updateDoc(ref, {color: 'violet', updatedAt: 300}));
    await assertSucceeds(updateDoc(ref, {color, updatedAt: 400}));
    assert.equal((await getDoc(ref)).data().color, color);
    await assertFails(getDoc(doc(stranger, `users/alice/notes/${id}`)));
    await assertFails(updateDoc(doc(stranger, `users/alice/notes/${id}`), {color: 'mint', updatedAt: 500}));
    await assertFails(setDoc(doc(env.unauthenticatedContext().firestore(), `users/alice/notes/${id}`), {...sample(), id, color}));
  }
});

test('palette still rejects unknown IDs wrong types missing fields and ownership pollution', async () => {
  const db = env.authenticatedContext('alice').firestore();
  for (const color of ['arbitrary', '#a4d8b4', 123, null, 'x'.repeat(100000)]) {
    await assertFails(setDoc(doc(db, path), {...sample(), color}));
  }
  await setDoc(doc(db, path), {...sample(), color: 'mint'});
  await assertFails(updateDoc(doc(db, path), {color: 'unlisted', updatedAt: 300}));
  await assertFails(setDoc(doc(db, path), {id: 'test-note', color: 'coral', updatedAt: 300}));
  await assertFails(updateDoc(doc(db, path), {ownerId: 'bob', updatedAt: 300}));
  await assertFails(updateDoc(doc(db, path), {createdAt: 99, updatedAt: 300}));
  await assertFails(deleteDoc(doc(db, path)));
});

const imagePath = `${path}/images/${'b'.repeat(64)}`;
const image = () => ({id: 'b'.repeat(64), width: 320, height: 160,
  byteLength: 4, mime: 'image/jpeg', bytes: Bytes.fromUint8Array(new Uint8Array([255,216,255,217]))});
test('owner image bootstrap, immutable retry, query and durable cleanup', async () => {
  const db = env.authenticatedContext('alice').firestore();
  await assertSucceeds(setDoc(doc(db, imagePath), image()));
  await assertSucceeds(setDoc(doc(db, imagePath), image()));
  await assertSucceeds(setDoc(doc(db, path), sample()));
  await assertSucceeds(getDoc(doc(db, imagePath)));
  await assertSucceeds(getDocs(query(collection(db, `${path}/images`), limit(200))));
  await assertFails(updateDoc(doc(db, imagePath), {width: 321}));
  await assertSucceeds(updateDoc(doc(db, path), {title: '', isDeleted: true, isPurged: true, deletedAt: 500, updatedAt: 500}));
  await assertFails(setDoc(doc(db, `${path}/images/${'c'.repeat(64)}`), {...image(), id: 'c'.repeat(64)}));
  await assertFails(setDoc(doc(db, imagePath), image()));
  await assertSucceeds(getDocs(query(collection(db, `${path}/images`), limit(200))));
  await assertSucceeds(deleteDoc(doc(db, imagePath)));
});
test('image data is never accessible to guests or another account, including before parent creation', async () => {
  const db = env.authenticatedContext('alice').firestore();
  await setDoc(doc(db, imagePath), image());
  for (const stranger of [env.unauthenticatedContext(), env.authenticatedContext('bob')]) {
    const other = stranger.firestore();
    await assertFails(getDoc(doc(other, imagePath)));
    await assertFails(getDocs(collection(other, `${path}/images`)));
    await assertFails(setDoc(doc(other, imagePath), image()));
    await assertFails(deleteDoc(doc(other, imagePath)));
  }
});
test('image schema rejects forged paths, omitted/extra fields, invalid bounds and byte types', async () => {
  const db = env.authenticatedContext('alice').firestore();
  for (const patch of [{id: 'bad'}, {width: 0}, {height: 1921}, {width: 1.5},
    {mime: 'text/html'}, {bytes: 'secret'}, {byteLength: 3}, {extra: 'no'}]) {
    await assertFails(setDoc(doc(db, imagePath), {...image(), ...patch}));
  }
  const missing = image(); delete missing.mime;
  await assertFails(setDoc(doc(db, imagePath), missing));
  await assertFails(setDoc(doc(db, `${path}/images/bad-id`), {...image(), id: 'bad-id'}));
});
test('oversized image bytes are rejected independently of note document size', async () => {
  const db = env.authenticatedContext('alice').firestore();
  await assertFails(setDoc(doc(db, imagePath), {...image(), byteLength: 614401,
    bytes: Bytes.fromUint8Array(new Uint8Array(614401))}));
});

test('encrypted images retain owner isolation, immutable bytes and bounded ciphertext', async () => {
  const db = await withParent();
  const encrypted = {...image(), width: 1, height: 1, mime: 'application/octet-stream', byteLength: 64, bytes: Bytes.fromUint8Array(new Uint8Array(64))};
  await assertSucceeds(setDoc(doc(db, imagePath), encrypted));
  await assertSucceeds(setDoc(doc(db, imagePath), encrypted));
  await assertSucceeds(getDoc(doc(db, imagePath)));
  for (const stranger of [env.unauthenticatedContext(), env.authenticatedContext('bob')]) {
    const other = stranger.firestore();
    await assertFails(getDoc(doc(other, imagePath)));
    await assertFails(setDoc(doc(other, imagePath), encrypted));
    await assertFails(deleteDoc(doc(other, imagePath)));
  }
  for (const change of [{mime: 'text/plain'}, {width: 2}, {height: 2}, {byteLength: 27, bytes: Bytes.fromUint8Array(new Uint8Array(27))}, {byteLength: 614429, bytes: Bytes.fromUint8Array(new Uint8Array(614429))}, {extra: true}]) {
    await assertFails(setDoc(doc(db, `${path}/images/${'c'.repeat(64)}`), {...encrypted, id: 'c'.repeat(64), ...change}));
  }
  await assertFails(updateDoc(doc(db, imagePath), {bytes: Bytes.fromUint8Array(new Uint8Array(64).fill(1))}));
  await assertSucceeds(getDocs(query(collection(db, `${path}/images`), where('mime', '==', 'image/jpeg'), limit(150))));
  await assertSucceeds(deleteDoc(doc(db, imagePath)));
});

test('encrypted note envelope uses existing fields and preserves trash and purge semantics', async () => {
  const db = await withParent();
  const locked = {...sample(), title: '', labels: [], blocks: [{id: 'encrypted', kind: 'encrypted', delta: [{insert: '\n'}], sealed: {version: 1, payload: 'opaque authenticated ciphertext'}}], updatedAt: 400};
  await assertSucceeds(setDoc(doc(db, path), locked));
  await assertSucceeds(updateDoc(doc(db, path), {isDeleted: true, deletedAt: 500, updatedAt: 500}));
  await assertSucceeds(updateDoc(doc(db, path), {isDeleted: false, updatedAt: 600}));
  await assertFails(updateDoc(doc(db, path), {title: 'x'.repeat(50001), updatedAt: 700}));
  await assertFails(updateDoc(doc(db, path), {createdAt: 99, updatedAt: 700}));
  await assertSucceeds(updateDoc(doc(db, path), {title: '', blocks: [], labels: [], isDeleted: true, isPurged: true, deletedAt: 800, updatedAt: 800}));
  await assertFails(setDoc(doc(db, path), {...locked, updatedAt: 900}));
});

test('locked parents reject stale plaintext notes, histories and photos, but explicit unlock receipts work', async () => {
  const db = await withParent();
  const salt = 'MDEyMzQ1Njc4OWFiY2RlZg==';
  const locked = {...sample(), title: '', labels: [], blocks: [{id: 'encrypted', kind: 'encrypted', delta: [{insert:'\n'}], sealed: {salt, version: 1, payload: 'ciphertext'}}], updatedAt: 400};
  await setDoc(doc(db, path), locked);
  await assertFails(setDoc(doc(db, path), {...sample(), updatedAt: 500}));
  await assertFails(setDoc(doc(db, revisionPath), revision()));
  await assertFails(setDoc(doc(db, imagePath), image()));
  await assertSucceeds(setDoc(doc(db, imagePath), {...image(), unlockProof: salt}));
  await assertSucceeds(setDoc(doc(db, path), {...sample(), blocks: [{id:'text', kind:'paragraph', delta:[{insert:'restored\n'}], unlockProof:salt}], updatedAt: 600}));
  await assertSucceeds(setDoc(doc(db, revisionPath), revision()));
});

const recoveryPath = `${path}/recovery/${'d'.repeat(64)}`;
const recoveryData = () => ({version:1,ownerUid:'alice',noteId:'test-note',epoch:'MDEyMzQ1Njc4OWFiY2RlZg==',key:'A'.repeat(43)+'='});
const recentGoogle = (uid='alice',age=0,provider='google.com') => env.authenticatedContext(uid,{auth_time:Math.floor(Date.now()/1000)-age,firebase:{sign_in_provider:provider}}).firestore();
test('Google recovery is a separate exact-get immutable record with recent authentication', async()=>{
  const db=recentGoogle();
  await assertSucceeds(setDoc(doc(db,recoveryPath),recoveryData()));
  await assertSucceeds(getDoc(doc(db,recoveryPath)));
  await assertSucceeds(setDoc(doc(db,recoveryPath),recoveryData()));
  await assertFails(getDocs(collection(db,`${path}/recovery`)));
  await assertFails(updateDoc(doc(db,recoveryPath),{key:'B'.repeat(43)+'='}));
  await assertSucceeds(setDoc(doc(db,path),{...sample(),title:'',blocks:[{kind:'encrypted',sealed:{salt:recoveryData().epoch}}]}));
  await assertFails(deleteDoc(doc(db,recoveryPath)));
  await assertSucceeds(getDoc(doc(db,recoveryPath)));
});
test('recovery rejects guests, another owner, stale/future auth and other providers',async()=>{
  const db=recentGoogle();await setDoc(doc(db,recoveryPath),recoveryData());
  for(const denied of [env.unauthenticatedContext().firestore(),recentGoogle('bob'),recentGoogle('alice',301),recentGoogle('alice',-120),recentGoogle('alice',0,'password'),env.authenticatedContext('alice').firestore()]) {
    await assertFails(getDoc(doc(denied,recoveryPath)));
    await assertFails(setDoc(doc(denied,recoveryPath),recoveryData()));
    await assertFails(getDocs(collection(denied,`${path}/recovery`)));
  }
});
test('recovery validators reject corruption and ownership changes on create and update',async()=>{
  const db=recentGoogle();
  for(const patch of [{ownerUid:'bob'},{noteId:'other'},{key:'x'.repeat(1000000)},{key:123},{key:'x'.repeat(44)},{epoch:'x'.repeat(24)},{version:2},{extra:true}]) {
    await assertFails(setDoc(doc(db,recoveryPath),{...recoveryData(),...patch}));
  }
  const missing=recoveryData();delete missing.key;
  await assertFails(setDoc(doc(db,recoveryPath),missing));
  await setDoc(doc(db,recoveryPath),recoveryData());
  for(const patch of [{ownerUid:'bob'},{noteId:'other'},{key:'x'.repeat(1000000)},{key:123},{epoch:'x'.repeat(24)},{extra:true},{version:2}]) await assertFails(updateDoc(doc(db,recoveryPath),patch));
  await assertFails(setDoc(doc(db,`${path}/recovery/invalid-path`),recoveryData()));
});
test('purged parents deny recovery and new keys; unlocked parents permit owner cleanup',async()=>{
  const db=recentGoogle();await setDoc(doc(db,path),sample());await setDoc(doc(db,recoveryPath),recoveryData());
  await assertSucceeds(deleteDoc(doc(db,recoveryPath)));await setDoc(doc(db,recoveryPath),recoveryData());
  await updateDoc(doc(db,path),{title:'',blocks:[],labels:[],isDeleted:true,isPurged:true,deletedAt:600,updatedAt:600});
  await assertFails(getDoc(doc(db,recoveryPath)));
  await assertFails(setDoc(doc(db,`${path}/recovery/${'e'.repeat(64)}`),recoveryData()));
  await assertSucceeds(deleteDoc(doc(db,recoveryPath)));
});

// Match Android's REST commit/readback shape. Unsigned fixture tokens are
// accepted ONLY by the local emulator and can never authenticate production.
test('Android REST commit and readback accept a recent Google token without a client API key', async () => {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  assert.match(host, /^(127\.0\.0\.1|localhost):\d+$/);
  const now = Math.floor(Date.now() / 1000);
  const token = (uid, authTime = now) => [
    {alg: 'none', typ: 'JWT'},
    {iss: 'https://securetoken.google.com/demo-nexa-notes', aud: 'demo-nexa-notes',
      sub: uid, user_id: uid, iat: now, exp: now + 3600, auth_time: authTime,
      firebase: {sign_in_provider: 'google.com', identities: {'google.com': ['emulator-only']}}},
  ].map(value => Buffer.from(JSON.stringify(value)).toString('base64url')).join('.') + '.';
  const name = `projects/demo-nexa-notes/databases/(default)/documents/${recoveryPath}`;
  const fields = {version: {integerValue: '1'}};
  for (const [key, value] of Object.entries(recoveryData())) {
    if (key !== 'version') fields[key] = {stringValue: value};
  }
  const commit = await fetch(`http://${host}/v1/projects/demo-nexa-notes/databases/(default)/documents:commit`, {
    method: 'POST', headers: {'Authorization': `Bearer ${token('alice')}`, 'Content-Type': 'application/json'},
    body: JSON.stringify({writes: [{update: {name, fields}, currentDocument: {exists: false}}]}),
  });
  assert.equal(commit.status, 200, await commit.text());
  const get = (uid, authTime) => fetch(`http://${host}/v1/${name}`, {headers: {Authorization: `Bearer ${token(uid, authTime)}`}});
  const restored = await get('alice');
  assert.equal(restored.status, 200);
  assert.deepEqual((await restored.json()).fields, fields);
  assert.equal((await get('bob')).status, 403);
  assert.equal((await get('alice', now - 600)).status, 403);
});

test('a server-confirmed missing note has no readable history collection yet', async () => {
  const db = env.authenticatedContext('alice').firestore();
  assert.equal((await assertSucceeds(getDoc(doc(db, path)))).exists(), false);
  await assertFails(getDocs(collection(db, `${path}/versions`)));
});

test('table row maps upload and restore through the real SDK; nested row arrays fail before upload', async () => {
  const payload = JSON.parse(await readFile('../../test/fixtures/firestore-table-note.json', 'utf8'));
  const db = env.authenticatedContext('alice').firestore();
  const ref = doc(db, `users/alice/notes/${payload.id}`);
  const legacy = structuredClone(payload);
  legacy.blocks[0].table.rows = legacy.blocks[0].table.rows.map(row => row.cells);
  assert.throws(() => setDoc(ref, legacy), /Nested arrays are not supported/);
  await assertSucceeds(setDoc(ref, payload));
  assert.deepEqual((await getDoc(ref)).data(), payload);
  await assertFails(getDoc(doc(env.authenticatedContext('bob').firestore(), ref.path)));
});
