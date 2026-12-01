///|
fn quote_usda(text : String) -> String raise UsdError {
  let out = StringBuilder()
  out.write_char('"')
  for c in text.to_array() {
    match c {
      '"' => out.write_string("\\\"")
      '\\' => out.write_string("\\\\")
      '\n' => out.write_string("\\n")
      '\r' => out.write_string("\\r")
      '\t' => out.write_string("\\t")
      _ => {
        if c.to_int() < 32 {
          raise Unsupported("control character in USDA string")
        }
        out.write_char(c)
      }
    }
  }
  out.write_char('"')
  out.to_string()
}

///|
fn value_type(value : Value) -> String raise UsdError {
  match value {
    BoolValue(_) => "bool"
    IntValue(_) => "int64"
    FloatValue(_) => "double"
    StringValue(_) => "string"
    TokenValue(_) => "token"
    AssetValue(_) => "asset"
    TupleValue(xs) if xs.length() >= 2 && xs.length() <= 4 =>
      "double" + xs.length().to_string()
    ArrayValue(xs) => {
      let inner = if xs.is_empty() { "token" } else { value_type(xs[0]) }
      let name = inner + "[]"
      value.validate(name)
      name
    }
    DictionaryValue(_) => "dictionary"
    _ => raise Unsupported("untyped value in metadata dictionary")
  }
}

///|
fn write_value(value : Value, depth : Int32) -> String raise UsdError {
  if depth > 128 {
    raise LimitExceeded("USDA writer nesting")
  }
  match value {
    BoolValue(x) => if x { "true" } else { "false" }
    IntValue(x) => x.to_string()
    FloatValue(x) => {
      if !x.is_finite() {
        raise TypeMismatch("non-finite number")
      }
      x.to_string()
    }
    StringValue(x) | TokenValue(x) => quote_usda(x)
    AssetValue(x) => {
      if x.contains("@") || x.contains("\n") || x.contains("\r") {
        raise Unsupported("asset path needs triple-@ encoding")
      }
      "@" + x + "@"
    }
    PathValue(x) => {
      if !valid_target(x) {
        raise InvalidPath(x)
      }
      "<" + x + ">"
    }
    TupleValue(xs) => {
      let values = xs.map(x => write_value(FloatValue(x), depth + 1))
      "(" + values.join(", ") + ")"
    }
    ArrayValue(xs) =>
      "[" + xs.map(x => write_value(x, depth + 1)).join(", ") + "]"
    DictionaryValue(xs) => {
      let keys = xs.keys().to_array()
      keys.sort_by(String::lexical_compare)
      let out = StringBuilder()
      out.write_string("{\n")
      for key in keys {
        let item = xs[key]
        out.write_string(String::make((depth + 1) * 4, ' '))
        out.write_string(
          value_type(item) +
          " " +
          quote_usda(key) +
          " = " +
          write_value(item, depth + 1) +
          "\n",
        )
      }
      out.write_string(String::make(depth * 4, ' ') + "}")
      out.to_string()
    }
    ValueBlock => "None"
  }
}

///|
fn write_metadata(
  metadata : Map[String, Value],
  sublayers : Array[String],
  depth : Int32,
  extra~ : Array[(String, String)] = [],
) -> String raise UsdError {
  if metadata.is_empty() && sublayers.is_empty() && extra.is_empty() {
    return ""
  }
  let keys = metadata.keys().to_array()
  keys.sort_by(String::lexical_compare)
  let out = StringBuilder()
  let indent = String::make(depth * 4, ' ')
  out.write_string(" (\n")
  for entry in extra {
    out.write_string(indent + "    " + entry.0 + " = " + entry.1 + "\n")
  }
  for key in keys {
    out.write_string(
      indent +
      "    " +
      key +
      " = " +
      write_value(metadata[key], depth + 1) +
      "\n",
    )
  }
  if !sublayers.is_empty() {
    out.write_string(
      indent +
      "    subLayers = " +
      write_value(ArrayValue(sublayers.map(x => AssetValue(x))), depth + 1) +
      "\n",
    )
  }
  out.write_string(indent + ")")
  out.to_string()
}

///|
fn write_prim(
  layer : Layer,
  prim : PrimSpec,
  depth : Int32,
  out : StringBuilder,
  children~ : Map[String, Array[String]] = Map([]),
) -> Unit raise UsdError {
  if depth > 128 {
    raise LimitExceeded("USDA prim writer nesting")
  }
  let indent = String::make(depth * 4, ' ')
  let specifier = match prim.specifier {
    Def => "def"
    Over => "over"
    Class => "class"
  }
  out.write_string(indent + specifier + " ")
  if prim.type_name is Some(name) {
    out.write_string(name + " ")
  }
  out.write_string(
    quote_usda(prim.path.name()) +
    write_metadata(
      prim.metadata,
      [],
      depth,
      extra=reference_metadata(prim) + variant_metadata(prim),
    ) +
    "\n" +
    indent +
    "{\n",
  )
  write_properties(prim, depth + 1, out)
  write_variants(prim, depth + 1, out)
  let children = if children.is_empty() { child_index(layer) } else { children }
  for path in children.get(prim.path.text).unwrap_or([]) {
    let child = layer.prims[path]
    if child.path.parent() == Some(prim.path) {
      write_prim(layer, child, depth + 1, out, children~)
    }
  }
  out.write_string(indent + "}\n")
}

///|
/// Deterministic USDA serialization of the supported scene profile.
pub fn write_layer(layer : Layer) -> String raise UsdError {
  let out = StringBuilder()
  out.write_string("#usda 1.0\n")
  out.write_string(write_metadata(layer.metadata, layer.sublayers, 0))
  out.write_char('\n')
  let children = child_index(layer)
  for path in layer.prim_paths() {
    let prim = layer.prims[path]
    let parent = prim.path.parent().unwrap()
    if !parent.is_root() && !layer.prims.contains(parent.text) {
      raise CompositionError("missing parent: " + parent.text)
    }
    if parent.is_root() {
      write_prim(layer, prim, 0, out, children~)
    }
  }
  out.to_string()
}

///|
fn write_properties(
  prim : PrimSpec,
  depth : Int32,
  out : StringBuilder,
) -> Unit raise UsdError {
  let indent = String::make((depth - 1) * 4, ' ')
  for name in prim.attribute_names() {
    let attr = prim.attributes[name]
    out.write_string(indent + "    ")
    if attr.custom {
      out.write_string("custom ")
    }
    if attr.uniform {
      out.write_string("uniform ")
    }
    out.write_string(attr.type_name + " " + name)
    if attr.default_value is Some(value) {
      out.write_string(" = " + write_value(value, depth))
    }
    out.write_string(write_metadata(attr.metadata, [], depth))
    out.write_char('\n')
    if attr.samples_authored {
      out.write_string(indent + "    ")
      if attr.custom {
        out.write_string("custom ")
      }
      if attr.uniform {
        out.write_string("uniform ")
      }
      out.write_string(attr.type_name + " " + name + ".timeSamples = {\n")
      for sample in attr.samples {
        out.write_string(
          indent +
          "        " +
          sample.0.to_string() +
          ": " +
          write_value(sample.1, depth + 1) +
          ",\n",
        )
      }
      out.write_string(indent + "    }\n")
    }
  }
  for name in prim.relationship_names() {
    let targets = prim.relationships[name]
    out.write_string(
      indent +
      "    rel " +
      name +
      " = " +
      write_value(ArrayValue(targets.map(x => PathValue(x))), depth) +
      "\n",
    )
  }
}
