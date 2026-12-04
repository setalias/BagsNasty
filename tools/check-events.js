// Checks every game event name Bags Nasty listens to against Forever's event list
// (tools/forever-api/forever-api.json). Event names are written in UPPER_SNAKE_CASE string
// literals passed to ns.On(...) or listed in a table of events (RESCAN_EVENTS and the like).
// Usage: node tools/check-events.js <addon folder>
const fs = require("fs");
const path = require("path");

const api = JSON.parse(fs.readFileSync(path.join(__dirname, "forever-api", "forever-api.json"), "utf8"));
const events = new Set(api.events);
// Notifications between Bags Nasty's own modules (ns.Notify / ns.Listen), not game events.
const internal = new Set(["SNAPSHOT_UPDATED", "LOGIN", "TEST_EVENT"]);

const root = process.argv[2] || ".";
let problems = 0;
let checked = 0;
for (const file of fs.readdirSync(root)) {
  if (!file.endsWith(".lua")) continue;
  const src = fs.readFileSync(path.join(root, file), "utf8");
  const names = new Set();
  for (const m of src.matchAll(/ns\.On\(\s*"([A-Z0-9_]+)"/g)) names.add(m[1]);
  for (const block of src.matchAll(/_EVENTS\s*=\s*\{([^}]*)\}/g)) {
    for (const m of block[1].matchAll(/"([A-Z0-9_]+)"/g)) names.add(m[1]);
  }
  for (const name of names) {
    checked++;
    if (!events.has(name) && !internal.has(name)) {
      console.log(`${file}: unknown event ${name}`);
      problems++;
    }
  }
}
if (problems) process.exit(1);
console.log(`check-events: ${checked} event names known to Forever ${api.version}`);
