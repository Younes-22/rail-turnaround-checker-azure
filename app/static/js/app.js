// Rail Turnaround Checker: front end.
//
// TEMPORARY: the checking rules below run in the browser so we can see the
// UI working. In the backend stage they move into Python (with tests), and
// this file will just call the API and draw the results.

const DEFAULT_RULE = { min: 5, max: 60 };

const state = {
  trips: [],      // parsed CSV rows
  rules: {},      // station -> { min, max }
  delays: {},     // trip id -> minutes late
};

// ---------- helpers ----------

const $ = (id) => document.getElementById(id);

const toMins = (hhmm) => {
  const [h, m] = hhmm.split(":").map(Number);
  return h * 60 + m;
};

const toHHMM = (mins) => {
  const h = Math.floor(mins / 60) % 24;
  const m = mins % 60;
  return String(h).padStart(2, "0") + ":" + String(m).padStart(2, "0");
};

// CSV values come from the user, so always escape before putting in HTML.
const esc = (s) =>
  String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

function showError(text) {
  const box = $("message");
  box.textContent = text;
  box.hidden = !text;
}

// ---------- CSV ----------

function parseCsv(text) {
  const lines = text.trim().split(/\r?\n/).filter(Boolean);
  const header = lines.shift().split(",").map((h) => h.trim().toLowerCase());
  const expected = ["train_id", "day", "from", "departs", "to", "arrives"];
  if (expected.some((c, i) => header[i] !== c)) {
    throw new Error("Header must be: " + expected.join(", "));
  }
  const timeOk = /^([01]\d|2[0-3]):[0-5]\d$/;
  return lines.map((line, i) => {
    const [train, day, from, departs, to, arrives] = line.split(",").map((v) => v.trim());
    if (!train || !from || !to) throw new Error(`Row ${i + 2}: missing value`);
    if (!timeOk.test(departs) || !timeOk.test(arrives)) throw new Error(`Row ${i + 2}: times must be HH:MM`);
    if (toMins(arrives) <= toMins(departs)) throw new Error(`Row ${i + 2}: arrives must be after departs (no overnight trips)`);
    return { id: i, train, day, from, to, dep: toMins(departs), arr: toMins(arrives) };
  });
}

function load(text) {
  try {
    state.trips = parseCsv(text);
    state.delays = {};
    state.rules = {};
    for (const t of state.trips) {
      for (const s of [t.from, t.to]) state.rules[s] ??= { ...DEFAULT_RULE };
    }
    // Sensible starting values for the sample stations.
    Object.assign(state.rules, {
      "Northgate": { min: 10, max: 60 },
      "Millbrook": { min: 8, max: 45 },
      "Riverside": { min: 10, max: 45 },
      "Ashford Park": { min: 8, max: 40 },
    });
    for (const s of Object.keys(state.rules)) {
      if (!state.trips.some((t) => t.from === s || t.to === s)) delete state.rules[s];
    }
    showError("");
    renderAll();
  } catch (err) {
    showError(err.message);
  }
}

// ---------- the rules ----------

// Returns the trips in train order, each with a result and (delayed) actual times.
function analyse() {
  const byTrain = {};
  for (const t of state.trips) (byTrain[t.train] ??= []).push(t);

  const out = [];
  for (const train of Object.keys(byTrain).sort()) {
    const trips = byTrain[train].sort((a, b) => a.dep - b.dep);
    let prev = null;      // previous analysed trip
    trips.forEach((t, i) => {
      const r = { ...t, first: i === 0, status: "green", detail: "", gap: null, actDep: t.dep, actArr: t.arr };

      if (prev) {
        const station = prev.to;
        const rule = state.rules[station] ?? DEFAULT_RULE;
        r.gap = t.dep - prev.arr;
        if (t.from !== prev.to) {
          r.status = "red";
          r.detail = `Train is at ${prev.to} but this trip starts at ${t.from}`;
        } else if (r.gap < rule.min) {
          r.status = "red";
          r.detail = `Only ${r.gap} min at ${station} (minimum ${rule.min})`;
        } else if (r.gap > rule.max) {
          r.status = "amber";
          r.detail = `${r.gap} min at ${station} (maximum ${rule.max})`;
        } else {
          r.detail = `${r.gap} min at ${station}`;
        }

        // Knock-on: only when the previous trip is running late. The train
        // cannot leave before its (late) arrival plus the minimum turnaround.
        // A too-short stop in the timetable itself is a mistake to flag, not a delay.
        if (prev.actArr > prev.arr) r.actDep = Math.max(t.dep, prev.actArr + rule.min);
      }
      r.actDep += state.delays[t.id] ?? 0;
      r.actArr = r.actDep + (t.arr - t.dep);

      out.push(r);
      prev = r;
    });
  }
  return out;
}

// ---------- drawing ----------

function renderAll() {
  $("empty").hidden = true;
  $("results").hidden = false;
  renderResults();
  renderRules();
  renderDelayPicker();
}

function renderResults() {
  const rows = analyse();
  const count = (s) => rows.filter((r) => r.status === s).length;

  $("summary").innerHTML = [
    ["total", rows.length, "Trips checked"],
    ["red", count("red"), "Problems (red)"],
    ["amber", count("amber"), "Warnings (amber)"],
    ["green", count("green"), "OK (green)"],
  ].map(([cls, n, label]) => `<div class="stat ${cls}"><div class="n">${n}</div><div class="l">${label}</div></div>`).join("");

  $("trip-count").textContent = `${rows.length} trips, ${new Set(rows.map((r) => r.train)).size} trains`;

  const pill = { red: "Too short / wrong start", amber: "Too long", green: "OK" };
  $("trips").querySelector("tbody").innerHTML = rows.map((r) => {
    const lateBy = r.actDep - r.dep;
    const dep = lateBy > 0
      ? `<span class="was">${toHHMM(r.dep)}</span>${toHHMM(r.actDep)}<span class="late">+${lateBy} min</span>`
      : toHHMM(r.dep);
    const arr = lateBy > 0
      ? `<span class="was">${toHHMM(r.arr)}</span>${toHHMM(r.actArr)}`
      : toHHMM(r.arr);
    return `<tr class="${r.first ? "train-start" : ""} row-${r.status}">
      <td class="train">${esc(r.train)}</td>
      <td>${esc(r.from)} &rarr; ${esc(r.to)}</td>
      <td class="time">${dep}</td>
      <td class="time">${arr}</td>
      <td>${r.gap === null ? '<span class="muted">first trip</span>' : r.gap + " min"}</td>
      <td><span class="pill ${r.status}">${pill[r.status]}</span>${r.detail ? `<span class="detail">${esc(r.detail)}</span>` : ""}</td>
    </tr>`;
  }).join("");
}

function renderRules() {
  const body = $("rules");
  body.innerHTML = Object.entries(state.rules).sort().map(([station, r]) => `
    <tr>
      <td>${esc(station)}</td>
      <td><input type="number" min="0" data-station="${esc(station)}" data-field="min" value="${r.min}"></td>
      <td><input type="number" min="0" data-station="${esc(station)}" data-field="max" value="${r.max}"></td>
    </tr>`).join("");
}

function renderDelayPicker() {
  const sel = $("delay-trip");
  const keep = sel.value;
  sel.innerHTML = analyse().map((r) =>
    `<option value="${r.id}">${esc(r.train)} ${toHHMM(r.dep)} ${esc(r.from)} &rarr; ${esc(r.to)}</option>`).join("");
  if (keep) sel.value = keep;
}

// ---------- events ----------

$("load-sample").addEventListener("click", async () => {
  try {
    const res = await fetch("/static/sample/timetable.csv");
    if (!res.ok) throw new Error("Could not load the sample file");
    load(await res.text());
  } catch (err) {
    showError(err.message);
  }
});

$("file-input").addEventListener("change", async (e) => {
  const file = e.target.files[0];
  if (file) load(await file.text());
  e.target.value = "";
});

$("rules").addEventListener("change", (e) => {
  const { station, field } = e.target.dataset;
  if (!station) return;
  state.rules[station][field] = Math.max(0, Number(e.target.value) || 0);
  renderResults();
});

$("delay-form").addEventListener("submit", (e) => {
  e.preventDefault();
  const mins = Math.max(0, Number($("delay-mins").value) || 0);
  state.delays = mins ? { [$("delay-trip").value]: mins } : {};
  renderResults();
});

$("delay-clear").addEventListener("click", () => {
  state.delays = {};
  renderResults();
});
