import { readFile } from 'node:fs/promises';
import { inspectBundle } from '../_build/js/release/build/api/api.js';
// Machine-readable entry point for the differential suite, including flattened USDA.
console.log(inspectBundle(await readFile(process.argv[2], 'utf8')));
