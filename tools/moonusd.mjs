#!/usr/bin/env node
import { readFile, writeFile } from 'node:fs/promises';
import { inspectBundle } from '../_build/js/release/build/api/api.js';

const [command, bundleFile, outputFile] = process.argv.slice(2);
if (!['inspect', 'flatten'].includes(command) || !bundleFile || (command === 'flatten' && !outputFile)) {
  console.error('Usage: node tools/moonusd.mjs inspect bundle.json\n       node tools/moonusd.mjs flatten bundle.json output.usda');
  process.exitCode = 2;
} else {
  try {
    const result = JSON.parse(inspectBundle(await readFile(bundleFile, 'utf8')));
    if (result.error) throw new Error(result.error);
    if (command === 'flatten') {
      await writeFile(outputFile, result.usda, 'utf8');
    } else {
      delete result.usda;
      console.log(JSON.stringify(result, null, 2));
    }
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
