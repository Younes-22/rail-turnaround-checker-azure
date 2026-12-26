// Rail Turnaround Checker: front end.
//
// This file only draws things and talks to the API. All the checking rules
// live in the Python backend (rules.py).

const state = {
  csv: "",     // the timetable text currently loaded
  rules: {},   // station -> { min, max }, as sent to the API
  delays: [],  // [{ trip_id, minutes }]
};

let requestCounter = 0; // so a slow, old answer cannot overwrite a newer one

// ---------- helpers ----------

const $ = (id) => document.getElementById(id);

// Timetable values come from the user, so always escape before putting in HTML.
const esc = (s) =>
  String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

function showError(text) {
  const box = $("message");
  box.textContent = text;
  box.hidden = !text;
}

// ---------- talking to the API ----------

async function api(path, options) {
  const res = await fetch(path, options);
  const body = await res.json().catch(() => ({}));
  if (!res.ok) {
    // Our own errors have a text message; request-shape errors are a list.
    throw new Error(typeof body.detail === "string" ? body.detail : "The request was not valid");
  }
  return body;
}

// Ask the backend to check the current timetable. Returns the result, or null
// if it failed or a newer request has replaced this one.
async function check() {
  const mine = ++requestCounter;
  try {
    const result = await api("/api/check", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ csv: state.csv, rules: state.rules, delays: state.delays }),
    });
    if (mine !== requestCounter) return null;
    showError("");
    return result;
  } catch (err) {
    if (mine === requestCounter) showError(err.message);
    return null;
  }
}

// ---------- drawing ----------

function renderResults(result) {
  const { summary, trips } = result;

  $("summary").innerHTML = [
    ["total", summary.total, "Trips checked"],
    ["red", summary.red, "Problems (red)"],
    ["amber", summary.amber, "Warnings (amber)"],
    ["green", summary.green, "OK (green)"],
  ].map(([cls, n, label]) => `<div class="stat ${cls}"><div class="n">${n}</div><div class="l">${label}</div></div>`).join("");

  $("trip-count").textContent = `${trips.length} trips, ${new Set(trips.map((t) => t.train)).size} trains`;

  const pill = { red: "Too short / wrong start", amber: "Too long", green: "OK" };
  $("trips").querySelector("tbody").innerHTML = trips.map((t) => {
    const late = t.delay_minutes > 0;
    const dep = late
      ? `<span class="was">${t.departs}</span>${t.actual_departs}<span class="late">+${t.delay_minutes} min</span>`
      : t.departs;
    const arr = late ? `<span class="was">${t.arrives}</span>${t.actual_arrives}` : t.arrives;
    return `<tr class="${t.first_of_day ? "train-start" : ""} row-${t.status}">
      <td class="train">${esc(t.train)}<span class="detail">${esc(t.day)}</span></td>
      <td>${esc(t.origin)} &rarr; ${esc(t.destination)}</td>
      <td class="time">${dep}</td>
      <td class="time">${arr}</td>
      <td>${t.turnaround_minutes === null ? '<span class="muted">first trip</span>' : t.turnaround_minutes + " min"}</td>
      <td><span class="pill ${t.status}">${pill[t.status]}</span>${t.message ? `<span class="detail">${esc(t.message)}</span>` : ""}</td>
    </tr>`;
  }).join("");
}

// The rules table and delay list are only redrawn when a new timetable is
// loaded. Redrawing them on every check would steal focus while typing.
function renderRules(rules) {
  $("rules").innerHTML = Object.entries(rules).map(([station, r]) => `
    <tr>
      <td>${esc(station)}</td>
      <td><input type="number" min="0" data-station="${esc(station)}" data-field="min" value="${r.min}"></td>
      <td><input type="number" min="0" data-station="${esc(station)}" data-field="max" value="${r.max}"></td>
    </tr>`).join("");
}

function renderDelayPicker(trips) {
  $("delay-trip").innerHTML = trips.map((t) =>
    `<option value="${t.id}">${esc(t.train)} ${esc(t.day)} ${t.departs} ${esc(t.origin)} &rarr; ${esc(t.destination)}</option>`).join("");
}

// ---------- loading a timetable ----------

async function loadTimetable(csv, rules) {
  state.csv = csv;
  state.rules = rules;
  state.delays = [];

  const result = await check();
  if (!result) return;

  state.rules = result.rules; // now includes defaults for stations we had no rule for
  $("empty").hidden = true;
  $("results").hidden = false;
  renderResults(result);
  renderRules(result.rules);
  renderDelayPicker(result.trips);
}

async function refresh() {
  const result = await check();
  if (result) renderResults(result);
}

// ---------- events ----------

$("load-sample").addEventListener("click", async () => {
  try {
    const sample = await api("/api/sample");
    await loadTimetable(sample.csv, sample.rules);
  } catch (err) {
    showError(err.message);
  }
});

$("file-input").addEventListener("change", async (e) => {
  const file = e.target.files[0];
  if (file) await loadTimetable(await file.text(), {});
  e.target.value = "";
});

$("rules").addEventListener("change", (e) => {
  const { station, field } = e.target.dataset;
  if (!station) return;
  state.rules[station][field] = Math.max(0, Number(e.target.value) || 0);
  refresh();
});

$("delay-form").addEventListener("submit", (e) => {
  e.preventDefault();
  const minutes = Math.max(0, Number($("delay-mins").value) || 0);
  state.delays = minutes ? [{ trip_id: Number($("delay-trip").value), minutes }] : [];
  refresh();
});

$("delay-clear").addEventListener("click", () => {
  state.delays = [];
  refresh();
});
