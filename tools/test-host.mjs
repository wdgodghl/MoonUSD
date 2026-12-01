import assert from 'node:assert/strict';
import { mkdtemp, readFile, writeFile, mkdir, symlink, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { inspectBundle } from '../_build/js/release/build/api/api.js';
import { loadScene } from './file-host.mjs';

const workspace = await mkdtemp(path.join(tmpdir(), 'moonusd-host-'));
const run = (...args) => spawnSync(process.execPath, ['tools/moonusd.mjs', ...args], {encoding: 'utf8'});
try {
  // Exercise both public CLI paths against all checked-in scene bundles.
  const fixtures = ['examples/assembly.json', 'examples/animation.json', 'examples/mesh.json', 'examples/variants.json', 'tests/fixtures/scalar-boundaries.json'];
  for (let index = 0; index < fixtures.length; index++) {
    const bundle = JSON.parse(await readFile(fixtures[index], 'utf8'));
    const directory = path.join(workspace, `scene-${index}`);
    await mkdir(directory);
    for (const [id, source] of Object.entries(bundle.layers)) {
      const file = path.join(directory, id);
      await mkdir(path.dirname(file), {recursive: true});
      await writeFile(file, source);
    }
    const queries = path.join(workspace, `queries-${index}.json`);
    await writeFile(queries, JSON.stringify(bundle.queries ?? []));
    const input = path.join(directory, bundle.root);
    const fileResult = run('inspect-file', input, '--asset-root', directory, '--queries', queries);
    const bundleResult = run('inspect', fixtures[index]);
    assert.equal(fileResult.status, 0, fileResult.stderr);
    assert.equal(bundleResult.status, 0, bundleResult.stderr);
    assert.deepEqual(JSON.parse(fileResult.stdout), JSON.parse(bundleResult.stdout));
    if (fixtures[index].includes('scalar-boundaries')) {
      assert.match(fileResult.stdout, /9223372036854775807/);
      assert.match(fileResult.stdout, /-9223372036854775808/);
    }
    const output = path.join(workspace, `flattened-${index}.usda`);
    const flattened = run('flatten-file', input, output, '--asset-root', directory);
    assert.equal(flattened.status, 0, flattened.stderr);
    assert.equal(await readFile(output, 'utf8'), JSON.parse(inspectBundle(JSON.stringify(bundle))).usda);
  }
  const generated = spawnSync(process.execPath, ['_build/js/release/build/cmd/mesh/mesh.js'], {encoding: 'utf8'});
  assert.equal(generated.status, 0, generated.stderr);
  const meshInput = JSON.parse(await readFile('examples/mesh.json', 'utf8'));
  const expectedMesh = JSON.parse(inspectBundle(JSON.stringify(meshInput)));
  meshInput.layers['mesh.usda'] = generated.stdout;
  const actualMesh = JSON.parse(inspectBundle(JSON.stringify(meshInput)));
  assert.equal(actualMesh.error, undefined);
  assert.deepEqual(actualMesh, expectedMesh);
  const restricted = path.join(workspace, 'restricted');
  await mkdir(restricted);
  const rootFile = path.join(restricted, 'root.usda');
  await writeFile(rootFile, '#usda 1.0\ndef "A" (delete references = @absent.usda@</Asset>) {}\n');
  const removed = run('inspect-file', rootFile, '--asset-root', restricted);
  assert.equal(removed.status, 0, removed.stderr);
  await writeFile(rootFile, '#usda 1.0\ndef "A" (references = @absent.usda@</Asset>) {}\n');
  const missing = run('inspect-file', rootFile, '--asset-root', restricted);
  assert.notEqual(missing.status, 0);
  assert.match(missing.stderr, /missing layer/);
  await writeFile(path.join(workspace, 'outside.usda'), '#usda 1.0\ndef "Outside" {}\n');
  await writeFile(rootFile, '#usda 1.0\n(subLayers = [@../outside.usda@])\n');
  await assert.rejects(loadScene(rootFile, restricted), /escapes asset root/);
  if (process.platform !== 'win32') {
    await symlink(path.join(workspace, 'outside.usda'), path.join(restricted, 'link.usda'));
    await writeFile(rootFile, '#usda 1.0\n(subLayers = [@link.usda@])\n');
    await assert.rejects(loadScene(rootFile, restricted), /symlink escapes/);
  }
  for (const asset of ['https://invalid.example/x.usda', 'C:/outside.usda', '/outside.usda']) {
    await writeFile(rootFile, `#usda 1.0\n(subLayers = [@${asset}@])\n`);
    await assert.rejects(loadScene(rootFile, restricted), /unsupported asset identifier/);
  }
  assert.notEqual(run('inspect-file', rootFile).status, 0);
  assert.notEqual(run('flatten', 'examples/mesh.json').status, 0);
  assert.notEqual(run('inspect', 'missing.json').status, 0);
  assert.notEqual(run('inspect', 'examples/mesh.json', '--unknown', 'x').status, 0);
  console.log('PASS file/bundle parity, flattening, CLI failures and asset-root boundaries');
} finally {
  await rm(workspace, {recursive: true, force: true});
}
