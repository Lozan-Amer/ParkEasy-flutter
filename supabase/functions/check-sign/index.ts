// Feature 7, "אפשר לחנות פה?": the server function `check-sign`.
//
//   app  --photos + permit-->  this function  --photos only-->  vision model
//   app  <------ result -----  rules.ts decides  <---- evidence JSON -----
//
// The model's key is a server secret and never reaches the app (NFR-17).
// Photos live only in memory while a request runs. Nothing is written to the
// database, so a check cannot change reports, the map or the score (FR-34).

import {
  agreesWithItself,
  decide,
  type Evidence,
  isConsistent,
  MAX_IMAGES,
  parseEvidence,
  parsePermit,
} from "./rules.ts";
import { SYSTEM_PROMPT, USER_PROMPT } from "./prompt.ts";

const GATEWAY_URL = Deno.env.get("AI_GATEWAY_URL") ??
  "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions";
/**
 * The next one is asked when the one before is busy, slow or contradicts
 * itself, and the first good answer counts. The free models are often busy for a moment.
 */
const MODELS = [
  "gemini-3.1-flash-lite",
  "gemini-3.5-flash-lite",
  "gemini-3.1-flash-lite",
];
const API_KEY = Deno.env.get("GEMINI_API_KEY") ?? "";

/** The app stops waiting after 20 s (NFR-16), so the server stops earlier. */
const MODEL_BUDGET_MS = 17_000; // for all of the models together
const PATIENCE_MS = 4_000; // then the next model is asked as well
const MAX_BASE64_LENGTH = 2_800_000; // about 2 MB per photo
const EVIDENCE_LIFETIME_MS = 15 * 60_000; // NFR-18
const CHECKS_PER_DAY = 30; // Q-17

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

/** A technical problem (FR-33): never shown to the driver as an answer. */
class Failure extends Error {
  readonly status: number;
  readonly code: string;

  constructor(status: number, code: string) {
    super(code);
    this.status = status;
    this.code = code;
  }
}

function reply(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "Content-Type": "application/json; charset=utf-8" },
  });
}

/** Asks Supabase Auth who is calling. Refuses a call without a real user. */
async function requireUser(request: Request): Promise<string> {
  const authorization = request.headers.get("Authorization") ?? "";
  const response = await fetch(`${Deno.env.get("SUPABASE_URL")}/auth/v1/user`, {
    headers: {
      Authorization: authorization,
      apikey: Deno.env.get("SUPABASE_ANON_KEY") ??
        request.headers.get("apikey") ?? "",
    },
  });
  const user = response.ok ? await response.json() : null;
  if (typeof user?.id !== "string") throw new Failure(401, "not_logged_in");
  return user.id;
}

// A simple daily limit per driver. It is kept in this server's memory, so it
// starts again when the platform restarts the function: it slows down misuse,
// and it is not an exact count.
const usage = new Map<string, { day: string; count: number }>();

function countCheck(userId: string) {
  const day = new Date().toISOString().slice(0, 10);
  const entry = usage.get(userId);
  const count = entry?.day === day ? entry.count + 1 : 1;
  if (count > CHECKS_PER_DAY) throw new Failure(429, "daily_limit");
  usage.set(userId, { day, count });
}

function readImages(value: unknown): string[] {
  if (
    !Array.isArray(value) || value.length < 1 || value.length > MAX_IMAGES
  ) {
    throw new Failure(400, "bad_images");
  }
  for (const image of value) {
    // "/9j/" is how every JPEG file starts in base64.
    if (typeof image !== "string" || !image.startsWith("/9j/")) {
      throw new Failure(400, "bad_images");
    }
    if (image.length > MAX_BASE64_LENGTH) {
      throw new Failure(413, "image_too_large");
    }
  }
  return value as string[];
}

async function callModel(
  model: string,
  images: string[],
  signal: AbortSignal,
): Promise<string> {
  // Only the photos and the fixed instructions are sent: no name, email,
  // user id, location, permit or time (NFR-18).
  const response = await fetch(GATEWAY_URL, {
    method: "POST",
    signal,
    headers: {
      Authorization: `Bearer ${API_KEY}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      model,
      reasoning_effort: "low",
      response_format: { type: "json_object" },
      messages: [
        { role: "system", content: SYSTEM_PROMPT },
        {
          role: "user",
          content: [
            { type: "text", text: USER_PROMPT(images.length) },
            ...images.map((image) => ({
              type: "image_url",
              image_url: { url: `data:image/jpeg;base64,${image}` },
            })),
          ],
        },
      ],
    }),
  });
  if (!response.ok) {
    // The status only: the service's text could repeat the request.
    console.error("model call failed", model, response.status);
    await response.body?.cancel();
    throw new Failure(503, "model_unavailable");
  }
  const answer = await response.json();
  return String(answer?.choices?.[0]?.message?.content ?? "");
}

/** FR-29. After the last model the check is given up (NFR-19). */
function readSigns(images: string[]): Promise<Evidence> {
  if (API_KEY === "") throw new Failure(503, "ai_key_missing");
  return new Promise((resolve, reject) => {
    const stop = new AbortController();
    let started = 0;
    let running = 0;
    let doubtful: Evidence | undefined; // better than no answer at all
    let patience: ReturnType<typeof setTimeout> | undefined;
    const budget = setTimeout(
      () => stop.abort(new DOMException("too slow", "TimeoutError")),
      MODEL_BUDGET_MS,
    );
    const finish = () => {
      clearTimeout(budget);
      clearTimeout(patience);
      stop.abort(); // the slower calls are not needed any more
    };

    const askNext = async () => {
      clearTimeout(patience);
      const model = MODELS[started++];
      running++;
      if (started < MODELS.length) patience = setTimeout(askNext, PATIENCE_MS);
      try {
        const evidence = parseEvidence(
          await callModel(model, images, stop.signal),
          images.length,
        );
        if (evidence === null) throw new Failure(502, "invalid_model_output");
        if (!agreesWithItself(evidence)) {
          doubtful = evidence; // rules.ts answers "uncertain" for it
          throw new Failure(502, "invalid_model_output");
        }
        finish();
        resolve(evidence);
      } catch (error) {
        running--;
        if (started < MODELS.length && !stop.signal.aborted) {
          askNext();
        } else if (running === 0) {
          finish();
          if (doubtful !== undefined) return resolve(doubtful);
          reject(
            error instanceof Failure
              ? error
              : (error as Error)?.name === "TimeoutError"
              ? new Failure(504, "model_timeout")
              : new Failure(503, "model_unavailable"),
          );
        }
      }
    };
    askNext();
  });
}

// ---- scan_id ----------------------------------------------------------
// After an answer about the permit, the same evidence is judged again
// without a new photo. Instead of storing the evidence on the server, it is
// signed and handed to the app as the scan_id. The signature means that it
// cannot be changed, and it works for 15 minutes and for the same driver.

const encoder = new TextEncoder();
const toBase64Url = (bytes: Uint8Array) =>
  btoa(Array.from(bytes, (b) => String.fromCharCode(b)).join(""))
    .replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
const fromBase64Url = (value: string) =>
  Uint8Array.from(
    atob(value.replaceAll("-", "+").replaceAll("_", "/")),
    (c) => c.charCodeAt(0),
  );

const signingKey = () =>
  crypto.subtle.importKey(
    "raw",
    encoder.encode(`parkeasy-scan:${API_KEY}`),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign", "verify"],
  );

async function createScanId(evidence: Evidence, userId: string) {
  const payload = encoder.encode(JSON.stringify({
    evidence,
    userId,
    expires: Date.now() + EVIDENCE_LIFETIME_MS,
  }));
  const signature = await crypto.subtle.sign(
    "HMAC",
    await signingKey(),
    payload,
  );
  return `${toBase64Url(payload)}.${toBase64Url(new Uint8Array(signature))}`;
}

async function readScanId(scanId: unknown, userId: string): Promise<Evidence> {
  if (API_KEY === "") throw new Failure(503, "ai_key_missing");
  try {
    const [payload, signature] = String(scanId).split(".").map(fromBase64Url);
    const valid = await crypto.subtle.verify(
      "HMAC",
      await signingKey(),
      signature,
      payload,
    );
    if (valid) {
      const data = JSON.parse(new TextDecoder().decode(payload));
      if (data.userId === userId && data.expires > Date.now()) {
        return data.evidence;
      }
    }
  } catch (_) {
    // Not one of our ids: refused below, like an expired one.
  }
  throw new Failure(410, "scan_expired");
}

// ---- the request ------------------------------------------------------

export async function handle(request: Request): Promise<Response> {
  if (request.method === "OPTIONS") {
    return new Response(null, { headers: CORS });
  }
  try {
    if (request.method !== "POST") throw new Failure(405, "post_only");
    const userId = await requireUser(request);
    const body = await request.json().catch(() => null);
    const permit = parsePermit(body?.permit);
    if (permit === null) throw new Failure(400, "bad_permit");

    let evidence: Evidence;
    let scanId: string;
    if (body?.scan_id !== undefined) {
      evidence = await readScanId(body.scan_id, userId);
      scanId = body.scan_id;
    } else {
      const images = readImages(body?.images);
      countCheck(userId);
      evidence = await readSigns(images);
      scanId = await createScanId(evidence, userId);
    }

    // The server's clock, never the photo's time or the phone's clock.
    const result = decide(evidence, permit, new Date(), scanId);
    if (!isConsistent(result)) throw new Failure(500, "inconsistent_result");
    return reply(200, result);
  } catch (error) {
    if (error instanceof Failure) {
      return reply(error.status, { error: error.code });
    }
    console.error("check-sign failed", (error as Error)?.name);
    return reply(500, { error: "server_error" });
  }
}

Deno.serve(handle);
