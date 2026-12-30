// Tests of the request handling, with a fake Supabase Auth and a fake model.
import assert from "node:assert/strict";
import { beforeEach, test } from "node:test";

const env: Record<string, string> = {
  SUPABASE_URL: "https://auth.test",
  SUPABASE_ANON_KEY: "anon",
  GEMINI_API_KEY: "secret-key",
};
// deno-lint-ignore no-explicit-any
(globalThis as any).Deno = {
  env: { get: (name: string) => env[name] },
  serve: () => {},
};
const { handle } = await import("../index.ts");

const JPEG = "/9j/4AAQSkZJRg==";
const good = JSON.stringify({
  images: [{ index: 0, quality: "ok", has_sign: true }],
  signs: [{
    id: "s1",
    image_indexes: [0],
    text_raw: "כל השבוע 00:00-24:00 לבעלי תו אזורי 3 בלבד",
    windows: [{
      days: [0, 1, 2, 3, 4, 5, 6],
      start: "00:00",
      end: "24:00",
      restriction: "permit_only",
      permit_zone: "3",
    }],
    payment: "not_mentioned",
    arrow: "none",
    cut_off: "none",
    notes: [],
    legibility: "ok",
    confidence: 0.9,
  }],
  curb: { photographed: false, marking: "none", colors: [] },
  unreadable: [],
});

let userId: string | null;
let answers: (string | number)[];
let sent: string[];
let neverAnswers: number; // how many calls hang until they are stopped

beforeEach(() => {
  userId = crypto.randomUUID();
  answers = [good];
  sent = [];
  neverAnswers = 0;
});

globalThis.fetch = (async (url: unknown, init?: RequestInit) => {
  if (String(url).startsWith("https://auth.test")) {
    return userId === null
      ? new Response("{}", { status: 401 })
      : Response.json({ id: userId, email: "driver@example.com" });
  }
  sent.push(String(init?.body));
  if (neverAnswers-- > 0) {
    const signal = init!.signal!;
    return new Promise((_, reject) => {
      signal.addEventListener("abort", () => reject(signal.reason));
    });
  }
  const answer = answers.shift()!;
  return typeof answer === "number"
    ? new Response("no", { status: answer })
    : Response.json({ choices: [{ message: { content: answer } }] });
}) as typeof fetch;

async function call(body: unknown) {
  const response = await handle(
    new Request("https://x.test/check-sign", {
      method: "POST",
      headers: { Authorization: "Bearer token" },
      body: JSON.stringify(body),
    }),
  );
  return { status: response.status, json: await response.json() };
}

test("a photo is read once, and the permit answer needs no new photo", async () => {
  const first = await call({ images: [JPEG] });
  assert.equal(first.status, 200);
  // The question about the permit, or a holiday on the day the test runs.
  assert.equal(first.json.status, "uncertain");
  const second = await call({
    scan_id: first.json.scan_id,
    permit: { kind: "zone", zone: "3" },
  });
  assert.equal(second.status, 200);
  assert.equal(second.json.permit_input.zone, "3");
  assert.equal(sent.length, 1);
});

test("the model gets no personal details and no permit (NFR-18)", async () => {
  await call({ images: [JPEG], permit: { kind: "zone", zone: "ZONE77" } });
  assert.ok(!sent[0].includes("ZONE77"));
  assert.ok(!sent[0].includes(userId!));
  assert.ok(!sent[0].includes("driver@example.com"));
});

test("without a logged-in driver the call is refused (NFR-17)", async () => {
  userId = null;
  assert.equal((await call({ images: [JPEG] })).status, 401);
  assert.equal(sent.length, 0);
});

test("an invalid output is replaced by the second model's (NFR-19)", async () => {
  answers = ["{broken", good];
  assert.equal((await call({ images: [JPEG] })).status, 200);
  answers = ["{broken", '{"status":"allowed"}', "{broken", good];
  const failed = await call({ images: [JPEG] });
  assert.equal(failed.status, 502);
  assert.deepEqual(failed.json, { error: "invalid_model_output" });
});

test("a contradicting output is read again, and is never trusted", async () => {
  // The hours in the timetable are not the ones in the copied text.
  const turned = good.replace("00:00-24:00", "מ-19:00 עד 07:00");
  answers = [turned, good];
  const second = await call({ images: [JPEG] });
  assert.equal(second.json.required_permit_zone, "3");
  assert.equal(sent.length, 2);
  answers = [turned, 503, turned];
  const doubtful = await call({ images: [JPEG] });
  assert.equal(doubtful.status, 200);
  assert.equal(doubtful.json.missing_information[0].code, "low_confidence");
});

test("when the first model is busy, the second one is asked", async () => {
  answers = [503, good];
  assert.equal((await call({ images: [JPEG] })).status, 200);
  assert.notEqual(JSON.parse(sent[0]).model, JSON.parse(sent[1]).model);
});

test("a slow model: the next one is asked, up to 17 seconds", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const settle = () => new Promise((done) => setImmediate(done));
  const wait = async (ms: number) => {
    await settle();
    t.mock.timers.tick(ms);
    await settle();
  };
  neverAnswers = 1;
  const slow = call({ images: [JPEG] });
  await wait(3_999);
  assert.equal(sent.length, 1);
  await wait(1);
  assert.equal(sent.length, 2);
  assert.equal((await slow).status, 200);

  neverAnswers = 3;
  const stuck = call({ images: [JPEG] });
  for (const ms of [4_000, 4_000, 9_000]) await wait(ms);
  assert.deepEqual((await stuck).json, { error: "model_timeout" });
  assert.equal(sent.length, 5);
});

test("a model error is a technical problem, never an answer", async () => {
  answers = [500, 429, 503];
  const r = await call({ images: [JPEG] });
  assert.equal(r.status, 503);
  assert.equal(r.json.status, undefined);
  assert.equal(sent.length, 3);
});

test("a changed scan_id, or another driver's, is refused", async () => {
  const { json } = await call({ images: [JPEG] });
  const [payload, signature] = json.scan_id.split(".");
  const forged = `${payload.slice(0, -4)}AAAA.${signature}`;
  assert.equal((await call({ scan_id: forged })).status, 410);
  assert.equal((await call({ scan_id: "x" })).status, 410);
  userId = crypto.randomUUID();
  assert.equal((await call({ scan_id: json.scan_id })).status, 410);
});

test("bad requests never reach the model", async () => {
  for (
    const body of [
      {},
      { images: [] },
      { images: [JPEG, JPEG, JPEG, JPEG] },
      { images: ["iVBORw0KGgo="] },
      { images: [JPEG], permit: { kind: "vip" } },
    ]
  ) {
    assert.equal((await call(body)).status, 400);
  }
  assert.equal(
    (await call({ images: ["/9j/" + "A".repeat(2_800_000)] })).status,
    413,
  );
  assert.equal(sent.length, 0);
});

test("a driver has a daily limit", async () => {
  answers = Array(40).fill(good);
  for (let i = 0; i < 30; i++) {
    assert.equal((await call({ images: [JPEG] })).status, 200);
  }
  assert.equal((await call({ images: [JPEG] })).json.error, "daily_limit");
});
