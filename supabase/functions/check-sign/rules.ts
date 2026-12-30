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
  | "by_permit"
  | "other"
  | "unknown";

/** The rule in one cell of a table, from the best for the driver down. */
export type CellRule = "free" | "paid" | "no_parking" | "unknown";
const BEST_FIRST: CellRule[] = ["free", "paid", "no_parking"];

/** One line of the sign's timetable. A sign can have several. */
export interface SignWindow {
  days: number[]; // 0 = Sunday ... 6 = Saturday
  start: string;
  end: string; // earlier than the start when it ends the next morning
  restriction: Restriction;
  permit_zone: string | null;
  /** A row of a table with columns: this zone, another zone, no permit. */
  by_permit: { zone: CellRule; other: CellRule; none: CellRule } | null;
}

/** Text that is not part of the timetable. "other" stops the decision. */
export interface SignNote {
  kind: "resident_benefit" | "time_limit" | "info" | "other";
  text: string;
}

export interface SignEvidence {
  id: string;
  image_indexes: number[];
  text_raw: string | null;
  windows: SignWindow[];
  payment: "required" | "not_required" | "not_mentioned" | "unreadable";
  arrow: "none" | "left" | "right" | "both" | "unclear";
  cut_off: "none" | "top" | "other";
  notes: SignNote[];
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
        "windows",
        "payment",
        "arrow",
        "cut_off",
        "notes",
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
        windows: list(s.windows, "sign.windows", 12).map((item) => {
          const w = record(
            { by_permit: null, ...(item as object) },
            ["days", "start", "end", "restriction", "permit_zone", "by_permit"],
            "window",
          );
          const cells = w.by_permit === null
            ? null
            : record(w.by_permit, ["zone", "other", "none"], "by_permit");
          const cell = (value: unknown) =>
            oneOf(value, [...BEST_FIRST, "unknown"], "by_permit");
          const start = text(w.start, "start");
          const end = text(w.end, "end");
          const valid = /^([01]\d|2[0-3]):[0-5]\d$/;
          if (!valid.test(start) || !(valid.test(end) || end === "24:00")) {
            throw new SchemaError("window: not HH:MM");
          }
          const days = list(w.days, "days", 7).map((d) => int(d, 0, 6, "day"));
          return {
            days: [...new Set(days)].sort(),
            start,
            end,
            restriction: oneOf(
              w.restriction,
              [
                "permit_only",
                "no_parking",
                "paid",
                "by_permit",
                "other",
                "unknown",
              ],
              "restriction",
            ),
            permit_zone: textOrNull(w.permit_zone, "permit_zone"),
            by_permit: cells && {
              zone: cell(cells.zone),
              other: cell(cells.other),
              none: cell(cells.none),
            },
          };
        }),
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
        notes: list(s.notes, "sign.notes", 12).map((item) => {
          const note = record(item, ["kind", "text"], "note");
          return {
            kind: oneOf(
              note.kind,
              ["resident_benefit", "time_limit", "info", "other"],
              "note.kind",
            ),
            text: text(note.text, "note.text"),
          };
        }),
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
const FORBIDDEN_WORDS = /אסור|אין חני|אין לחנות|אין עציר|אין לעצור/;
const HOLDER_WORDS = /תושב|בעלי תו|תו חני|תו אזור/;
/** Only names of days. On holidays and their eves the answer is unknown. */
const DAY_NAMES = /^(?:[\s,.:'׳״"–-]|ב?ימים|ב?יום|ו?ב?ערבי? חג(?:ים)?|ו)*$/;
const FREE_WORDS = /חינם|פטור|ללא תשלום|הנחה/;

/** False when a note that the model called harmless may be a restriction. */
function isHarmless(note: SignNote, windows: SignWindow[]): boolean {
  if (DAY_NAMES.test(note.text)) return true;
  if (note.kind === "other" || FORBIDDEN_WORDS.test(note.text)) return false;
  // "Free for residents" is a benefit. "Residents only" is a restriction,
  // which is harmless only when the whole timetable already says so.
  if (note.kind === "resident_benefit" || HOLDER_WORDS.test(note.text)) {
    return FREE_WORDS.test(note.text) ||
      windows.every((w) => w.permit_zone !== null);
  }
  return note.kind === "time_limit" || !note.text.includes("בלבד");
}

/**
 * Whether the rows of a permit table make sense. The zone's own permit is
 * never worse than another one, which is never worse than none, so columns
 * that the model mixed up are noticed. So is an "אסור" that it lost.
 */
function isGoodTable(sign: SignEvidence): boolean {
  const rows = sign.windows.filter((w) => w.restriction === "by_permit");
  if (rows.length === 0) return true;
  let forbiddenCells = 0;
  let forbiddenRows = 0;
  for (const { by_permit } of rows) {
    if (by_permit === null) return false;
    const cells = [by_permit.zone, by_permit.other, by_permit.none];
    const ranks = cells.map((cell) => BEST_FIRST.indexOf(cell));
    if (ranks[0] < 0 || ranks[0] > ranks[1] || ranks[1] > ranks[2]) {
      return false;
    }
    if (cells.includes("paid") && sign.payment !== "required") return false;
    const forbidden = cells.filter((cell) => cell === "no_parking").length;
    forbiddenCells += forbidden;
    if (forbidden > 0) forbiddenRows++;
  }
  // One "אסור" can be written across several cells of its row.
  const written = (sign.text_raw?.match(/אסור|אין חני/g) ?? []).length;
  return written >= forbiddenRows && written <= forbiddenCells;
}

const toMinutes = (time: string) =>
  Number(time.slice(0, 2)) * 60 + Number(time.slice(3));

/** "8.00" and "8:00" are 08:00. */
const clock = (time: string) => time.replace(".", ":").padStart(5, "0");

/**
 * Compares the timetable with the text that the model copied. Catches a time
 * or a zone that it invented, and a line of the sign that it left out.
 */
function matchesRawText(sign: SignEvidence): boolean {
  const raw = sign.text_raw;
  if (raw === null) return false;
  const numbers = (raw.match(/\d+/g) ?? []).map(Number);
  const used = new Set<number>();
  for (const { start, end, permit_zone } of sign.windows) {
    for (const time of [start, end]) {
      used.add(toMinutes(time) % 1440);
      const hour = Number(time.slice(0, 2));
      const midnight = hour === 0 || hour === 24;
      if (
        !numbers.includes(hour) &&
        !(midnight && (numbers.includes(0) || numbers.includes(24)))
      ) return false;
    }
    if (
      permit_zone !== null &&
      !normalizeZone(raw).includes(normalizeZone(permit_zone))
    ) return false;
  }
  // "17:00 עד 08:00" has a clear order. The model sometimes turns it around.
  const ranges = [
    ...raw.matchAll(/(\d{1,2}[:.]\d\d)\s*ו?עד\s*(\d{1,2}[:.]\d\d)/g),
  ].map(([, from, to]) => `${clock(from)}-${clock(to)}`);
  for (const range of ranges) {
    const read = sign.windows.filter((w) => `${w.start}-${w.end}` === range);
    if (read.length < ranges.filter((r) => r === range).length) return false;
  }
  const written: string[] = raw.match(/\b\d{1,2}[:.][0-5]\d\b/g) ?? [];
  // Whole hours without minutes, such as 17-19.
  for (
    const [, from, to] of raw.matchAll(
      /(?<![\d:.])(\d{1,2})\s*[-–]\s*(\d{1,2})(?![\d:.])/g,
    )
  ) written.push(`${from}:00`, `${to}:00`);
  return written.every((time) =>
    used.has(toMinutes(clock(time)) % 1440)
  );
}

/** False when the model's own description of a sign contradicts itself. */
export function agreesWithItself(e: Evidence): boolean {
  return e.signs.every((sign) =>
    sign.windows.length === 0 || (matchesRawText(sign) && isGoodTable(sign))
  );
}

/**
 * What a painted curb says, or null when it does not contradict the sign.
 * The colors are the Ministry of Transport's: marking 817 (blue and white)
 * is regulated parking by the sign, 816 (black and white) only makes the
 * curb visible, 818 is red and white, and 511 is red and yellow.
 */
function curbMeaning({ marking, colors }: Evidence["curb"]): string | null {
  const only = (...allowed: string[]) =>
    colors.length > 0 && colors.every((c) => allowed.includes(c.toLowerCase()));
  const has = (color: string) =>
    colors.some((c) => c.toLowerCase() === color);
  if (marking === "none") return null;
  if (marking === "colored") {
    if (only("blue", "white") && has("blue")) return null;
    if (only("black", "white") && has("black")) return null;
    if (only("red", "white") && has("red")) {
      return "אבן שפה אדומה־לבנה מסמנת שאסור לעצור ולחנות לידה. " +
        "המערכת לא מכריעה בינה לבין השלט.";
    }
    if (only("red", "yellow") && has("yellow")) {
      return "אבן שפה אדומה־צהובה מסמנת מקום שמיועד רק לכלי רכב מסוימים. " +
        "המערכת לא מכריעה בינה לבין השלט.";
    }
  }
  return "המערכת לא מכריעה בין השלט לבין הסימון על אבן השפה.";
}

/**
 * Whether a line of the timetable applies now. A line such as 19:00-07:00
 * ends the next morning. After midnight, "days" can mean the evening before
 * or this day: when the two readings differ the answer is "unclear".
 */
function applies(w: SignWindow, now: LocalTime): "yes" | "no" | "unclear" {
  const today = w.days.includes(now.weekday);
  if (w.end > w.start) {
    return today && now.time >= w.start && now.time < w.end ? "yes" : "no";
  }
  if (now.time >= w.start) return today ? "yes" : "no";
  if (now.time >= w.end) return "no";
  const yesterday = w.days.includes((now.weekday + 6) % 7);
  return today === yesterday ? (today ? "yes" : "no") : "unclear";
}

/** The date before or after a date, as YYYY-MM-DD. */
function shiftDate(date: string, days: number): string {
  const d = new Date(`${date}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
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
  const curb = curbMeaning(e.curb);
  if (curb !== null) return missing("curb_marking", curb, "none");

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
    sign.windows.some((w) => w.restriction === "other") ||
    !sign.notes.every((note) => isHarmless(note, sign.windows)) ||
    UNSUPPORTED_WORDS.test(sign.text_raw ?? "") ||
    // The text forbids parking, or keeps it for permit holders, but the
    // timetable does not say when.
    (FORBIDDEN_WORDS.test(sign.text_raw ?? "") &&
      !sign.windows.some((w) =>
        w.restriction === "no_parking" || w.by_permit !== null
      )) ||
    (HOLDER_WORDS.test(sign.text_raw ?? "") &&
      !FREE_WORDS.test(sign.text_raw ?? "") &&
      !sign.windows.some((w) =>
        w.permit_zone !== null || w.restriction === "permit_only" ||
        w.restriction === "unknown"
      ))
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
  if (sign.windows.some((w) => w.restriction === "unknown")) {
    return missing(
      "unsupported_sign",
      "השלט כולל טקסט או הגבלה שהמערכת לא מפרשת.",
      "none",
    );
  }
  if (
    sign.windows.length === 0 || sign.windows.some((w) => w.days.length === 0)
  ) {
    return missing(
      "schedule_unreadable",
      "הימים או השעות בשלט לא נקלטו. צלמו שוב מקרוב.",
      "retake",
    );
  }
  if (
    sign.windows.some((w) =>
      (w.restriction === "permit_only" || w.restriction === "by_permit") &&
      w.permit_zone === null
    )
  ) {
    return missing(
      "permit_zone_unreadable",
      "אזור התו בשלט לא נקלט. צלמו שוב מקרוב.",
      "retake",
    );
  }
  // A paid line on a sign that does not mention payment, or a zone on
  // another kind of line, contradicts itself.
  if (
    sign.windows.some((w) =>
      (w.restriction === "paid" && sign.payment !== "required") ||
      (w.restriction !== "permit_only" && w.restriction !== "by_permit" &&
        w.permit_zone !== null) ||
      (w.restriction !== "by_permit" && w.by_permit !== null) ||
      w.start === w.end
    )
  ) {
    return missing(
      "unsupported_sign",
      "השלט כולל טקסט או הגבלה שהמערכת לא מפרשת.",
      "none",
    );
  }
  // 7 · a low score only lowers the answer.
  if (
    sign.confidence < MIN_CONFIDENCE || !matchesRawText(sign) ||
    !isGoodTable(sign)
  ) {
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
    payment_required: sign?.windows.some((w) => w.by_permit !== null)
      ? null // it depends on the row and on the permit
      : sign?.payment === "required"
      ? true
      : sign?.payment === "not_required"
      ? false
      : null,
    required_permit_zone: null,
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

  const active = sign.windows.filter((w) => applies(w, local) === "yes");
  result.matched_restrictions = active.map((w) => ({
    pattern: w.restriction === "permit_only" || w.restriction === "by_permit"
      ? "P-1"
      : w.restriction === "no_parking"
      ? "P-2"
      : "P-3",
    sign_id: sign.id,
    image_indexes: sign.image_indexes,
    days: w.days,
    start: w.start,
    end: w.end,
    applies_now: true,
  }));

  // 5 · holidays, and dates the list does not cover. The early morning can
  // still belong to the evening before.
  const overnight = sign.windows.some((w) => w.end <= w.start);
  if (
    HOLIDAYS.has(local.date) || local.date < COVERED_FROM ||
    local.date > COVERED_TO ||
    (overnight && HOLIDAYS.has(shiftDate(local.date, -1)))
  ) {
    return uncertain({
      code: "holiday_unknown",
      message_he: "לא ידוע אם השלט חל ביום הזה, כי זה חג או ערב חג, " +
        "או תאריך שרשימת המועדים לא מכסה.",
      action: "none",
    });
  }
  if (sign.windows.some((w) => applies(w, local) === "unclear")) {
    return uncertain({
      code: "overnight_window",
      message_he: "ההגבלה עוברת את חצות, ולא ברור מהשלט אם היא חלה " +
        "בלילה הזה.",
      action: "none",
    });
  }
  if (active.length === 0) {
    return uncertain({
      code: "outside_window",
      message_he: outsideText(sign.windows, local),
      action: "none",
    });
  }

  // Several lines at the same time: a prohibition wins. Otherwise they have
  // to be of one kind and one zone.
  const window = active.find((w) => w.restriction === "no_parking") ??
    active[0];
  if (
    window.restriction !== "no_parking" &&
    active.some((w) =>
      w.restriction !== window.restriction ||
      normalizeZone(w.permit_zone ?? "") !==
        normalizeZone(window.permit_zone ?? "")
    )
  ) {
    return uncertain({
      code: "conflicting_sources",
      message_he: "בשעה זו חלות לפי השלט שתי הגבלות שונות, " +
        "והמערכת לא מכריעה ביניהן.",
      action: "none",
    });
  }
  if (window.restriction === "by_permit" && active.length > 1) {
    return uncertain({
      code: "conflicting_sources",
      message_he: "בשעה זו חלות לפי השלט שתי שורות שונות, " +
        "והמערכת לא מכריעה ביניהן.",
      action: "none",
    });
  }
  const until = active.length === 1 ? window.end : null;

  // In a permit table the driver's column gives the rule of the row.
  const table = window.by_permit;
  const same = table !== null && table.zone === table.none; // for everybody
  const ownZone = permit.kind === "zone" &&
    normalizeZone(permit.zone) === normalizeZone(window.permit_zone ?? "");
  if (table !== null && !same && permit.kind === "not_specified") {
    result.required_permit_zone = window.permit_zone;
    return uncertain({
      code: "permit_zone_unknown",
      message_he: `האם יש לך תו לאזור ${window.permit_zone}?`,
      action: "answer_permit",
    });
  }
  const rule = table === null
    ? window.restriction
    : ownZone
    ? table.zone
    : permit.kind === "zone"
    ? table.other
    : table.none;
  const setUntil = () => {
    if (until === null) return;
    const nextDay = window.end <= window.start && local.time >= window.start;
    result.allowed_until_local = israelIso(
      nextDay ? shiftDate(local.date, 1) : local.date,
      until,
    );
  };

  // On a sign with paid hours and other hours, only the paid ones cost.
  if (rule === "paid") {
    result.payment_required = true;
  } else if (sign.windows.some((w) => w.restriction === "paid")) {
    result.payment_required = null;
  }

  if (rule === "no_parking" && table !== null && !same) {
    result.status = "prohibited";
    result.required_permit_zone = window.permit_zone;
    result.explanation_he = table.other === "no_parking"
      ? `בשעה זו השלט מתיר חניה רק לבעלי תו לאזור ${window.permit_zone}.`
      : "בשעה זו השלט מתיר חניה רק לבעלי תו חניה.";
  } else if (rule === "no_parking") {
    result.status = "prohibited";
    result.explanation_he = `לפי השלט, אסור לחנות כאן עד ${window.end}.`;
  } else if (rule === "free") {
    result.status = "allowed";
    result.payment_required = false;
    if (ownZone && !same) result.required_permit_zone = window.permit_zone;
    setUntil();
    result.explanation_he = (same
      ? "לפי השלט, בשעה זו החניה כאן חינם לכולם. "
      : "לפי השלט, בשעה זו החניה כאן חינם עם התו שלך. ") +
      (sign.notes.some((n) => n.kind === "time_limit")
        ? "יש בשלט הגבלה על משך החניה, קראו אותה למטה."
        : "אחרי השעות האלה צריך לבדוק שוב.");
  } else if (rule === "paid") {
    result.status = "allowed";
    result.explanation_he = "לפי השלט, מותר לחנות כאן עכשיו בתשלום" +
      (until === null ? ". " : `. שעות התשלום הן עד ${until}. `) +
      (sign.notes.some((n) => n.kind === "time_limit")
        ? "יש בשלט הגבלה על משך החניה, קראו אותה למטה."
        : "השלט לא אומר כמה זמן מותר לחנות.") +
      (table === null && sign.notes.some((n) => n.kind === "resident_benefit")
        ? " יש בשלט הטבה לתושבים או לבעלי תו, והיא לא נבדקה."
        : "");
  } else {
    const zone = window.permit_zone!;
    result.required_permit_zone = zone;
    // 6 · the permit is never assumed.
    if (permit.kind === "not_specified") {
      return uncertain({
        code: "permit_zone_unknown",
        message_he: `האם יש לך תו לאזור ${zone}?`,
        action: "answer_permit",
      });
    }
    if (ownZone) {
      result.status = "allowed";
      setUntil();
      result.explanation_he =
        `בשעה זו החניה מיועדת לבעלי תו לאזור ${zone}, ויש לך תו מתאים. ` +
        (until === null || sign.windows.length > 1
          ? "אחרי השעות האלה צריך לבדוק שוב."
          : `השלט לא אומר מה חל אחרי ${until}.`);
    } else {
      result.status = "prohibited";
      result.explanation_he =
        `בשעה זו השלט מתיר חניה רק לבעלי תו לאזור ${zone}.`;
    }
  }
  return result;
}

/** Why no line of the sign applies now. */
function outsideText(windows: SignWindow[], now: LocalTime): string {
  if (windows.length > 1) {
    return "השעה עכשיו מחוץ לשעות שכתובות בשלט, והשלט לא אומר מה חל בה.";
  }
  const { days, start, end } = windows[0];
  if (!days.includes(now.weekday)) {
    return `השלט מתייחס לימים ${daysText(days)} בלבד.`;
  }
  return now.time < start
    ? `ההגבלה שבשלט מתחילה ב־${start}, והשלט לא אומר מה חל לפני כן.`
    : `ההגבלה שבשלט חלה עד ${end}, והשלט לא אומר מה חל אחרי השעה הזו.`;
}

function observed(e: Evidence): SignResult["observed_evidence"] {
  const items: SignResult["observed_evidence"] = [];
  for (const sign of e.signs) {
    const plain = (value: string) => value.replace(/\s+/g, " ").trim();
    const raw = plain(sign.text_raw ?? "");
    const texts = [
      sign.text_raw,
      ...sign.notes.map((n) => n.text).filter((t) => !raw.includes(plain(t))),
    ];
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
    r.matched_restrictions.length > 0 &&
    r.matched_restrictions.every((m) => m.applies_now);
}
