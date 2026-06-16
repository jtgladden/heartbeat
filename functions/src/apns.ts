// Minimal raw APNs HTTP/2 client for ActivityKit (Live Activity) pushes.
// We send these directly (rather than through FCM) because push-to-start and
// Live Activity update payloads target a dedicated APNs topic and event model
// that the high-level FCM API doesn't fully expose.
//
// Auth is token-based: an ES256 JWT signed with your APNs Auth Key (.p8),
// reused for ~50 minutes (Apple allows up to 60).
//
// Dual-environment: APNs device tokens are environment-specific. Dev builds
// (Xcode) produce SANDBOX tokens; TestFlight/App Store builds produce
// PRODUCTION tokens. We pick the host from the per-device `apnsEnv` the app
// reports, and fall back to the other host on BadDeviceToken — so you can test
// from Xcode while real users are on the App Store, simultaneously.

import http2 from "node:http2";
import jwt from "jsonwebtoken";

export const APNS_PROD = "api.push.apple.com";
export const APNS_SANDBOX = "api.sandbox.push.apple.com";

export type ApnsConfig = {
  keyId: string;
  teamId: string;
  p8: string; // full contents of the .p8 file, including BEGIN/END lines
  bundleId: string; // e.g. com.jarom.heartbeat
  defaultHost: string; // used when the device didn't report its env
};

export type ApnsEnv = "sandbox" | "production" | undefined;

let cached: { token: string; iat: number } | null = null;

function providerToken(cfg: ApnsConfig): string {
  const now = Math.floor(Date.now() / 1000);
  if (cached && now - cached.iat < 3000) return cached.token;
  // Tolerate keys whose real newlines were turned into literal "\n" (e.g. when
  // pasted through a terminal). A valid PKCS#8 PEM needs actual line breaks.
  const key = cfg.p8.replace(/\\n/g, "\n").trim();
  const token = jwt.sign({ iss: cfg.teamId, iat: now }, key, {
    algorithm: "ES256",
    header: { alg: "ES256", kid: cfg.keyId },
  });
  cached = { token, iat: now };
  return token;
}

export type ApnsHeaders = {
  pushType: "liveactivity" | "alert";
  priority?: number; // 10 = immediate, 5 = power-conscious
  expiration?: number; // unix seconds; 0 = don't store/retry
};

type SendResult = { status: number; reason?: string };

/** Single POST to one APNs host. Resolves with status+reason (never rejects on HTTP error). */
function sendOnce(
  cfg: ApnsConfig,
  host: string,
  deviceToken: string,
  payload: unknown,
  headers: ApnsHeaders
): Promise<SendResult> {
  return new Promise((resolve, reject) => {
    const client = http2.connect(`https://${host}`);
    client.on("error", reject);

    const req = client.request({
      ":method": "POST",
      ":path": `/3/device/${deviceToken}`,
      authorization: `bearer ${providerToken(cfg)}`,
      "apns-topic": `${cfg.bundleId}.push-type.liveactivity`,
      "apns-push-type": headers.pushType,
      "apns-priority": String(headers.priority ?? 10),
      ...(headers.expiration !== undefined
        ? { "apns-expiration": String(headers.expiration) }
        : {}),
      "content-type": "application/json",
    });

    let status = 0;
    let body = "";
    req.on("response", (h) => {
      status = Number(h[":status"]);
    });
    req.setEncoding("utf8");
    req.on("data", (chunk) => (body += chunk));
    req.on("end", () => {
      client.close();
      let reason: string | undefined;
      if (body) {
        try {
          reason = JSON.parse(body).reason;
        } catch {
          reason = body;
        }
      }
      resolve({ status, reason });
    });
    req.on("error", reject);
    req.write(JSON.stringify(payload));
    req.end();
  });
}

/**
 * Sends to the host matching the device's reported env, retrying the other host
 * once if APNs says BadDeviceToken (i.e. our env guess was wrong). Resolves on
 * 200, throws otherwise.
 */
export async function sendApns(
  cfg: ApnsConfig,
  deviceToken: string,
  payload: unknown,
  headers: ApnsHeaders,
  env: ApnsEnv
): Promise<void> {
  const order =
    env === "production"
      ? [APNS_PROD, APNS_SANDBOX]
      : env === "sandbox"
      ? [APNS_SANDBOX, APNS_PROD]
      : cfg.defaultHost === APNS_PROD
      ? [APNS_PROD, APNS_SANDBOX]
      : [APNS_SANDBOX, APNS_PROD];

  let last: SendResult | null = null;
  for (const host of order) {
    const res = await sendOnce(cfg, host, deviceToken, payload, headers);
    if (res.status === 200) return;
    last = res;
    // Only the wrong-environment case is worth retrying the other host for.
    if (res.reason !== "BadDeviceToken") break;
  }
  throw new Error(`APNs ${last?.status}: ${last?.reason ?? "(no reason)"}`);
}
