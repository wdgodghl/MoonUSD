///|
pub fn PrimSpec::declare_variant_set(
  self : PrimSpec,
  name : String,
) -> Unit raise UsdError {
  if !valid_identifier(name) {
    raise InvalidPath(name)
  }
  if self.variant_set is Some(previous) && previous != name {
    raise Unsupported("multiple variant sets at " + self.path.text)
  }
  self.variant_set = Some(name)
  self.variant_declared = true
}

///|
pub fn PrimSpec::select_variant(
  self : PrimSpec,
  set : String,
  choice : String,
) -> Unit raise UsdError {
  if choice != "" && !valid_identifier(choice) {
    raise InvalidPath(choice)
  }
  let declared = self.variant_declared
  self.declare_variant_set(set)
  self.variant_declared = declared
  self.variant_selection = Some(choice)
}

///|
pub fn PrimSpec::variant_set_name(self : PrimSpec) -> String? {
  self.variant_set
}

///|
pub fn PrimSpec::variant_selection(self : PrimSpec) -> String? {
  self.variant_selection
}

///|
pub fn PrimSpec::variant_names(self : PrimSpec) -> Array[String] {
  let names = self.variants.keys().to_array()
  names.sort_by(String::lexical_compare)
  names
}

///|
pub fn PrimSpec::set_variant(
  self : PrimSpec,
  set : String,
  choice : String,
  opinions : Layer,
) -> Unit raise UsdError {
  if !valid_identifier(choice) {
    raise InvalidPath(choice)
  }
  if !opinions.sublayers.is_empty() || !opinions.metadata.is_empty() {
    raise Unsupported("layer arcs or metadata inside variant")
  }
  if !opinions.prims.contains(self.path.text) {
    raise InvalidPath("variant must contain its owner prim: " + self.path.text)
  }
  for path, prim in opinions.prims {
    if !self.path.contains(prim.path) {
      raise InvalidPath("variant opinion outside owner: " + path)
    }
    if prim.variant_set is Some(_) || !prim.reference_ops.is_empty() {
      raise Unsupported(
        "nested variants or composition arcs inside variant: " + path,
      )
    }
    let parent = prim.path.parent().unwrap()
    if prim.path != self.path && !opinions.prims.contains(parent.text) {
      raise InvalidPath("missing variant parent: " + path)
    }
  }
  let snapshot = opinions.copy()
  self.declare_variant_set(set)
  self.variants[choice] = snapshot
}

///|
pub fn PrimSpec::variant(self : PrimSpec, choice : String) -> Layer? {
  self.variants.get(choice).map(layer => layer.copy())
}

///|
fn Parser::variant_set(
  self : Parser,
  owner : PrimSpec,
  depth : Int32,
) -> Unit raise UsdError {
  if depth > self.max_depth {
    raise LimitExceeded("variant nesting")
  }
  self.word() |> ignore
  let set = self.quoted()
  owner.declare_variant_set(set)
  self.expect_symbol('=')
  self.expect_symbol('{')
  while !self.symbol('}') {
    let choice = self.quoted()
    if owner.variants.contains(choice) {
      raise self.error("duplicate variant: " + choice)
    }
    let layer = Layer::new("variant")
    let root = PrimSpec::new(owner.path.text, Over)
    layer.add_prim(root)
    self.expect_symbol('{')
    while !self.symbol('}') {
      match self.current().kind {
        Word("def" | "over" | "class") =>
          self.prim(layer, owner.path, depth + 1)
        Word("variantSet") => raise Unsupported("nested variants")
        End => raise self.error("unterminated variant")
        _ => self.property(root)
      }
    }
    owner.set_variant(set, choice, layer)
  }
}

///|
fn variant_metadata(prim : PrimSpec) -> Array[(String, String)] raise UsdError {
  let entries = []
  if prim.variant_set is Some(set) {
    if prim.variant_declared {
      entries.push(("prepend variantSets", quote_usda(set)))
    }
    if prim.variant_selection is Some(choice) {
      entries.push(
        ("variants", "{ string " + set + " = " + quote_usda(choice) + " }"),
      )
    }
  }
  entries
}

///|
fn write_variants(
  prim : PrimSpec,
  depth : Int32,
  out : StringBuilder,
) -> Unit raise UsdError {
  if prim.variants.is_empty() {
    return
  }
  let indent = String::make(depth * 4, ' ')
  out.write_string(
    indent + "variantSet " + quote_usda(prim.variant_set.unwrap()) + " = {\n",
  )
  for choice in prim.variant_names() {
    out.write_string(indent + "    " + quote_usda(choice) + " {\n")
    let layer = prim.variants[choice]
    let root = layer.prims[prim.path.text]
    write_properties(root, depth + 2, out)
    for path in layer.prim_paths() {
      let child = layer.prims[path]
      if child.path.parent() == Some(prim.path) {
        write_prim(layer, child, depth + 2, out)
      }
    }
    out.write_string(indent + "    }\n")
  }
  out.write_string(indent + "}\n")
}
