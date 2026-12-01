// Prints Showdown's raw gen 9 move table as JSON, each function as "<fn>".
// `bot/tools/generate_battle_data.py --showdown-moves` reads it and writes data/battle/showdown-moves.json.
import {createRequire} from 'node:module';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const {Dex} = createRequire(import.meta.url)(join(here, 'node_modules', 'pokemon-showdown', 'dist', 'sim'));

function plain(value) {
  if (typeof value === 'function') return '<fn>';
  if (Array.isArray(value)) return value.map(plain);
  if (value && typeof value === 'object') return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, plain(v)]));
  return value;
}

process.stdout.write(JSON.stringify(plain(Dex.data.Moves)));
