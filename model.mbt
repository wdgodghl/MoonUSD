///|
#derive(Eq, @debug.Debug)
pub(all) enum Specifier {
  Def
  Over
  Class
}

///|
#derive(Eq, @debug.Debug)
pub struct Attribute {
  name : String
  type_name : String
  mut default_value : Value?
  custom : Bool
  uniform : Bool
  samples : Array[(Double, Value)]
  mut samples_authored : Bool
  metadata : Map[String, Value]
}

///|
pub fn Attribute::new(
  name : String,
  type_name : String,
  value? : Value,
  custom~ : Bool = false,
  uniform~ : Bool = false,
) -> Attribute raise UsdError {
  if !valid_property_name(name) {
    raise InvalidPath(name)
  }
  if !supported_type(type_name) {
    raise Unsupported("attribute type: " + type_name)
  }
  if value is Some(v) {
    v.validate(type_name)
  }
  {
    name,
    type_name,
    default_value: value.map(v => v.normalized(type_name)),
    custom,
    uniform,
    samples: [],
    samples_authored: false,
    metadata: Map([]),
  }
}

///|
pub fn Attribute::name(self : Attribute) -> String {
  self.name
}

///|
pub fn Attribute::type_name(self : Attribute) -> String {
  self.type_name
}

///|
pub fn Attribute::default_value(self : Attribute) -> Value? {
  self.default_value.map(v => v.copy())
}

///|
pub fn Attribute::set_default(
  self : Attribute,
  value : Value,
) -> Unit raise UsdError {
  self.default_value = Some(value.normalized(self.type_name))
}

///|
pub fn Attribute::copy(self : Attribute) -> Attribute {
  {
    ..self,
    default_value: self.default_value.map(v => v.copy()),
    samples: self.samples.map(x => (x.0, x.1.copy())),
    metadata: self.metadata.map((_, v) => v.copy()),
  }
}

///|
#derive(Eq, @debug.Debug)
pub struct PrimSpec {
  path : PrimPath
  mut specifier : Specifier
  mut type_name : String?
  attributes : Map[String, Attribute]
  relationships : Map[String, Array[String]]
  metadata : Map[String, Value]
  mut reference_ops : Array[ReferenceListOp]
  mut variant_set : String?
  mut variant_selection : String?
  mut variant_declared : Bool
  variants : Map[String, Layer]
}

///|
pub fn PrimSpec::new(
  path : String,
  specifier : Specifier,
  type_name? : String,
) -> PrimSpec raise UsdError {
  let path = PrimPath::parse(path)
  if path.is_root() {
    raise InvalidPath("a pseudo-root cannot have a prim spec")
  }
  if type_name is Some(name) && !valid_identifier(name) {
    raise InvalidPath(name)
  }
  {
    path,
    specifier,
    type_name,
    attributes: Map([]),
    relationships: Map([]),
    metadata: Map([]),
    reference_ops: [],
    variant_set: None,
    variant_selection: None,
    variant_declared: false,
    variants: Map([]),
  }
}

///|
pub fn PrimSpec::path(self : PrimSpec) -> PrimPath {
  self.path
}

///|
pub fn PrimSpec::specifier(self : PrimSpec) -> Specifier {
  self.specifier
}

///|
pub fn PrimSpec::type_name(self : PrimSpec) -> String? {
  self.type_name
}

///|
pub fn PrimSpec::attribute(self : PrimSpec, name : String) -> Attribute? {
  self.attributes.get(name)
}

///|
pub fn PrimSpec::attribute_names(self : PrimSpec) -> Array[String] {
  let names = self.attributes.keys().to_array()
  names.sort_by(String::lexical_compare)
  names
}

///|
pub fn PrimSpec::set_attribute(
  self : PrimSpec,
  attribute : Attribute,
) -> Unit raise UsdError {
  if self.relationships.contains(attribute.name) {
    raise TypeMismatch(
      "relationship already uses property name: " + attribute.name,
    )
  }
  self.attributes[attribute.name] = attribute.copy()
}

///|
fn valid_target(target : String) -> Bool {
  let parts = target.split(".").to_array()
  if parts.length() > 2 {
    return false
  }
  let prim_valid = try {
    PrimPath::parse(parts[0].to_owned()) |> ignore
    true
  } catch {
    _ => false
  }
  prim_valid &&
  (parts.length() == 1 || valid_property_name(parts[1].to_owned()))
}

///|
pub fn PrimSpec::set_relationship(
  self : PrimSpec,
  name : String,
  targets : Array[String],
) -> Unit raise UsdError {
  if !valid_property_name(name) {
    raise InvalidPath(name)
  }
  if self.attributes.contains(name) {
    raise TypeMismatch("attribute already uses property name: " + name)
  }
  for target in targets {
    if !valid_target(target) {
      raise InvalidPath(target)
    }
  }
  self.relationships[name] = targets.copy()
}

///|
pub fn PrimSpec::relationship(self : PrimSpec, name : String) -> Array[String]? {
  self.relationships.get(name).map(xs => xs.copy())
}

///|
pub fn PrimSpec::relationship_names(self : PrimSpec) -> Array[String] {
  let names = self.relationships.keys().to_array()
  names.sort_by(String::lexical_compare)
  names
}

///|
pub fn PrimSpec::set_metadata(
  self : PrimSpec,
  name : String,
  value : Value,
) -> Unit raise UsdError {
  self.metadata[name] = metadata_value(name, value, false)
}

///|
pub fn PrimSpec::metadata(self : PrimSpec, name : String) -> Value? {
  self.metadata.get(name).map(v => v.copy())
}

///|
pub fn PrimSpec::copy(self : PrimSpec) -> PrimSpec {
  let attributes = Map([])
  for name, attr in self.attributes {
    attributes[name] = attr.copy()
  }
  let relationships = Map([])
  for name, targets in self.relationships {
    relationships[name] = targets.copy()
  }
  let metadata = Map([])
  for name, value in self.metadata {
    metadata[name] = value.copy()
  }
  {
    ..self,
    attributes,
    relationships,
    metadata,
    reference_ops: self.reference_ops.map(op => op.copy()),
    variants: self.variants.map((_, layer) => layer.copy()),
  }
}

///|
#derive(Eq, @debug.Debug)
pub struct Layer {
  identifier : String
  prims : Map[String, PrimSpec]
  metadata : Map[String, Value]
  sublayers : Array[String]
}

///|
pub fn Layer::new(identifier : String) -> Layer raise UsdError {
  if identifier.is_empty() {
    raise CompositionError("layer identifier must not be empty")
  }
  { identifier, prims: Map([]), metadata: Map([]), sublayers: [], }
}

///|
pub fn Layer::identifier(self : Layer) -> String {
  self.identifier
}

///|
pub fn Layer::prim(self : Layer, path : String) -> PrimSpec? {
  self.prims.get(path)
}

///|
pub fn Layer::prim_paths(self : Layer) -> Array[String] {
  let paths = self.prims.keys().to_array()
  paths.sort_by(String::lexical_compare)
  paths
}

///|
pub fn Layer::add_prim(self : Layer, prim : PrimSpec) -> Unit {
  self.prims[prim.path.text] = prim
}

///|
/// Defines a prim and any missing ancestors, returning a live authoring handle.
pub fn Layer::define_prim(
  self : Layer,
  path : String,
  type_name? : String,
) -> PrimSpec raise UsdError {
  let prim = PrimSpec::new(path, Def, type_name?)
  let mut parent = prim.path.parent()
  while parent is Some(path) && !path.is_root() {
    if !self.prims.contains(path.text) {
      self.add_prim(PrimSpec::new(path.text, Def))
    }
    parent = path.parent()
  }
  if self.prims.get(path) is Some(existing) {
    existing.specifier = Def
    if type_name is Some(_) {
      existing.type_name = type_name
    }
    return existing
  }
  self.add_prim(prim)
  prim
}

///|
pub fn Layer::set_metadata(
  self : Layer,
  name : String,
  value : Value,
) -> Unit raise UsdError {
  self.metadata[name] = metadata_value(name, value, true)
}

///|
pub fn Layer::metadata(self : Layer, name : String) -> Value? {
  self.metadata.get(name).map(v => v.copy())
}

///|
pub fn Layer::add_sublayer(self : Layer, asset : String) -> Unit raise UsdError {
  if asset.is_empty() {
    raise CompositionError("sublayer identifier must not be empty")
  }
  self.sublayers.push(asset)
}

///|
pub fn Layer::sublayers(self : Layer) -> Array[String] {
  self.sublayers.copy()
}

///|
pub fn Layer::copy(self : Layer) -> Layer {
  let prims = Map([])
  for path, prim in self.prims {
    prims[path] = prim.copy()
  }
  let metadata = Map([])
  for key, value in self.metadata {
    metadata[key] = value.copy()
  }
  { ..self, prims, metadata, sublayers: self.sublayers.copy(), }
}
