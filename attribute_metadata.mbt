///|
pub fn Attribute::set_metadata(
  self : Attribute,
  name : String,
  value : Value,
) -> Unit raise UsdError {
  let canonical = match (name, value) {
    ("doc", StringValue(text)) => StringValue(text)
    ("interpolation", StringValue(text) | TokenValue(text)) =>
      match text {
        "constant" | "uniform" | "varying" | "vertex" | "faceVarying" =>
          TokenValue(text)
        _ => raise TypeMismatch("unsupported interpolation domain: " + text)
      }
    ("doc" | "interpolation", _) =>
      raise TypeMismatch("invalid attribute metadata: " + name)
    _ => raise Unsupported("attribute metadata: " + name)
  }
  self.metadata[name] = canonical
}

///|
pub fn Attribute::metadata(self : Attribute, name : String) -> Value? {
  self.metadata.get(name).map(v => v.copy())
}

///|
pub fn Attribute::metadata_names(self : Attribute) -> Array[String] {
  let names = self.metadata.keys().to_array()
  names.sort_by(String::lexical_compare)
  names
}

///|
fn Parser::attribute_metadata(
  self : Parser,
  attr : Attribute,
) -> Unit raise UsdError {
  if !self.symbol('(') {
    return
  }
  while !self.symbol(')') {
    let key = self.word()
    if attr.metadata.contains(key) {
      raise self.error("duplicate attribute metadata: " + key)
    }
    self.expect_symbol('=')
    attr.set_metadata(key, self.value(None, 0))
    self.symbol(';') |> ignore
    self.symbol(',') |> ignore
  }
}
