// Usage: node build-data.mjs <@strudel/reference dir> <strudel repo> > data.json
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const [referenceDir, strudelDir] = process.argv.slice(2);
const { reference } = await import(
  pathToFileURL(`${referenceDir}/dist/index.mjs`)
);
const soundMap = (name) =>
  JSON.parse(readFileSync(`${strudelDir}/website/public/${name}.json`, "utf8"));
const soundNames = (name) =>
  Object.keys(soundMap(name)).filter((key) => key !== "_base");

const entities = { amp: "&", lt: "<", gt: ">", quot: '"', "#39": "'" };
const toMarkdown = (html = "") =>
  html
    .replace(/<pre[^>]*>/g, "\n```javascript\n")
    .replace(/<\/pre>/g, "\n```\n")
    .replace(/<\/?code[^>]*>/g, "`")
    .replace(/<\/?strong>/g, "**")
    .replace(/<\/?em>/g, "_")
    .replace(/<li>/g, "- ")
    .replace(/<a [^>]*href="([^"]*)"[^>]*>(.*?)<\/a>/g, "[$2]($1)")
    .replace(/<[^>]+>/g, "")
    .replace(/&(#39|\w+);/g, (match, name) => entities[name] ?? match)
    .trim();

const toFunction = (doc, name) => {
  const names = [doc.name, ...(doc.synonyms ?? [])];
  const params = (doc.params ?? []).filter(
    (param) => param.name && !param.name.includes("."),
  );
  const paramLines = params.map(
    (param) =>
      `- \`${param.name}\` _${param.type?.names?.join(" | ") ?? "any"}_ ${toMarkdown(param.description)}`,
  );
  const synonyms = names.filter((other) => other !== name);
  const examples = (doc.examples ?? []).map(
    (example) => `\`\`\`javascript\n${example}\n\`\`\``,
  );
  return {
    name,
    signature: `${name}(${params.map((param) => param.name).join(", ")})`,
    doc: [
      toMarkdown(doc.description),
      paramLines.join("\n"),
      synonyms.length
        ? `Synonyms: ${synonyms.map((other) => `\`${other}\``).join(", ")}`
        : "",
      ...examples,
    ]
      .filter(Boolean)
      .join("\n\n"),
  };
};

const hidden = new Set(["superdirtOnly", "noAutocomplete"]);
const functions = new Map();
for (const doc of reference.docs) {
  if (!doc.name || doc.name.startsWith("_") || doc.kind === "package") continue;
  if (doc.tags?.some((tag) => hidden.has(tag.originalTitle))) continue;
  for (const name of [doc.name, ...(doc.synonyms ?? [])]) {
    if (/^\w+$/.test(name) && !functions.has(name))
      functions.set(name, toFunction(doc, name));
  }
}

// inline widgets, undocumented upstream: packages/codemirror/widget.mjs
for (const name of [
  "pianoroll",
  "punchcard",
  "spiral",
  "scope",
  "pitchwheel",
  "spectrum",
]) {
  const base = functions.get(name);
  functions.set(`_${name}`, {
    name: `_${name}`,
    signature: `_${name}(${base ? "options" : ""})`,
    doc: [
      `Like \`${name}\`, drawn inline under the pattern instead of in the background.`,
      base?.doc,
    ]
      .filter(Boolean)
      .join("\n\n"),
  });
}

const machines = soundNames("tidal-drum-machines").map((key) => key.split("_"));
const aliases = Object.entries(soundMap("tidal-drum-machines-alias"));
const soundfonts = readFileSync(
  `${strudelDir}/packages/soundfonts/gm.mjs`,
  "utf8",
).matchAll(/^ {2}(gm_\w+):/gm);

const sounds = {
  synth: [
    "sine",
    "triangle",
    "square",
    "sawtooth",
    "supersaw",
    "pulse",
    "sbd",
    "white",
    "pink",
    "brown",
    "blue",
    "crackle",
  ],
  drums: [
    ...soundNames("uzu-drumkit"),
    ...machines.map(([, drum]) => drum),
    ...soundNames("mridangam"),
  ],
  wavetable: soundNames("uzu-wavetables"),
  sample: [...soundNames("piano"), ...soundNames("vcsl")],
  soundfont: [...soundfonts].map(([, name]) => name),
};
const seen = new Set();
const unique = (names) =>
  names.filter((name) => name && !seen.has(name) && seen.add(name));

process.stdout.write(
  JSON.stringify({
    functions: [...functions.values()],
    sounds: Object.entries(sounds).flatMap(([kind, names]) =>
      unique(names).map((name) => ({ name, kind })),
    ),
    banks: [
      ...[...new Set(machines.map(([bank]) => bank))].map((name) => ({
        name,
        kind: "drum machine",
      })),
      ...aliases.map(([bank, alias]) => ({
        name: alias,
        kind: `short for ${bank}`,
      })),
    ],
  }),
);
