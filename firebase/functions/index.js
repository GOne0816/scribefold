const {onSchedule} = require('firebase-functions/v2/scheduler');
const {initializeApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
initializeApp();

// Remove content, keep the ID as a tombstone. Each note is rechecked in a
// transaction so a concurrent restore is never erased by a stale query result.
exports.expireTrash = onSchedule({schedule: 'every 24 hours', timeZone: 'UTC', region: 'us-central1'}, async () => {
  const db = getFirestore();
  const cutoff = Date.now() - 30 * 24 * 60 * 60 * 1000;
  let cursor;
  while (true) {
    let query = db.collectionGroup('notes')
      .where('isDeleted', '==', true).where('isPurged', '==', false)
      .where('deletedAt', '<=', cutoff).orderBy('deletedAt').limit(200);
    if (cursor) query = query.startAfter(cursor);
    const page = await query.get();
    if (page.empty) break;
    // Process in small parallel batches to limit function resource usage.
    for (let offset = 0; offset < page.docs.length; offset += 20) {
      await Promise.all(page.docs.slice(offset, offset + 20).map(doc => db.runTransaction(async tx => {
        const snapshot = await tx.get(doc.ref);
        const n = snapshot.data();
        if (!n || !n.isDeleted || n.isPurged || n.deletedAt > cutoff) return;
        tx.update(doc.ref, {title: '', blocks: [], labels: [], isPurged: true,
          updatedAt: Math.max(Date.now(), n.updatedAt + 1)});
      })));
    }
    cursor = page.docs[page.docs.length - 1];
  }
});
