#!/usr/bin/env node
import { readFile, writeFile } from 'node:fs/promises';
import { inspectBundle } from '../_build/js/release/build/api/api.js';
import { loadScene } from './file-host.mjs';

const [command, input, ...args] = process.argv.slice(2);
const commands = ['inspect', 'flatten', 'inspect-file', 'flatten-file'];
if (!commands.includes(command) || !input) {
  console.error('Usage: node tools/moonusd.mjs inspect bundle.json\n       node tools/moonusd.mjs flatten bundle.json output.usda\n       node tools/moonusd.mjs inspect-file root.usda --asset-root directory [--queries queries.json]\n       node tools/moonusd.mjs flatten-file root.usda output.usda --asset-root directory');
  process.exitCode = 2;
} else {
  try {
    const flatten = command.startsWith('flatten');
    const output = flatten ? args.shift() : null;
    if (flatten && (!output || output.startsWith('--'))) throw new Error('output path required');
    const flags = {};
    while (args.length) {
      const key = args.shift();
      if (!['--asset-root', '--queries'].includes(key) || !args.length || Object.hasOwn(flags, key)) throw new Error(`invalid option: ${key}`);
      flags[key] = args.shift();
    }
    const bundle = command.endsWith('-file') ? await loadScene(input, flags['--asset-root']) : JSON.parse(await readFile(input, 'utf8'));
    if (flags['--queries']) bundle.queries = JSON.parse(await readFile(flags['--queries'], 'utf8'));
    bundle.export = flatten;
    const rawResult = inspectBundle(JSON.stringify(bundle));
    const result = JSON.parse(rawResult);
    if (result.error) throw new Error(result.error);
    if (flatten) {
      await writeFile(output, result.usda, 'utf8');
    } else {
      // Preserve int64 decimal tokens produced by MoonBit; do not round-trip through JS numbers.
      console.log(rawResult);
    }
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
