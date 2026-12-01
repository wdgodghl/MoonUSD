import { readFile, realpath, stat } from 'node:fs/promises';
import path from 'node:path';
import { layerDependencies } from '../_build/js/release/build/api/api.js';

const contained = (root, candidate) => {
  const relative = path.relative(root, candidate);
  return relative === '' || (!relative.startsWith(`..${path.sep}`) && relative !== '..' && !path.isAbsolute(relative));
};

export async function loadScene(rootFile, assetRoot) {
  if (!assetRoot) throw new Error('--asset-root is required for USDA files');
  const root = await realpath(assetRoot);
  const lexicalRoot = path.resolve(assetRoot);
  const layers = {};
  let totalBytes = 0;
  async function load(file) {
    const absolute = path.resolve(file);
    if (!contained(lexicalRoot, absolute)) throw new Error('asset escapes asset root');
    const canonical = await realpath(absolute);
    if (!contained(root, canonical)) throw new Error('symlink escapes asset root');
    // Reject symlink aliases to keep logical identifiers stable across platforms.
    const logicalPath = path.relative(lexicalRoot, absolute);
    const canonicalPath = path.relative(root, canonical);
    const samePath = process.platform === 'win32' ? logicalPath.toLowerCase() === canonicalPath.toLowerCase() : logicalPath === canonicalPath;
    if (!samePath) throw new Error('symlink or noncanonical asset path is unsupported');
    const id = logicalPath.split(path.sep).join('/');
    if (Object.hasOwn(layers, id)) return id;
    if (Object.keys(layers).length >= 1024) throw new Error('layer count limit exceeded');
    const info = await stat(absolute);
    if (!info.isFile() || info.size > 8_000_000) throw new Error('asset is not a bounded regular file');
    totalBytes += info.size;
    if (totalBytes > 64_000_000) throw new Error('total asset byte limit exceeded');
    const source = await readFile(absolute, 'utf8');
    const parsed = JSON.parse(layerDependencies(id, source));
    if (parsed.error) throw new Error(parsed.error);
    layers[id] = source;
    for (const asset of parsed.assets) {
      if (!asset || /[\\:#?\u0000]/.test(asset) || asset.startsWith('/') || path.isAbsolute(asset)) {
        throw new Error(`unsupported asset identifier: ${asset}`);
      }
      try {
        await load(path.resolve(path.dirname(absolute), asset));
      } catch (error) {
        // A removed reference may name an absent asset. The MoonBit composer
        // diagnoses missing layers only when an effective composition arc uses them.
        if (error.code !== 'ENOENT') throw error;
      }
    }
    return id;
  }
  const id = await load(path.resolve(rootFile));
  return { root: id, layers };
}
