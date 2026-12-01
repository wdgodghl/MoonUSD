///|
/// Authored dependencies, before composition; the host chooses how to load them.
pub fn Layer::dependencies(self : Layer) -> Array[String] {
  let assets = self.sublayers.copy()
  for _, prim in self.prims {
    // All opinions matter to validation and reproducible dependency loading.
    for op in prim.reference_ops {
      let refs = op.explicit.unwrap_or([]) +
        op.prepended +
        op.appended +
        op.deleted
      for reference in refs {
        if !reference.asset.is_empty() && !assets.contains(reference.asset) {
          assets.push(reference.asset)
        }
      }
    }
  }
  assets.sort_by(String::lexical_compare)
  assets
}
