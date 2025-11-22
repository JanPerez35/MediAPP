// functions/index.js

/**
 * Sends an FCM push whenever a new log is written under:
 *   devices/{deviceId}/logs/{logId}
 *
 * Your Flutter app writes FCM tokens to: users/{uid}/fcmTokens/{token}
 */

const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const admin = require('firebase-admin');

admin.initializeApp();
const db = admin.firestore();

exports.notifyOnLog = onDocumentCreated('devices/{deviceId}/logs/{logId}', async (event) => {
    const snap = event.data;
    if (!snap) return;
    const log = snap.data() || {};

    const type = String(log.type || '');
    const pill = Number(log.pill || 0);
    const msg = String(
        log.msg ||
        (type === 'pill_low'
            ? `Pill ${pill} is running low`
            : type === 'time_to_take'
                ? `Time to take Pill ${pill}`
                : 'Update')
    );

    const title =
        type === 'pill_low'
            ? `Pill ${pill} low`
            : type === 'time_to_take'
                ? `Time to take Pill ${pill}`
                : 'MediLock';

    // Collect all FCM tokens from users/*/fcmTokens/*
    const usersSnap = await db.collection('users').get();
    const tokens = [];
    for (const u of usersSnap.docs) {
        const sub = await u.ref.collection('fcmTokens').get();
        sub.forEach((td) => tokens.push(td.id)); // doc ID is the token
    }
    if (tokens.length === 0) return;

    const payload = {
        notification: { title, body: msg },
        data: {
            type: String(type),
            pill: String(pill),
            deviceId: String(event.params.deviceId),
        },
    };

    // Send in chunks (max 500 tokens per call)
    const chunk = 500;
    for (let i = 0; i < tokens.length; i += chunk) {
        const slice = tokens.slice(i, i + chunk);
        await admin.messaging().sendEachForMulticast({ tokens: slice, ...payload });
    }
});
