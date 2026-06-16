// Mirror of the Swift `TapPattern` labels (heartbeat/TapPattern.swift) so
// server-sent notifications read identically to the in-app ones.

export type TapData = {
  pattern?: string;
  sentAt?: number;
  message?: string;
  intervals?: number[];
};

const RECEIVED_LABELS: Record<string, string> = {
  single: "Thinking of you",
  double: "Missing you",
  love: "I love you",
  custom: "Custom tap",
};

/** Notification title for a received tap, mirroring TapPattern.receivedLabel. */
export function tapTitle(pattern: string, message?: string): string {
  if (pattern === "custom") {
    return message && message.length > 0 ? message : "Custom tap";
  }
  return RECEIVED_LABELS[pattern] ?? "New tap";
}

/** Short label stored in the Live Activity's recentTaps list (TapEntry.label). */
export function tapLabel(pattern: string, message?: string): string {
  if (pattern === "custom") {
    return message && message.length > 0 ? message : "Custom";
  }
  return RECEIVED_LABELS[pattern] ?? "Tap";
}

export const otherSlot = (slot: string): string => (slot === "A" ? "B" : "A");
