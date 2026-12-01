///|
#derive(Eq, @debug.Debug)
pub struct Reference {
  asset : String
  prim_path : PrimPath?
  anchored : Bool
}

///|
pub fn Reference::new(
  asset : String,
  prim_path? : String,
) -> Reference raise UsdError {
  let path = prim_path.map(p => PrimPath::parse(p))
  if path is Some(p) && p.is_root() {
    raise InvalidPath("reference target must name a prim")
  }
  if asset.is_empty() && path is None {
    raise CompositionError("internal reference requires a target prim")
  }
  { asset, prim_path: path, anchored: false, }
}

///|
pub fn Reference::asset(self : Reference) -> String {
  self.asset
}

///|
pub fn Reference::prim_path(self : Reference) -> PrimPath? {
  self.prim_path
}

///|
#derive(Eq, @debug.Debug)
pub struct ReferenceListOp {
  explicit : Array[Reference]?
  prepended : Array[Reference]
  appended : Array[Reference]
  deleted : Array[Reference]
}

///|
pub fn ReferenceListOp::new(
  explicit? : Array[Reference],
  prepended~ : Array[Reference] = [],
  appended~ : Array[Reference] = [],
  deleted~ : Array[Reference] = [],
) -> ReferenceListOp raise UsdError {
  if explicit is Some(_) &&
    (!prepended.is_empty() || !appended.is_empty() || !deleted.is_empty()) {
    raise CompositionError(
      "explicit references cannot be mixed with list edits in one opinion",
    )
  }
  let lists = [prepended, appended, deleted]
  if explicit is Some(xs) {
    lists.push(xs)
  }
  for xs in lists {
    let seen = []
    for item in xs {
      if seen.contains(item) {
        raise CompositionError("duplicate reference in list opinion")
      }
      seen.push(item)
    }
  }
  {
    explicit: explicit.map(xs => xs.copy()),
    prepended: prepended.copy(),
    appended: appended.copy(),
    deleted: deleted.copy(),
  }
}

///|
fn ReferenceListOp::copy(self : ReferenceListOp) -> ReferenceListOp {
  {
    explicit: self.explicit.map(xs => xs.copy()),
    prepended: self.prepended.copy(),
    appended: self.appended.copy(),
    deleted: self.deleted.copy(),
  }
}

///|
pub fn PrimSpec::set_references(
  self : PrimSpec,
  opinion : ReferenceListOp,
) -> Unit {
  self.reference_ops = [opinion.copy()]
}

///|
pub fn PrimSpec::references(self : PrimSpec) -> Array[Reference] {
  let mut items = []
  for op in self.reference_ops {
    if op.explicit is Some(xs) {
      items = xs.copy()
    }
    items = items.filter(x => {
      !op.deleted.contains(x) &&
      !op.prepended.contains(x) &&
      !op.appended.contains(x)
    })
    items = op.prepended + items + op.appended
  }
  items
}

///|
fn anchor_prim_references(
  prim : PrimSpec,
  owner : String,
) -> PrimSpec raise UsdError {
  fn anchor(r : Reference) -> Reference raise UsdError {
    if r.asset.is_empty() || r.anchored {
      r
    } else {
      { ..r, asset: resolve_identifier(owner, r.asset), anchored: true, }
    }
  }
  let result = prim.copy()
  result.reference_ops = prim.reference_ops.map(op => {
    explicit: op.explicit.map(xs => xs.map(anchor)),
    prepended: op.prepended.map(anchor),
    appended: op.appended.map(anchor),
    deleted: op.deleted.map(anchor),
  })
  result
}

///|
fn remap_target(
  target : String,
  from : PrimPath,
  to : PrimPath,
) -> String raise UsdError {
  let parts = target.split(".").to_array()
  let path = PrimPath::parse(parts[0].to_owned())
  if !from.contains(path) {
    raise Unsupported(
      "reference relationship target outside its imported subtree: " + target,
    )
  }
  path.replace_prefix(from, to).to_string() +
  (if parts.length() == 2 { "." + parts[1].to_owned() } else { "" })
}

///|
fn remap_prim(
  prim : PrimSpec,
  from : PrimPath,
  to : PrimPath,
) -> PrimSpec raise UsdError {
  let result = { ..prim.copy(), path: prim.path.replace_prefix(from, to), }
  for name, layer in prim.variants {
    let mapped = Layer::new(layer.identifier)
    for path in layer.prim_paths() {
      mapped.add_prim(remap_prim(layer.prims[path], from, to))
    }
    result.variants[name] = mapped
  }
  for name, targets in prim.relationships {
    result.relationships[name] = targets.map(t => remap_target(t, from, to))
  }
  result
}

///|
fn reference_target(
  layer : Layer,
  reference : Reference,
) -> PrimPath raise UsdError {
  if reference.prim_path is Some(path) {
    return path
  }
  guard layer.metadata.get("defaultPrim") is Some(StringValue(name)) else {
    raise CompositionError(
      "reference has no target or defaultPrim: " + layer.identifier,
    )
  }
  PrimPath::root().child(name)
}

///|
fn expand_subtree(
  store : LayerStore,
  source : Layer,
  root : PrimPath,
  chain : Array[String],
  cache : Map[String, Layer],
  max_depth : Int32,
  max_prims : Int32,
  selections~ : Map[String, (String, String)] = Map([]),
  children~ : Map[String, Array[String]] = Map([]),
  catalog~ : Map[String, PrimSpec] = Map([]),
  fallbacks~ : Map[String, PrimSpec] = Map([]),
) -> Layer raise UsdError {
  let key = source.identifier + "#" + root.text
  if chain.contains(key) {
    raise CompositionError("reference cycle: " + (chain + [key]).join(" -> "))
  }
  if chain.length() >= max_depth {
    raise LimitExceeded("reference expansion depth")
  }
  let next = chain + [key]
  let result = Layer::new(source.identifier)
  let fallbacks = fallbacks.map((_, prim) => prim)
  let mut effective = source
  let mut expanded_variant = false
  if !root.is_root() {
    guard source.prims.get(root.text) is Some(authored) else {
      raise CompositionError("missing reference target: " + key)
    }
    if authored.metadata.get("active") == Some(BoolValue(false)) {
      raise Unsupported("inactive prim composition: " + root.text)
    }
    if authored.metadata.get("instanceable") == Some(BoolValue(true)) {
      raise Unsupported("scene instancing: " + root.text)
    }
    let refs = authored.references()
    let choice = match selections.get(root.text) {
      Some((set, choice)) if authored.variant_set == Some(set) => Some(choice)
      _ => authored.variant_selection
    }
    let mut i = refs.length()
    while i > 0 {
      i -= 1
      let reference = refs[i]
      let id = if reference.asset.is_empty() {
        source.identifier
      } else {
        reference.asset
      }
      let target_layer = compose_stack(
        store,
        id,
        [],
        cache,
        max_depth,
        max_prims,
      )
      let target = reference_target(target_layer, reference)
      let overrides = Map([])
      for _, prim in source.prims {
        if root.contains(prim.path) &&
          prim.variant_set is Some(set) &&
          prim.variant_selection is Some(choice) {
          overrides[prim.path.replace_prefix(root, target).text] = (set, choice)
        }
      }
      for path, selection in selections {
        let path = PrimPath::parse(path)
        if root.contains(path) {
          overrides[path.replace_prefix(root, target).text] = selection
        }
      }
      let imported = expand_subtree(
        store,
        target_layer,
        target,
        next,
        cache,
        max_depth,
        max_prims,
        selections=overrides,
      )
      let mapped = Layer::new(source.identifier)
      for path in imported.prim_paths() {
        let prim = remap_prim(imported.prims[path], target, root)
        mapped.add_prim(prim)
      }
      merge_layer_prims(result, mapped, max_prims)
    }
    if fallbacks.get(root.text) is Some(opinion) {
      result.prims[root.text] = match result.prims.get(root.text) {
        Some(weak) => merge_prim(weak, opinion)
        None => opinion.copy()
      }
    }
    if choice is Some(choice) && choice != "" {
      if authored.variants.get(choice) is Some(patch) {
        merge_layer_prims(result, patch, max_prims)
        effective = source.copy()
        expanded_variant = true
        for path, opinion in patch.prims {
          if !effective.prims.contains(path) {
            effective.add_prim(PrimSpec::new(path, Over))
          }
          fallbacks[path] = match fallbacks.get(path) {
            Some(weak) => merge_prim(weak, opinion)
            None => opinion.copy()
          }
        }
      } else if authored.variant_set is Some(set) {
        let available = match result.prims.get(root.text) {
          Some(prim) => Some(prim)
          None => catalog.get(root.text)
        }
        if !(available is Some(p) &&
          p.variant_set == Some(set) &&
          p.variants.contains(choice)) {
          raise CompositionError(
            "unknown variant " + set + "=" + choice + " at " + root.text,
          )
        }
      }
    }
    let authored = {
      ..authored.copy(),
      reference_ops: [],
      variant_selection: choice,
    }
    result.prims[root.text] = match result.prims.get(root.text) {
      Some(weak) => merge_prim(weak, authored)
      None => authored
    }
  }
  let catalog = catalog.map((_, prim) => prim)
  for path, prim in result.prims {
    if prim.variant_set is Some(_) {
      catalog[path] = prim
    }
  }
  let children = if children.is_empty() || expanded_variant {
    child_index(effective)
  } else {
    children
  }
  for path in children.get(root.text).unwrap_or([]) {
    let prim = effective.prims[path]
    if prim.path.parent() == Some(root) {
      let child = expand_subtree(
        store,
        effective,
        prim.path,
        next,
        cache,
        max_depth,
        max_prims,
        selections~,
        children~,
        catalog~,
        fallbacks~,
      )
      merge_layer_prims(result, child, max_prims)
    }
  }
  result
}

///|
fn write_references(items : Array[Reference]) -> String raise UsdError {
  let values = items.map(r => {
    let asset = if r.asset.is_empty() {
      ""
    } else {
      write_value(AssetValue(r.asset), 0)
    }
    let target = match r.prim_path {
      Some(path) => "<" + path.text + ">"
      None => ""
    }
    asset + target
  })
  "[" + values.join(", ") + "]"
}

///|
fn reference_metadata(
  prim : PrimSpec,
) -> Array[(String, String)] raise UsdError {
  let entries = []
  if prim.reference_ops.length() > 1 {
    entries.push(("references", write_references(prim.references())))
  } else if prim.reference_ops.length() == 1 {
    let op = prim.reference_ops[0]
    if op.explicit is Some(xs) {
      entries.push(("references", write_references(xs)))
    }
    if !op.prepended.is_empty() {
      entries.push(("prepend references", write_references(op.prepended)))
    }
    if !op.appended.is_empty() {
      entries.push(("append references", write_references(op.appended)))
    }
    if !op.deleted.is_empty() {
      entries.push(("delete references", write_references(op.deleted)))
    }
  }
  entries
}

///|
fn Parser::reference(self : Parser) -> Reference raise UsdError {
  let asset = match self.current().kind {
    AssetToken(asset) => {
      self.index += 1
      asset
    }
    PathToken(_) => ""
    _ => raise self.error("expected @asset@ or </Prim> reference")
  }
  let prim_path = match self.current().kind {
    PathToken(path) => {
      self.index += 1
      Some(path)
    }
    _ => None
  }
  if self.current().kind == Symbol('(') {
    raise Unsupported("reference layer offsets and custom data")
  }
  Reference::new(asset, prim_path?)
}

///|
fn Parser::reference_list(self : Parser) -> Array[Reference] raise UsdError {
  if self.take_word("None") {
    return []
  }
  if !self.symbol('[') {
    return [self.reference()]
  }
  let items = []
  if !self.symbol(']') {
    while true {
      items.push(self.reference())
      if self.symbol(']') {
        break
      }
      self.expect_symbol(',')
      if self.symbol(']') {
        break
      }
    }
  }
  items
}
