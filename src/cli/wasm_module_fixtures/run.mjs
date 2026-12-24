// Loads the WebAssembly module named on the command line, as a host would,
// and calls what it exports.
import { readFile } from 'node:fs/promises';
import { WASI } from 'node:wasi';

const wasi = new WASI({ version: 'preview1', args: [], env: {} });
const mod = await WebAssembly.compile(await readFile(process.argv[2]));
const exports = WebAssembly.Module.exports(mod).map((e) => e.name);
console.log(`exports ${exports.sort().join(' ')}`);
const env = { host_score: (total) => console.log(`host told ${total}`) };
const instance = await WebAssembly.instantiate(mod, { ...wasi.getImportObject(), env });
wasi.initialize(instance);
for (const points of [5n, 7n]) {
  console.log(`returned ${instance.exports.on_coin(points)}`);
}
