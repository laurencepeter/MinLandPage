export class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}
const bad = (msg) => new HttpError(400, msg);

export function str(v, field, { max, min = 0 } = {}) {
  if (v == null) v = "";
  if (typeof v !== "string") throw bad(`${field} must be text`);
  v = v.trim();
  if (v.length < min) throw bad(min === 1 ? `${field} is required` : `${field} is too short`);
  if (v.length > max) throw bad(`${field} must be at most ${max} characters`);
  return v;
}

export function int(v, field, { min = -1e6, max = 1e6, fallback = 0 } = {}) {
  if (v === "" || v == null) return fallback;
  const n = Number(v);
  if (!Number.isInteger(n) || n < min || n > max) throw bad(`${field} must be a whole number`);
  return n;
}

export function httpUrl(v) {
  const s = str(v, "URL", { min: 1, max: 2048 });
  let u;
  try {
    u = new URL(s);
  } catch {
    throw bad("URL is not valid");
  }
  if (u.protocol !== "https:" && u.protocol !== "http:") throw bad("URL must start with https:// or http://");
  if (u.username || u.password) throw bad("URL must not contain credentials");
  return u.href;
}

export function groupList(v) {
  if (v == null || v === "") return [];
  const arr = Array.isArray(v) ? v : String(v).split(",");
  const out = [...new Set(arr.map((g) => str(g, "Group", { max: 120 })).filter(Boolean))];
  if (out.length > 50) throw bad("At most 50 groups per link");
  return out;
}

// Detect image type from content, never from the client-supplied header.
export function sniffImage(buf) {
  if (!Buffer.isBuffer(buf) || buf.length < 8) return null;
  const hex = buf.subarray(0, 12).toString("hex");
  if (hex.startsWith("89504e470d0a1a0a")) return "image/png";
  if (hex.startsWith("ffd8ff")) return "image/jpeg";
  if (hex.startsWith("52494646") && hex.slice(16, 24) === "57454250") return "image/webp";
  if (hex.startsWith("00000100")) return "image/x-icon";

  const text = buf.toString("utf8");
  if (/^﻿?\s*(<\?xml[^>]*>\s*)?(<!--[\s\S]*?-->\s*)*(<!DOCTYPE svg[^>]*>\s*)?<svg[\s>]/i.test(text)) {
    // Defence in depth: uploads are also served with a sandbox CSP, but refuse active content outright.
    if (/<script|<foreignObject|\bon[a-z]+\s*=|javascript:|<!ENTITY/i.test(text)) return "unsafe-svg";
    return "image/svg+xml";
  }
  return null;
}
