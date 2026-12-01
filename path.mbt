///|
/// Absolute prim path. This release accepts portable ASCII identifiers.
#derive(Eq, @debug.Debug)
pub struct PrimPath {
  text : String
}

///|
fn valid_identifier(name : String) -> Bool {
  let chars = name.to_array()
  if chars.is_empty() {
    return false
  }
  for i, c in chars {
    let letter = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
    if !letter && !(i > 0 && c >= '0' && c <= '9') {
      return false
    }
  }
  true
}

///|
pub fn PrimPath::parse(text : String) -> PrimPath raise UsdError {
  if text == "/" {
    return { text, }
  }
  if !text.has_prefix("/") || text.has_suffix("/") {
    raise InvalidPath(text)
  }
  for component in text[1:].split("/") {
    if !valid_identifier(component.to_owned()) {
      raise InvalidPath(text)
    }
  }
  { text, }
}

///|
pub fn PrimPath::root() -> PrimPath {
  { text: "/", }
}

///|
pub fn PrimPath::to_string(self : PrimPath) -> String {
  self.text
}

///|
pub fn PrimPath::is_root(self : PrimPath) -> Bool {
  self.text == "/"
}

///|
pub fn PrimPath::child(
  self : PrimPath,
  name : String,
) -> PrimPath raise UsdError {
  if !valid_identifier(name) {
    raise InvalidPath(name)
  }
  { text: if self.is_root() { "/" + name } else { self.text + "/" + name }, }
}

///|
pub fn PrimPath::parent(self : PrimPath) -> PrimPath? {
  if self.is_root() {
    return None
  }
  let mut last = 0
  for i in 0..<self.text.length() {
    if self.text[i] == 0x2f {
      last = i
    }
  }
  Some({ text: if last == 0 { "/" } else { self.text[:last].to_owned() }, })
}

///|
pub fn PrimPath::name(self : PrimPath) -> String {
  if self.is_root() {
    return ""
  }
  let mut last = 0
  for i in 0..<self.text.length() {
    if self.text[i] == 0x2f {
      last = i
    }
  }
  self.text[last + 1:].to_owned()
}

///|
/// Prefix comparison respects prim boundaries: /Car does not contain /Carpet.
pub fn PrimPath::contains(self : PrimPath, other : PrimPath) -> Bool {
  self.is_root() || self == other || other.text.has_prefix(self.text + "/")
}

///|
pub fn PrimPath::replace_prefix(
  self : PrimPath,
  from : PrimPath,
  to : PrimPath,
) -> PrimPath raise UsdError {
  if !from.contains(self) {
    raise InvalidPath(self.text)
  }
  if self == from {
    return to
  }
  let tail = if from.is_root() {
    self.text
  } else {
    self.text[from.text.length():].to_owned()
  }
  { text: if to.is_root() { tail } else { to.text + tail }, }
}

///|
pub fn valid_property_name(name : String) -> Bool {
  for part in name.split(":") {
    if !valid_identifier(part.to_owned()) {
      return false
    }
  }
  !name.is_empty()
}
