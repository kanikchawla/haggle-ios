// Writes HaggleCore/DangerWords.swift from the Android app's lib/danger.ts, so the phones and the
// server always look for the same words. Run after any change to that file: node Tools/port-danger.mjs
import { readFileSync, writeFileSync } from 'node:fs';

const source = readFileSync(new URL('../../lib/danger.ts', import.meta.url), 'utf8');
const [words] = source.slice(source.indexOf('// ---- English.')).split('// ---- Matching.');

const swift = words
  // Strings and templates become raw Swift strings; comments are passed over
  .replace(/\/\/.*|'(?:\\.|[^'\\])*'|`(?:\\.|[^`\\])*`/g, (part) => {
    if (part.startsWith('//')) return part;
    const text = part
      .slice(1, -1)
      .replace(/\\(.)/g, '$1')
      .replace(/\$\{([^}]*)\}/g, (_, name) => `\\#(${name})`);
    return `#"${text}"#`;
  })
  .replace(/^const (\w+) = \(n: number\) => (.*);$/gm, 'private func $1(_ n: Int) -> String { $2 }')
  .replace(/^const (\w+): \[string, string\]\[\] = /gm, 'let $1: [(String, String)] = ')
  .replace(/^const (\w+) = \[/gm, 'let $1: [String] = [')
  .replace(/^const (\w+) =/gm, 'private let $1: String =')
  .replace(/^  \[(#".*"#), (#"\w"#)\],$/gm, '  ($1, $2),')
  .replace(/^  \.\.\.(\w+),\n/gm, '')
  .replace(/;$/gm, '')
  .trimEnd();

const out = `// Made from ../../../../lib/danger.ts by ios/Tools/port-danger.mjs. Do not edit: change that file, then run it.
// How the words are used is in Danger.swift.

${swift}

let ALL_ENGLISH = ENGLISH + INDIRECT_ENGLISH + UNSURE_ENGLISH
let ALL_HINGLISH = HINGLISH + INDIRECT_HINGLISH + UNSURE_HINGLISH
let ALL_HINDI = HINDI + INDIRECT_HINDI + UNSURE_HINDI
`;
writeFileSync(new URL('../HaggleKit/Sources/HaggleCore/DangerWords.swift', import.meta.url), out);
