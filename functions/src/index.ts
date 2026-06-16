// Cloud Functions for heartbeat
// =============================
// Level 1 (this file): regular alert push notifications, sent from the server
// when a partner taps or connects — so they arrive even when the recipient's
// app is fully closed (the "BeReal" model).
//
// Level 2 / 3 (live-activity.ts): push-to-start + push-updated Live Activities.
//
// Data model (Realtime Database):
//   rooms/{code}/slots/{A|B}:
//     bpm, updatedAt, joinedAt, displayName,
//     push: { fcmToken, laUpdateToken, laStartToken, prefs: { taps, spikes } }
//   rooms/{code}/taps/{A|B}: { pattern, sentAt, message?, intervals? }

import { initializeApp } from "firebase-admin/app";
import { getDatabase } from "firebase-admin/database";
import { getMessaging } from "firebase-admin/messaging";
import { onValueWritten, onValueCreated } from "firebase-functions/v2/database";
import { logger } from "firebase-functions/v2";
import { tapTitle, tapLabel, otherSlot, type TapData } from "./taps.js";

initializeApp();

// The default RTDB instance (heartbeat-5aa4f-default-rtdb) lives in us-central1,
// so the triggers must run there too.
const REGION = "us-central1";

type PushInfo = {
  fcmToken?: string;
  laUpdateToken?: string;
  laStartToken?: string;
  prefs?: { taps?: boolean; spikes?: boolean };
};

/** Reads a slot's push info + display name in one round-trip each. */
async function slotPush(code: string, slot: string): Promise<PushInfo | null> {
  const snap = await getDatabase().ref(`/rooms/${code}/slots/${slot}/push`).get();
  return snap.exists() ? (snap.val() as PushInfo) : null;
}

async function slotName(code: string, slot: string): Promise<string> {
  const snap = await getDatabase().ref(`/rooms/${code}/slots/${slot}/displayName`).get();
  return (snap.val() as string) || "Your partner";
}

// ---------------------------------------------------------------------------
// L1.1 — Partner sent a tap → push the recipient.
// ---------------------------------------------------------------------------
export const onTapWritten = onValueWritten(
  { ref: "/rooms/{code}/taps/{slot}", region: REGION },
  async (event) => {
    const after = event.data.after.val() as TapData | null;
    if (!after || !after.pattern) return; // tap cleared / deleted

    // Only react to genuinely new taps (sentAt advanced), not metadata churn.
    const before = event.data.before.val() as TapData | null;
    if (before && before.sentAt === after.sentAt) return;

    const { code, slot } = event.params as { code: string; slot: string };
    const recipientSlot = otherSlot(slot);

    const [push, senderName] = await Promise.all([
      slotPush(code, recipientSlot),
      slotName(code, slot),
    ]);

    if (!push?.fcmToken) {
      logger.info(`No fcmToken for ${code}/${recipientSlot} — skipping tap push`);
      return;
    }
    if (push.prefs?.taps === false) {
      logger.info(`Recipient ${code}/${recipientSlot} disabled tap notifications`);
      return;
    }

    await getMessaging().send({
      token: push.fcmToken,
      notification: {
        title: tapTitle(after.pattern, after.message),
        body: `${senderName} is thinking of you — open heartbeat to reply`,
      },
      apns: {
        payload: { aps: { sound: "default", "thread-id": "tap" } },
      },
      data: { type: "tap", pattern: String(after.pattern) },
    });
    logger.info(`Sent tap push → ${code}/${recipientSlot}`);

    // Maintain the shared recentTaps list (newest first, max 3). Writing it
    // triggers onTapsChangedLiveActivity, which refreshes both lock screens.
    const entry = {
      sender: senderName,
      label: tapLabel(after.pattern, after.message),
      time: (after.sentAt ?? Date.now()) / 1000,
    };
    await getDatabase()
      .ref(`/rooms/${code}/recentTaps`)
      .transaction((current: typeof entry[] | null) => {
        const list = Array.isArray(current) ? current : [];
        return [entry, ...list].slice(0, 3);
      });
  }
);

// ---------------------------------------------------------------------------
// L1.2 — Partner came online (their fcmToken first appears) → push the other.
// onValueCreated fires only when the token node is first created, so routine
// token refreshes (which overwrite the existing value) don't re-notify.
// ---------------------------------------------------------------------------
export const onPartnerConnected = onValueCreated(
  { ref: "/rooms/{code}/slots/{slot}/push/fcmToken", region: REGION },
  async (event) => {
    const { code, slot } = event.params as { code: string; slot: string };
    const recipientSlot = otherSlot(slot);

    const [push, who] = await Promise.all([
      slotPush(code, recipientSlot),
      slotName(code, slot),
    ]);

    if (!push?.fcmToken) return; // partner not present yet — nobody to tell

    await getMessaging().send({
      token: push.fcmToken,
      notification: {
        title: `${who} connected`,
        body: "You're sharing heartbeats now 💕",
      },
      apns: { payload: { aps: { sound: "default", "thread-id": "connect" } } },
      data: { type: "connect" },
    });
    logger.info(`Sent connect push → ${code}/${recipientSlot}`);
  }
);

// Level 2 / 3 Live Activity push functions (push-to-start + push updates).
export * from "./live-activity.js";
