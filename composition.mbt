///|
/// Explicit, in-memory asset resolver. Adding a layer takes an owned snapshot.
#derive(@debug.Debug)
pub struct LayerStore {
  layers : Map[String, Layer]
}

///|
pub fn LayerStore::new() -> LayerStore {
  { layers: Map([]), }
}

///|
fn normalize_identifier(id : String) -> String raise UsdError {
  if id.is_empty() ||
    id.contains("\\") ||
    id.contains(":") ||
    id.contains("#") ||
    id.contains("?") {
    raise CompositionError("unsupported layer identifier: " + id)
  }
  let parts = []
  for part in id.split("/") {
    let part = part.to_owned()
    if part == "" || part == "." {
      continue
    }
    if part == ".." {
      if parts.is_empty() {
        raise CompositionError("asset escapes store root: " + id)
      }
      parts.pop() |> ignore
    } else {
      parts.push(part)
    }
  }
  if parts.is_empty() {
    raise CompositionError("empty normalized layer identifier")
  }
  (if id.has_prefix("/") { "/" } else { "" }) + parts.join("/")
}

///|
fn resolve_identifier(owner : String, asset : String) -> String raise UsdError {
  if asset.has_prefix("/") {
    return normalize_identifier(asset)
  }
  let mut slash = -1
  for i in 0..<owner.length() {
    if owner[i] == 0x2f {
      slash = i
    }
  }
  normalize_identifier(
    if slash < 0 {
      asset
    } else {
      owner[:slash + 1].to_owned() + asset
    },
  )
}

///|
pub fn LayerStore::add(self : LayerStore, layer : Layer) -> Unit raise UsdError {
  let id = normalize_identifier(layer.identifier)
  self.layers[id] = { ..layer.copy(), identifier: id, }
}

///|
pub fn LayerStore::contains(self : LayerStore, identifier : String) -> Bool {
  self.layers.contains(identifier)
}

///|
fn merge_value(weak : Value, strong : Value) -> Value {
  match (weak, strong) {
    (DictionaryValue(a), DictionaryValue(b)) => {
      let values = Map([])
      for key, value in a {
        values[key] = value.copy()
      }
      for key, value in b {
        values[key] = match values.get(key) {
          Some(previous) => merge_value(previous, value)
          None => value.copy()
        }
      }
      DictionaryValue(values)
    }
    _ => strong.copy()
  }
}

///|
fn merge_prim(weak : PrimSpec, strong : PrimSpec) -> PrimSpec raise UsdError {
  let result = weak.copy()
  if strong.variant_set is Some(name) {
    result.declare_variant_set(name)
    result.variant_declared = weak.variant_declared || strong.variant_declared
  }
  if strong.variant_selection is Some(choice) {
    result.variant_selection = Some(choice)
  }
  for name, layer in strong.variants {
    if result.variants.get(name) is Some(previous) {
      merge_layer_prims(previous, layer, 100000)
    } else {
      result.variants[name] = layer.copy()
    }
  }
  result.reference_ops = weak.reference_ops.map(op => op.copy()) +
    strong.reference_ops.map(op => op.copy())
  if strong.specifier != Over {
    result.specifier = strong.specifier
  }
  if strong.type_name is Some(_) {
    result.type_name = strong.type_name
  }
  for name, value in strong.metadata {
    result.metadata[name] = match result.metadata.get(name) {
      Some(previous) => merge_value(previous, value)
      None => value.copy()
    }
  }
  for name, attr in strong.attributes {
    if result.relationships.contains(name) {
      raise CompositionError(
        "property kind conflict at " + strong.path.text + "." + name,
      )
    }
    result.attributes[name] = match result.attributes.get(name) {
      Some(previous) => {
        if previous.type_name != attr.type_name {
          raise CompositionError(
            "attribute type conflict at " + strong.path.text + "." + name,
          )
        }
        let metadata = previous.metadata.map((_, v) => v.copy())
        for key, value in attr.metadata {
          metadata[key] = value.copy()
        }
        {
          ..attr.copy(),
          metadata,
          default_value: match attr.default_value {
            Some(value) => Some(value.copy())
            None => previous.default_value.map(v => v.copy())
          },
          samples: if !attr.samples.is_empty() {
            attr.samples.map(x => (x.0, x.1.copy()))
          } else if attr.default_value is Some(_) {
            []
          } else {
            previous.samples.map(x => (x.0, x.1.copy()))
          },
          samples_authored: attr.samples_authored || previous.samples_authored,
        }
      }
      None => attr.copy()
    }
  }
  for name, targets in strong.relationships {
    if result.attributes.contains(name) {
      raise CompositionError(
        "property kind conflict at " + strong.path.text + "." + name,
      )
    }
    result.relationships[name] = targets.copy()
  }
  result
}

///|
fn merge_layer_prims(
  target : Layer,
  strong : Layer,
  max_prims : Int32,
) -> Unit raise UsdError {
  for path in strong.prim_paths() {
    let prim = strong.prims[path]
    target.prims[path] = match target.prims.get(path) {
      Some(weak) => merge_prim(weak, prim)
      None => prim.copy()
    }
    if target.prims.length() > max_prims {
      raise LimitExceeded("composed prim count")
    }
  }
}

///|
fn compose_stack(
  store : LayerStore,
  id : String,
  stack : Array[String],
  cache : Map[String, Layer],
  max_depth : Int32,
  max_prims : Int32,
) -> Layer raise UsdError {
  if stack.contains(id) {
    raise CompositionError("sublayer cycle: " + (stack + [id]).join(" -> "))
  }
  if stack.length() >= max_depth {
    raise LimitExceeded("composition depth")
  }
  if cache.get(id) is Some(layer) {
    return layer
  }
  guard store.layers.get(id) is Some(source) else {
    raise CompositionError("missing layer: " + id)
  }
  let result = Layer::new(id)
  let chain = stack.copy()
  chain.push(id)
  let mut i = source.sublayers.length()
  while i > 0 {
    i -= 1
    let child_id = resolve_identifier(id, source.sublayers[i])
    let child = compose_stack(
      store, child_id, chain, cache, max_depth, max_prims,
    )
    merge_layer_prims(result, child, max_prims)
  }
  let authored = Layer::new(id)
  for path in source.prim_paths() {
    authored.add_prim(anchor_prim_references(source.prims[path], id))
  }
  merge_layer_prims(result, authored, max_prims)
  // Layer metadata is supplied by this layer-stack's root, not by sublayers.
  for key, value in source.metadata {
    result.metadata[key] = value.copy()
  }
  cache[id] = result
  result
}

///|
/// Immutable composed scene snapshot. Query handles are copied on return.
#derive(@debug.Debug)
pub struct Stage {
  layer : Layer
}

///|
pub fn compose(
  store : LayerStore,
  root_identifier : String,
  max_depth~ : Int32 = 128,
  max_prims~ : Int32 = 100000,
) -> Stage raise UsdError {
  if max_depth < 1 || max_depth > 512 || max_prims < 1 {
    raise LimitExceeded("invalid composition budget")
  }
  let id = normalize_identifier(root_identifier)
  let cache = Map([])
  let stack = compose_stack(store, id, [], cache, max_depth, max_prims)
  let layer = expand_subtree(
    store,
    stack,
    PrimPath::root(),
    [],
    cache,
    max_depth,
    max_prims,
  )
  for key, value in stack.metadata {
    layer.metadata[key] = value.copy()
  }
  for _, prim in layer.prims {
    prim.variants.clear()
    prim.variant_set = None
    prim.variant_selection = None
    prim.variant_declared = false
  }
  { layer, }
}

///|
pub fn Stage::prim(self : Stage, path : String) -> PrimSpec? {
  self.layer.prims.get(path).map(p => p.copy())
}

///|
pub fn Stage::prim_paths(self : Stage) -> Array[String] {
  self.layer.prim_paths()
}

///|
pub fn Stage::metadata(self : Stage, name : String) -> Value? {
  self.layer.metadata(name)
}

///|
pub fn Stage::attribute_value(
  self : Stage,
  path : String,
  name : String,
) -> Value? {
  match self.layer.prims.get(path) {
    Some(prim) =>
      match prim.attributes.get(name) {
        Some(attr) =>
          match attr.default_value {
            Some(ValueBlock) | None => None
            Some(value) => Some(value.copy())
          }
        None => None
      }
    None => None
  }
}

///|
pub fn Stage::to_layer(
  self : Stage,
  identifier : String,
) -> Layer raise UsdError {
  if identifier.is_empty() {
    raise CompositionError("empty layer identifier")
  }
  { ..self.layer.copy(), identifier, }
}
