// Level 2 / 3 — Live Activity pushes.
//   Level 2: UPDATE a running Live Activity via APNs (BPM + tap history keep
//            ticking on the lock screen even when the app is asleep).
//   Level 3: push-to-START a Live Activity when the app is fully closed.
//
// The APNs `content-state` JSON MUST match the Swift ContentState exactly
// (heartbeat/HeartbeatActivityAttributes.swift):
//     myBPM: Double, partnerBPM: Double, isPaired: Bool,
//     recentTaps: [{ sender: String, label: String, time: Double }]
// and `attributes` must match HeartbeatActivityAttributes:
//     roomCode, myName, partnerName
// A mismatch crashes the widget extension — keep all three copies in lockstep.

import { getDatabase } from "firebase-admin/database";
import { onValueWritten, onValueCreated } from "firebase-functions/v2/database";
import { logger } from "firebase-functions/v2";
import { defineSecret, defineString } from "firebase-functions/params";
import { sendApns, type ApnsConfig, type ApnsEnv } from "./apns.js";
import { otherSlot } from "./taps.js";

const REGION = "us-central1";

// --- Secrets / params (set via `firebase functions:secrets:set` + env) -------
const APNS_P8 = defineSecret("APNS_P8"); // contents of the .p8 file
const APNS_KEY_ID = defineString("APNS_KEY_ID");
const APNS_TEAM_ID = defineString("APNS_TEAM_ID");
const APNS_BUNDLE_ID = defineString("APNS_BUNDLE_ID", {
  default: "com.jarom.heartbeat",
});
const APNS_HOST = defineString("APNS_HOST", {
  default: "api.sandbox.push.apple.com", // dev builds; prod: api.push.apple.com
});

function apnsConfig(): ApnsConfig {
  return {
    keyId: APNS_KEY_ID.value(),
    teamId: APNS_TEAM_ID.value(),
    p8: APNS_P8.value(),
    bundleId: APNS_BUNDLE_ID.value(),
    defaultHost: APNS_HOST.value(),
  };
}

const SECRET_OPTS = { region: REGION, secrets: [APNS_P8] };

// --- Content-state assembly --------------------------------------------------

type TapEntry = { sender: string; label: string; time: number };

/** Builds the ContentState for `recipientSlot`'s Live Activity (their POV). */
async function buildContentState(code: string, recipientSlot: string) {
  const db = getDatabase();
  const partnerSlot = otherSlot(recipientSlot);
  const [mineSnap, theirsSnap, tapsSnap] = await Promise.all([
    db.ref(`/rooms/${code}/slots/${recipientSlot}/bpm`).get(),
    db.ref(`/rooms/${code}/slots/${partnerSlot}/bpm`).get(),
    db.ref(`/rooms/${code}/recentTaps`).get(),
  ]);
  const recentTaps: TapEntry[] = (tapsSnap.val() as TapEntry[] | null) ?? [];
  return {
    myBPM: Number(mineSnap.val()) || 0,
    partnerBPM: Number(theirsSnap.val()) || 0,
    isPaired: true,
    recentTaps: recentTaps.slice(0, 3),
  };
}

async function names(code: string, recipientSlot: string) {
  const db = getDatabase();
  const partnerSlot = otherSlot(recipientSlot);
  const [mine, theirs] = await Promise.all([
    db.ref(`/rooms/${code}/slots/${recipientSlot}/displayName`).get(),
    db.ref(`/rooms/${code}/slots/${partnerSlot}/displayName`).get(),
  ]);
  return {
    myName: (mine.val() as string) || "Me",
    partnerName: (theirs.val() as string) || "Partner",
  };
}

async function recipientPush(code: string, recipientSlot: string) {
  const snap = await getDatabase()
    .ref(`/rooms/${code}/slots/${recipientSlot}/push`)
    .get();
  return (
    (snap.val() as {
      laUpdateToken?: string;
      laStartToken?: string;
      apnsEnv?: ApnsEnv;
    } | null) ?? null
  );
}

// --- Push helpers ------------------------------------------------------------

/** Push an UPDATE to recipientSlot's running Live Activity (no-op if no token). */
async function pushUpdate(code: string, recipientSlot: string): Promise<void> {
  const push = await recipientPush(code, recipientSlot);
  if (!push?.laUpdateToken) return;
  const contentState = await buildContentState(code, recipientSlot);
  const payload = {
    aps: {
      timestamp: Math.floor(Date.now() / 1000),
      event: "update",
      "content-state": contentState,
    },
  };
  try {
    await sendApns(
      apnsConfig(),
      push.laUpdateToken,
      payload,
      { pushType: "liveactivity", priority: 10 },
      push.apnsEnv
    );
    logger.info(`LA update → ${code}/${recipientSlot}`);
  } catch (err) {
    logger.warn(`LA update failed ${code}/${recipientSlot}: ${String(err)}`);
  }
}

/** push-to-START recipientSlot's Live Activity (when their app may be closed). */
async function pushStart(code: string, recipientSlot: string): Promise<void> {
  const push = await recipientPush(code, recipientSlot);
  if (!push?.laStartToken) return; // never registered a start token
  const [contentState, who] = await Promise.all([
    buildContentState(code, recipientSlot),
    names(code, recipientSlot),
  ]);
  const payload = {
    aps: {
      timestamp: Math.floor(Date.now() / 1000),
      event: "start",
      "attributes-type": "HeartbeatActivityAttributes",
      attributes: { roomCode: code, myName: who.myName, partnerName: who.partnerName },
      "content-state": contentState,
      alert: {
        title: `${who.partnerName} connected`,
        body: "You're sharing heartbeats 💕",
      },
    },
  };
  try {
    await sendApns(
      apnsConfig(),
      push.laStartToken,
      payload,
      { pushType: "liveactivity", priority: 10 },
      push.apnsEnv
    );
    logger.info(`LA push-to-start → ${code}/${recipientSlot}`);
  } catch (err) {
    logger.warn(`LA start failed ${code}/${recipientSlot}: ${String(err)}`);
  }
}

// --- Triggers ----------------------------------------------------------------

// L2: a partner's BPM changed → update the OTHER partner's Live Activity,
// where this value is shown as partnerBPM.
export const onBpmChangedLiveActivity = onValueWritten(
  { ref: "/rooms/{code}/slots/{slot}/bpm", ...SECRET_OPTS },
  async (event) => {
    const after = event.data.after.val();
    if (after === null || after === undefined) return;
    const { code, slot } = event.params as { code: string; slot: string };
    await pushUpdate(code, otherSlot(slot));
  }
);

// L2: the shared tap history changed → refresh BOTH activities so the new tap
// appears on each lock screen. (index.ts maintains rooms/{code}/recentTaps.)
export const onTapsChangedLiveActivity = onValueWritten(
  { ref: "/rooms/{code}/recentTaps", ...SECRET_OPTS },
  async (event) => {
    const { code } = event.params as { code: string };
    await Promise.all([pushUpdate(code, "A"), pushUpdate(code, "B")]);
  }
);

// L3: a partner came online (their fcmToken first appears) → push-to-start the
// OTHER partner's Live Activity so it shows up even if their app is closed.
export const onConnectStartLiveActivity = onValueCreated(
  { ref: "/rooms/{code}/slots/{slot}/push/fcmToken", ...SECRET_OPTS },
  async (event) => {
    const { code, slot } = event.params as { code: string; slot: string };
    await pushStart(code, otherSlot(slot));
  }
);
