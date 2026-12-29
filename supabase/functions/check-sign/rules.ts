// Feature 7, "אפשר לחנות פה?" (FR-29, FR-30, FR-32): the pure part of the
// server function. No network and no secrets, so every rule is unit-tested.
//
// The vision model only DESCRIBES the sign (Evidence). This file checks that
// description and DECIDES, by the fixed rules of PRD section 8.3. The model
// never decides, and anything unclear becomes "uncertain", never "allowed".

export const SCHEMA_VERSION = "1.0";
export const MAX_IMAGES = 3; // the first photo and up to 2 more (Q-17)
export const MIN_CONFIDENCE = 0.7; // can only lower an answer (condition 7)

// ------------------------------------------------------------------ types

export type Restriction =
  | "permit_only"
  | "no_parking"
  | "paid"
  | "other"
  | "unknown";

export interface SignEvidence {
  id: string;
  image_indexes: number[];
  text_raw: string | null;
  days: number[] | null; // 0 = Sunday ... 6 = Saturday
  time_ranges: { start: string; end: string }[];
  restriction: Restriction;
  permit_zone: string | null;
  payment: "required" | "not_required" | "not_mentioned" | "unreadable";
  arrow: "none" | "left" | "right" | "both" | "unclear";
  cut_off: "none" | "top" | "other";
  extra_text: string | null;
  legibility: "ok" | "partial" | "unreadable";
  confidence: number;
}

export interface Evidence {
  images: {
    index: number;
    quality: "ok" | "blurry" | "dark" | "glare";
    has_sign: boolean;
  }[];
  signs: SignEvidence[];
  curb: {
    photographed: boolean;
    marking: "none" | "colored" | "unclear";
    colors: string[];
  };
  unreadable: string[];
}

/** The driver's answer about a zone permit (FR-28). */
export type Permit =
  | { kind: "not_specified" }
  | { kind: "none" }
  | { kind: "zone"; zone: string };

export type Action = "retake" | "add_photo" | "answer_permit" | "none";

export interface Missing {
  code: string;
  message_he: string;
  action: Action;
}

export interface SignResult {
  schema_version: string;
  scan_id: string;
  evaluated_at_local: string;
  permit_input: Permit;
  status: "allowed" | "prohibited" | "uncertain";
  allowed_until_local: string | null;
  payment_required: boolean | null;
  required_permit_zone: string | null;
  matched_restrictions: {
    pattern: "P-1" | "P-2" | "P-3";
    sign_id: string;
    image_indexes: number[];
    days: number[];
    start: string;
    end: string;
    applies_now: boolean;
  }[];
  observed_evidence: {
    kind: "sign_text" | "arrow" | "curb_marking";
    image_indexes: number[];
    text: string | null;
    colors: string[];
    legibility: string;
    confidence: number | null;
  }[];
  missing_information: Missing[];
  explanation_he: string;
}

// ------------------------------------------------- schema check (NFR-19)

class SchemaError extends Error {}

function record(value: unknown, keys: string[], where: string) {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    throw new SchemaError(`${where}: not an object`);
  }
  const found = Object.keys(value);
  for (const key of keys) {
    if (!found.includes(key)) throw new SchemaError(`${where}: no ${key}`);
  }
  for (const key of found) {
    if (!keys.includes(key)) throw new SchemaError(`${where}: extra ${key}`);
  }
  return value as Record<string, unknown>;
}

function list(value: unknown, where: string, max: number): unknown[] {
  if (!Array.isArray(value) || value.length > max) {
    throw new SchemaError(`${where}: not a list of up to ${max}`);
  }
  return value;
}

function oneOf<T extends string>(value: unknown, all: T[], where: string): T {
  if (!all.includes(value as T)) throw new SchemaError(`${where}: bad value`);
  return value as T;
}

function text(value: unknown, where: string): string {
  if (typeof value !== "string" || value.length > 1000) {
    throw new SchemaError(`${where}: not a short text`);
  }
  return value;
}

function textOrNull(value: unknown, where: string): string | null {
  if (value === null) return null;
  const trimmed = text(value, where).trim();
  return trimmed === "" ? null : trimmed;
}

function bool(value: unknown, where: string): boolean {
  if (typeof value !== "boolean") throw new SchemaError(`${where}: not bool`);
  return value;
}

function int(value: unknown, min: number, max: number, where: string): number {
  if (!Number.isInteger(value) || (value as number) < min ||
    (value as number) > max) {
    throw new SchemaError(`${where}: not a whole number ${min}-${max}`);
  }
  return value as number;
}

/**
 * Checks the model's output field by field. Unknown fields are refused, so
 * an answer that contains, for example, `status` fails here.
 * Returns null when the output cannot be used.
 */
export function parseEvidence(
  raw: string,
  imageCount: number,
): Evidence | null {
  try {
    const cleaned = raw.trim().replace(/^```(?:json)?\s*|\s*```$/g, "");
    const root = record(
      JSON.parse(cleaned),
      ["images", "signs", "curb", "unreadable"],
      "root",
    );
    const imageIndex = (v: unknown, where: string) =>
      int(v, 0, imageCount - 1, where);

    const images = list(root.images, "images", MAX_IMAGES).map((item) => {
      const image = record(item, ["index", "quality", "has_sign"], "image");
      return {
        index: imageIndex(image.index, "image.index"),
        quality: oneOf(
          image.quality,
          ["ok", "blurry", "dark", "glare"],
          "image.quality",
        ),
        has_sign: bool(image.has_sign, "image.has_sign"),
      };
    });
    if (new Set(images.map((i) => i.index)).size !== imageCount) {
      throw new SchemaError("images: one item per photo is required");
    }

    const signs = list(root.signs, "signs", 8).map((item): SignEvidence => {
      const s = record(item, [
        "id",
        "image_indexes",
        "text_raw",
        "days",
        "time_ranges",
        "restriction",
        "permit_zone",
        "payment",
        "arrow",
        "cut_off",
        "extra_text",
        "legibility",
        "confidence",
      ], "sign");
      const indexes = list(s.image_indexes, "sign.image_indexes", MAX_IMAGES)
        .map((v) => imageIndex(v, "sign.image_index"));
      if (indexes.length === 0) throw new SchemaError("sign: no source image");
      if (
        typeof s.confidence !== "number" || !(s.confidence >= 0) ||
        s.confidence > 1
      ) {
        throw new SchemaError("sign.confidence: not 0-1");
      }
      return {
        id: text(s.id, "sign.id"),
        image_indexes: indexes,
        text_raw: textOrNull(s.text_raw, "sign.text_raw"),
        days: s.days === null
          ? null
          : [
            ...new Set(
              list(s.days, "sign.days", 7).map((d) => int(d, 0, 6, "day")),
            ),
          ].sort(),
        time_ranges: list(s.time_ranges, "sign.time_ranges", 8).map((r) => {
          const range = record(r, ["start", "end"], "time_range");
          const start = text(range.start, "start");
          const end = text(range.end, "end");
          const valid = /^([01]\d|2[0-3]):[0-5]\d$/;
          if (!valid.test(start) || !(valid.test(end) || end === "24:00")) {
            throw new SchemaError("time_range: not HH:MM");
          }
          return { start, end };
        }),
        restriction: oneOf(
          s.restriction,
          ["permit_only", "no_parking", "paid", "other", "unknown"],
          "sign.restriction",
        ),
        permit_zone: textOrNull(s.permit_zone, "sign.permit_zone"),
        payment: oneOf(
          s.payment,
          ["required", "not_required", "not_mentioned", "unreadable"],
          "sign.payment",
        ),
        arrow: oneOf(
          s.arrow,
          ["none", "left", "right", "both", "unclear"],
          "sign.arrow",
        ),
        cut_off: oneOf(s.cut_off, ["none", "top", "other"], "sign.cut_off"),
        extra_text: textOrNull(s.extra_text, "sign.extra_text"),
        legibility: oneOf(
          s.legibility,
          ["ok", "partial", "unreadable"],
          "sign.legibility",
        ),
        confidence: s.confidence,
      };
    });

    const c = record(root.curb, ["photographed", "marking", "colors"], "curb");
    return {
      images,
      signs,
      curb: {
        photographed: bool(c.photographed, "curb.photographed"),
        marking: oneOf(
          c.marking,
          ["none", "colored", "unclear"],
          "curb.marking",
        ),
        colors: list(c.colors, "curb.colors", 6).map((v) => text(v, "color")),
      },
      unreadable: list(root.unreadable, "unreadable", 20)
        .map((v) => text(v, "unreadable")),
    };
  } catch (_) {
    return null; // broken JSON or a schema error: a technical problem
  }
}

/** Reads the driver's permit answer from the request; null = not valid. */
export function parsePermit(value: unknown): Permit | null {
  if (value === undefined || value === null) return { kind: "not_specified" };
  if (typeof value !== "object") return null;
  const { kind, zone } = value as { kind?: unknown; zone?: unknown };
  if (kind === "not_specified" || kind === "none") return { kind };
  if (kind !== "zone" || typeof zone !== "string") return null;
  const clean = zone.trim();
  return clean.length > 0 && clean.length <= 30
    ? { kind: "zone", zone: clean }
    : null;
}

// ------------------------------------------------------ time in Israel

/**
 * Holidays and holiday eves, from the Hebrew calendar. On these dates it is
 * not known whether a sign applies (condition 5, Q-15). A date outside
 * COVERED_FROM..COVERED_TO is also treated as unknown, so the list must be
 * extended before it ends.
 */
export const COVERED_FROM = "2026-12-01";
export const COVERED_TO = "2027-12-31";
export const HOLIDAYS = new Set([
  "2027-04-21", // Passover eve
  "2027-04-22", // Passover
  "2027-04-27", // eve of the seventh day of Passover
  "2027-04-28", // seventh day of Passover
  "2027-05-11", // Memorial Day, eve of Independence Day
  "2027-05-12", // Independence Day
  "2027-06-10", // Shavuot eve
  "2027-06-11", // Shavuot
  "2027-10-01", // Rosh Hashanah eve
  "2027-10-02", // Rosh Hashanah
  "2027-10-03", // Rosh Hashanah, second day
  "2027-10-10", // Yom Kippur eve
  "2027-10-11", // Yom Kippur
  "2027-10-15", // Sukkot eve
  "2027-10-16", // Sukkot
  "2027-10-22", // Hoshana Rabbah, eve of Simchat Torah
  "2027-10-23", // Simchat Torah
]);

export interface LocalTime {
  date: string; // YYYY-MM-DD
  weekday: number; // 0 = Sunday
  time: string; // HH:MM
}

/** The date, weekday and hour in Israel, summer time included. */
export function israelTime(now: Date): LocalTime {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat("en-CA", {
      timeZone: "Asia/Jerusalem",
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
      hour: "2-digit",
      minute: "2-digit",
      hourCycle: "h23",
    }).formatToParts(now).map((p) => [p.type, p.value]),
  );
  const date = `${parts.year}-${parts.month}-${parts.day}`;
  return {
    date,
    weekday: new Date(`${date}T00:00:00Z`).getUTCDay(),
    time: `${parts.hour}:${parts.minute}`,
  };
}

/** ISO 8601 with Israel's offset, e.g. 2026-11-24T19:00:00+02:00. */
export function israelIso(date: string, time: string): string {
  // The offset is found by asking what Israel's clock shows at each guess.
  for (const hours of [2, 3]) {
    const iso = `${date}T${time}:00+0${hours}:00`;
    const back = israelTime(new Date(iso));
    if (back.date === date && back.time === time) return iso;
  }
  return `${date}T${time}:00+02:00`;
}

// --------------------------------------------------------- the decision

const DAY_LETTERS = ["א׳", "ב׳", "ג׳", "ד׳", "ה׳", "ו׳", "שבת"];

/** "א׳–ה׳" for a run of days, otherwise "א׳, ג׳". */
export function daysText(days: number[]): string {
  const run = days.length > 2 &&
    days.every((d, i) => i === 0 || d === days[i - 1] + 1);
  return run
    ? `${DAY_LETTERS[days[0]]}–${DAY_LETTERS[days[days.length - 1]]}`
    : days.map((d) => DAY_LETTERS[d]).join(", ");
}

/** "אזור 3", " 3 " and "3" are the same zone. */
export function normalizeZone(zone: string): string {
  return zone.replace(/אזור|zone/gi, "").replace(/[\s"'׳״.:]/g, "")
    .toLowerCase();
}

/** Words that change a sign's meaning and that the rules do not handle. */
const UNSUPPORTED_WORDS =
  /התעלם|פריקה|טעינה|נכה|נכים|חוץ|פרט ל|למעט|אוטובוס|מונית|מוניות|חירום/;

/**
 * True when the numbers the model returned really appear in the text it
 * copied. Catches a time or a zone that the model invented.
 */
function matchesRawText(sign: SignEvidence): boolean {
  const raw = sign.text_raw;
  if (raw === null) return false;
  const numbers = (raw.match(/\d+/g) ?? []).map(Number);
  for (const { start, end } of sign.time_ranges) {
    for (const time of [start, end]) {
      const hour = Number(time.slice(0, 2));
      const midnight = hour === 0 || hour === 24;
      if (
        !numbers.includes(hour) &&
        !(midnight && (numbers.includes(0) || numbers.includes(24)))
      ) return false;
    }
  }
  return sign.permit_zone === null ||
    normalizeZone(raw).includes(normalizeZone(sign.permit_zone));
}

/** The conditions of section 8.3 that do not depend on the time. */
function findProblem(e: Evidence): Missing | null {
  const missing = (code: string, message_he: string, action: Action) => ({
    code,
    message_he,
    action,
  });

  // 1 · exactly one sign, readable and whole.
  if (e.signs.length === 0) {
    return e.images.some((i) => i.has_sign || i.quality !== "ok")
      ? missing(
        "image_unreadable",
        "התמונה לא חדה. צלמו שוב מקרוב.",
        "retake",
      )
      : missing(
        "no_sign_found",
        "לא זיהינו שלט. צלמו את השלט הקרוב למקום החניה.",
        "retake",
      );
  }
  if (e.signs.length > 1) {
    return missing(
      "conflicting_sources",
      "נקלט יותר משלט אחד. השלטים נראים סותרים, והמערכת לא מכריעה ביניהם.",
      "none",
    );
  }
  const sign = e.signs[0];
  if (sign.legibility === "unreadable" && sign.cut_off === "none") {
    return missing(
      "image_unreadable",
      "התמונה לא חדה. צלמו שוב מקרוב.",
      "retake",
    );
  }

  // 3 · an arrow, 4 · a painted curb: no photo can settle these.
  if (sign.arrow !== "none") {
    return missing(
      "arrow_scope_unknown",
      "לא ניתן לקבוע אם החץ חל על המקום שבו אתם עומדים.",
      "none",
    );
  }
  if (e.curb.marking !== "none") {
    return missing(
      "curb_marking",
      "המערכת לא מכריעה בין השלט לבין הסימון על אבן השפה.",
      "none",
    );
  }

  if (sign.cut_off === "top") {
    return missing("sign_cut_off", "צלמו גם את השלט שמעל.", "add_photo");
  }
  if (sign.cut_off === "other") {
    return missing(
      "sign_cut_off",
      "חלק מהשלט חתוך. צלמו את השלט כולו.",
      "add_photo",
    );
  }
  // 2 · only the patterns P-1 to P-3, with no other text on the sign.
  // Checked before legibility, since another photo would not help.
  if (
    sign.restriction === "other" || sign.extra_text !== null ||
    UNSUPPORTED_WORDS.test(sign.text_raw ?? "") ||
    sign.time_ranges.length > 1
  ) {
    return missing(
      "unsupported_sign",
      "השלט כולל טקסט או הגבלה שהמערכת לא מפרשת.",
      "none",
    );
  }
  if (sign.payment === "unreadable") {
    return missing(
      "payment_unreadable",
      "שורת התשלום בשלט לא קריאה. צלמו שוב מקרוב.",
      "retake",
    );
  }
  if (sign.legibility !== "ok" || e.unreadable.length > 0) {
    return missing(
      "image_unreadable",
      "התמונה לא חדה. צלמו שוב מקרוב.",
      "retake",
    );
  }
  if (sign.restriction === "unknown") {
    return missing(
      "unsupported_sign",
      "השלט כולל טקסט או הגבלה שהמערכת לא מפרשת.",
      "none",
    );
  }
  if (!sign.days?.length || sign.time_ranges.length === 0) {
    return missing(
      "schedule_unreadable",
      "הימים או השעות בשלט לא נקלטו. צלמו שוב מקרוב.",
      "retake",
    );
  }
  if (sign.restriction === "permit_only" && sign.permit_zone === null) {
    return missing(
      "permit_zone_unreadable",
      "אזור התו בשלט לא נקלט. צלמו שוב מקרוב.",
      "retake",
    );
  }
  // A paid sign that does not say so, or a zone on another kind of sign,
  // contradicts itself.
  if (
    (sign.restriction === "paid" && sign.payment !== "required") ||
    (sign.restriction !== "permit_only" && sign.permit_zone !== null)
  ) {
    return missing(
      "unsupported_sign",
      "השלט כולל טקסט או הגבלה שהמערכת לא מפרשת.",
      "none",
    );
  }
  const { start, end } = sign.time_ranges[0];
  if (end <= start) {
    return missing(
      "overnight_window",
      "השלט מתייחס לשעות שעוברות את חצות, והמערכת עוד לא תומכת בזה.",
      "none",
    );
  }
  // 7 · a low score only lowers the answer.
  if (sign.confidence < MIN_CONFIDENCE || !matchesRawText(sign)) {
    return missing(
      "low_confidence",
      "השלט לא נקרא בביטחון מספיק. צלמו שוב מקרוב.",
      "retake",
    );
  }
  return null;
}

/**
 * Decides by PRD section 8.3. "allowed" and "prohibited" are returned only
 * when every condition holds; otherwise "uncertain" with what is missing.
 */
export function decide(
  evidence: Evidence,
  permit: Permit,
  now: Date,
  scanId: string,
): SignResult {
  const local = israelTime(now);
  const sign = evidence.signs.length === 1 ? evidence.signs[0] : null;

  const result: SignResult = {
    schema_version: SCHEMA_VERSION,
    scan_id: scanId,
    evaluated_at_local: israelIso(local.date, local.time),
    permit_input: permit,
    status: "uncertain",
    allowed_until_local: null,
    payment_required: sign?.payment === "required"
      ? true
      : sign?.payment === "not_required"
      ? false
      : null,
    required_permit_zone: sign?.permit_zone ?? null,
    matched_restrictions: [],
    observed_evidence: observed(evidence),
    missing_information: [],
    explanation_he: "",
  };

  const uncertain = (missing: Missing): SignResult => {
    // No more photos after the third one: only an explanation (Q-17).
    const photoWanted = missing.action === "retake" ||
      missing.action === "add_photo";
    const spent = photoWanted && evidence.images.length >= MAX_IMAGES;
    result.missing_information = [
      spent ? { ...missing, action: "none" } : missing,
    ];
    result.explanation_he = spent
      ? `${missing.message_he} כבר צולמו ${MAX_IMAGES} תמונות, ` +
        "ולכן צריך להתחיל בדיקה חדשה."
      : missing.message_he;
    return result;
  };

  const problem = findProblem(evidence);
  if (problem !== null || sign === null) return uncertain(problem!);

  const days = sign.days!;
  const { start, end } = sign.time_ranges[0];
  // The start minute is inside the window, the end minute is outside.
  const dayMatches = days.includes(local.weekday);
  const applies = dayMatches && local.time >= start && local.time < end;
  result.matched_restrictions = [{
    pattern: sign.restriction === "permit_only"
      ? "P-1"
      : sign.restriction === "no_parking"
      ? "P-2"
      : "P-3",
    sign_id: sign.id,
    image_indexes: sign.image_indexes,
    days,
    start,
    end,
    applies_now: applies,
  }];

  // 5 · holidays, and dates the list does not cover.
  if (
    HOLIDAYS.has(local.date) || local.date < COVERED_FROM ||
    local.date > COVERED_TO
  ) {
    return uncertain({
      code: "holiday_unknown",
      message_he: "לא ידוע אם השלט חל ביום הזה, כי זה חג או ערב חג, " +
        "או תאריך שרשימת המועדים לא מכסה.",
      action: "none",
    });
  }
  if (!applies) {
    return uncertain({
      code: "outside_window",
      message_he: !dayMatches
        ? `השלט מתייחס לימים ${daysText(days)} בלבד.`
        : local.time < start
        ? `ההגבלה שבשלט מתחילה ב־${start}, והשלט לא אומר מה חל לפני כן.`
        : `ההגבלה שבשלט חלה עד ${end}, והשלט לא אומר מה חל אחרי השעה הזו.`,
      action: "none",
    });
  }

  if (sign.restriction === "no_parking") {
    result.status = "prohibited";
    result.explanation_he = `לפי השלט, אסור לחנות כאן עד ${end}.`;
  } else if (sign.restriction === "paid") {
    result.status = "allowed";
    result.explanation_he = "לפי השלט, מותר לחנות כאן עכשיו בתשלום. " +
      "השלט לא אומר כמה זמן מותר לחנות.";
  } else {
    const zone = sign.permit_zone!;
    // 6 · the permit is never assumed.
    if (permit.kind === "not_specified") {
      return uncertain({
        code: "permit_zone_unknown",
        message_he: `האם יש לך תו לאזור ${zone}?`,
        action: "answer_permit",
      });
    }
    if (
      permit.kind === "zone" &&
      normalizeZone(permit.zone) === normalizeZone(zone)
    ) {
      result.status = "allowed";
      result.allowed_until_local = israelIso(local.date, end);
      result.explanation_he =
        `בשעה זו החניה מיועדת לבעלי תו לאזור ${zone}, ויש לך תו מתאים. ` +
        `השלט לא אומר מה חל אחרי ${end}.`;
    } else {
      result.status = "prohibited";
      result.explanation_he =
        `בשעה זו השלט מתיר חניה רק לבעלי תו לאזור ${zone}.`;
    }
  }
  return result;
}

function observed(e: Evidence): SignResult["observed_evidence"] {
  const items: SignResult["observed_evidence"] = [];
  for (const sign of e.signs) {
    const texts = [sign.text_raw];
    if (sign.extra_text && !sign.text_raw?.includes(sign.extra_text)) {
      texts.push(sign.extra_text);
    }
    const base = {
      image_indexes: sign.image_indexes,
      colors: [],
      legibility: sign.legibility,
      confidence: sign.confidence,
    };
    items.push({
      ...base,
      kind: "sign_text",
      text: texts.filter((t) => t !== null).join("\n") || null,
    });
    if (sign.arrow !== "none") {
      items.push({ ...base, kind: "arrow", text: null });
    }
  }
  if (e.curb.marking !== "none") {
    items.push({
      kind: "curb_marking",
      image_indexes: [],
      text: null,
      colors: e.curb.colors,
      legibility: e.curb.marking === "unclear" ? "partial" : "ok",
      confidence: null,
    });
  }
  return items;
}

/** A last check of the answer itself, before it is sent (section 11). */
export function isConsistent(r: SignResult): boolean {
  if (r.explanation_he === "") return false;
  if (r.allowed_until_local !== null && r.status !== "allowed") return false;
  if (r.status === "uncertain") return r.missing_information.length > 0;
  return r.missing_information.length === 0 &&
    r.matched_restrictions.length === 1 &&
    r.matched_restrictions[0].applies_now;
}
