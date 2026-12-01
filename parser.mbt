///|
priv struct Parser {
  tokens : Array[LexToken]
  mut index : Int32
  max_depth : Int32
  max_prims : Int32
  mut prim_count : Int32
}

///|
fn Parser::current(self : Parser) -> LexToken {
  self.tokens[self.index]
}

///|
fn Parser::error(self : Parser, message : String) -> UsdError {
  let token = self.current()
  ParseError(token.line, token.column, message)
}

///|
fn Parser::symbol(self : Parser, c : Char) -> Bool {
  if self.current().kind == Symbol(c) {
    self.index += 1
    true
  } else {
    false
  }
}

///|
fn Parser::expect_symbol(self : Parser, c : Char) -> Unit raise UsdError {
  if !self.symbol(c) {
    raise self.error("expected '" + c.to_string() + "'")
  }
}

///|
fn Parser::word(self : Parser) -> String raise UsdError {
  guard self.current().kind is Word(text) else {
    raise self.error("expected identifier")
  }
  self.index += 1
  text
}

///|
fn Parser::quoted(self : Parser) -> String raise UsdError {
  guard self.current().kind is Quoted(text) else {
    raise self.error("expected quoted name")
  }
  self.index += 1
  text
}

///|
fn Parser::take_word(self : Parser, word : String) -> Bool {
  if self.current().kind == Word(word) {
    self.index += 1
    true
  } else {
    false
  }
}

///|
fn Parser::number(self : Parser) -> Double raise UsdError {
  guard self.current().kind is NumberToken(text) else {
    raise self.error("expected number")
  }
  let number = @string.parse_double(text) catch {
    _ => raise self.error("invalid number")
  }
  if !number.is_finite() {
    raise self.error("non-finite numbers are not supported")
  }
  self.index += 1
  number
}

///|
fn Parser::value(
  self : Parser,
  expected : String?,
  depth : Int32,
) -> Value raise UsdError {
  if depth > self.max_depth {
    raise LimitExceeded("USDA value nesting")
  }
  match self.current().kind {
    Quoted(text) => {
      self.index += 1
      if expected == Some("token") {
        TokenValue(text)
      } else {
        StringValue(text)
      }
    }
    AssetToken(text) => {
      self.index += 1
      AssetValue(text)
    }
    PathToken(text) => {
      self.index += 1
      PathValue(text)
    }
    Word("true") => {
      self.index += 1
      BoolValue(true)
    }
    Word("false") => {
      self.index += 1
      BoolValue(false)
    }
    Word("None") => {
      self.index += 1
      ValueBlock
    }
    NumberToken(text) => {
      let integer = expected == Some("int") ||
        expected == Some("int64") ||
        (
          expected is None &&
          !text.contains(".") &&
          !text.contains("e") &&
          !text.contains("E")
        )
      if integer {
        let n = @string.parse_int64(text) catch {
          _ => raise self.error("invalid int64 literal")
        }
        self.index += 1
        IntValue(n)
      } else {
        FloatValue(self.number())
      }
    }
    Symbol('(') => {
      self.index += 1
      let values = []
      if !self.symbol(')') {
        while true {
          values.push(self.number())
          if self.symbol(')') {
            break
          }
          self.expect_symbol(',')
          if self.symbol(')') {
            break
          }
        }
      }
      TupleValue(values)
    }
    Symbol('[') => {
      self.index += 1
      let element_type = match expected {
        Some(name) if name.has_suffix("[]") =>
          Some(name[:name.length() - 2].to_owned())
        _ => None
      }
      let values = []
      if !self.symbol(']') {
        while true {
          values.push(self.value(element_type, depth + 1))
          if self.symbol(']') {
            break
          }
          self.expect_symbol(',')
          if self.symbol(']') {
            break
          }
        }
      }
      ArrayValue(values)
    }
    Symbol('{') => {
      self.index += 1
      let values = Map([])
      while !self.symbol('}') {
        let mut type_name = self.word()
        if self.symbol('[') {
          self.expect_symbol(']')
          type_name += "[]"
        }
        let key = match self.current().kind {
          Quoted(_) => self.quoted()
          _ => self.word()
        }
        if values.contains(key) {
          raise self.error("duplicate dictionary key: " + key)
        }
        self.expect_symbol('=')
        let mut value = self.value(Some(type_name), depth + 1)
        if type_name != "dictionary" {
          value = value.normalized(type_name)
        } else if !(value is DictionaryValue(_)) {
          raise self.error("expected dictionary")
        }
        values[key] = value
        self.symbol(';') |> ignore
      }
      DictionaryValue(values)
    }
    _ => raise self.error("expected a supported USDA value")
  }
}

///|
fn Parser::metadata(
  self : Parser,
  layer : Layer?,
  prim : PrimSpec?,
) -> Unit raise UsdError {
  if !self.symbol('(') {
    return
  }
  let seen = Map([])
  let mut explicit : Array[Reference]? = None
  let mut prepended = []
  let mut appended = []
  let mut deleted = []
  let mut has_references = false
  while !self.symbol(')') {
    let first = self.word()
    let mode = if first == "prepend" || first == "append" || first == "delete" {
      first
    } else {
      ""
    }
    let key = if mode != "" { self.word() } else { first }
    let opinion_key = mode + ":" + key
    if seen.contains(opinion_key) {
      raise self.error("duplicate metadata: " + key)
    }
    seen[opinion_key] = true
    self.expect_symbol('=')
    if prim is Some(prim) && (key == "variantSets" || key == "variants") {
      let value = self.value(None, 0)
      if key == "variantSets" {
        if mode != "" && mode != "prepend" {
          raise Unsupported("variant set list edit: " + mode)
        }
        let name = match value {
          StringValue(name) => name
          ArrayValue([StringValue(name)]) => name
          _ => raise Unsupported("exactly one variant set per prim")
        }
        prim.declare_variant_set(name)
      } else {
        if mode != "" {
          raise Unsupported("variant selection list edit")
        }
        guard value is DictionaryValue(choices) && choices.length() == 1 else {
          raise Unsupported("exactly one variant selection per prim")
        }
        for name, choice in choices {
          guard choice is StringValue(choice) else {
            raise self.error("variant selection requires string")
          }
          prim.select_variant(name, choice)
        }
      }
      self.symbol(';') |> ignore
      self.symbol(',') |> ignore
      continue
    }
    if key == "references" && prim is Some(_) {
      let items = self.reference_list()
      match mode {
        "prepend" => prepended = items
        "append" => appended = items
        "delete" => deleted = items
        _ => explicit = Some(items)
      }
      has_references = true
      self.symbol(';') |> ignore
      self.symbol(',') |> ignore
      continue
    }
    if mode != "" {
      raise Unsupported("list edit: " + key)
    }
    let value = self.value(None, 0)
    if layer is Some(layer) {
      match key {
        "subLayers" => {
          guard value is ArrayValue(assets) else {
            raise self.error("subLayers requires an asset array")
          }
          for asset in assets {
            guard asset is AssetValue(id) else {
              raise self.error("sublayer must be @asset@")
            }
            layer.add_sublayer(id)
          }
        }
        "defaultPrim"
        | "upAxis"
        | "doc"
        | "customLayerData"
        | "metersPerUnit"
        | "startTimeCode"
        | "endTimeCode"
        | "timeCodesPerSecond"
        | "framesPerSecond" => layer.set_metadata(key, value)
        _ => raise Unsupported("layer metadata: " + key)
      }
    } else if prim is Some(prim) {
      match key {
        "active" | "hidden" | "instanceable" => {
          if !(value is BoolValue(_)) {
            raise self.error(key + " requires bool")
          }
          prim.set_metadata(key, value)
        }
        "kind" | "doc" | "customData" => prim.set_metadata(key, value)
        _ => raise Unsupported("prim metadata: " + key)
      }
    }
    self.symbol(';') |> ignore
    self.symbol(',') |> ignore
  }
  if has_references && prim is Some(prim) {
    prim.set_references(
      ReferenceListOp::new(explicit?, prepended~, appended~, deleted~),
    )
  }
}

///|
fn Parser::prim(
  self : Parser,
  layer : Layer,
  parent : PrimPath,
  depth : Int32,
) -> Unit raise UsdError {
  if depth > self.max_depth {
    raise LimitExceeded("USDA prim nesting")
  }
  self.prim_count += 1
  if self.prim_count > self.max_prims {
    raise LimitExceeded("USDA prim count")
  }
  let specifier = match self.word() {
    "def" => Def
    "over" => Over
    "class" => Class
    _ => raise self.error("expected def, over or class")
  }
  let type_name = if self.current().kind is Word(_) {
    Some(self.word())
  } else {
    None
  }
  let name = self.quoted()
  let path = parent.child(name)
  if layer.prims.contains(path.text) {
    raise self.error("duplicate prim: " + path.text)
  }
  let prim = PrimSpec::new(path.text, specifier, type_name?)
  self.metadata(None, Some(prim))
  self.expect_symbol('{')
  layer.add_prim(prim)
  while !self.symbol('}') {
    match self.current().kind {
      Word("def" | "over" | "class") => self.prim(layer, path, depth + 1)
      Word("variantSet") => self.variant_set(prim, depth + 1)
      End => raise self.error("unterminated prim")
      _ => self.property(prim)
    }
  }
}

///|
fn Parser::property(self : Parser, prim : PrimSpec) -> Unit raise UsdError {
  let custom = self.take_word("custom")
  let uniform = self.take_word("uniform")
  let mut type_name = self.word()
  if type_name == "variantSet" {
    raise Unsupported("variant sets are not enabled in this parser profile")
  }
  if self.symbol('[') {
    self.expect_symbol(']')
    type_name += "[]"
  }
  let raw_name = self.word()
  let is_samples = raw_name.has_suffix(".timeSamples")
  let name = if is_samples {
    raw_name[:raw_name.length() - 12].to_owned()
  } else {
    raw_name
  }
  if is_samples {
    if type_name == "rel" {
      raise Unsupported("relationship time samples")
    }
    let attr = match prim.attributes.get(name) {
      Some(attr) => {
        if attr.type_name != type_name ||
          attr.custom != custom ||
          attr.uniform != uniform {
          raise self.error("inconsistent timeSamples declaration: " + name)
        }
        attr
      }
      None => {
        let attr = Attribute::new(name, type_name, custom~, uniform~)
        prim.set_attribute(attr)
        prim.attributes[name]
      }
    }
    self.time_samples(attr)
    if self.current().kind == Symbol('(') {
      raise self.error(
        "metadata must be attached to the attribute declaration, not timeSamples",
      )
    }
    self.symbol(';') |> ignore
    return
  }
  if type_name == "rel" {
    if custom || uniform {
      raise Unsupported("relationship qualifiers")
    }
    if prim.relationships.contains(name) {
      raise self.error("duplicate relationship: " + name)
    }
    let targets = []
    if self.symbol('=') {
      match self.value(None, 0) {
        PathValue(path) => targets.push(path)
        ArrayValue(values) =>
          for value in values {
            guard value is PathValue(path) else {
              raise self.error("relationship requires paths")
            }
            targets.push(path)
          }
        _ => raise self.error("relationship requires a path or path array")
      }
    } else {
      raise Unsupported("relationship declarations without target opinions")
    }
    prim.set_relationship(name, targets)
  } else {
    let value = if self.symbol('=') {
      Some(self.value(Some(type_name), 0))
    } else {
      None
    }
    if prim.attributes.get(name) is Some(existing) {
      if existing.default_value is Some(_) ||
        !existing.samples_authored ||
        existing.type_name != type_name ||
        existing.custom != custom ||
        existing.uniform != uniform {
        raise self.error("duplicate or inconsistent attribute: " + name)
      }
      if value is Some(value) {
        existing.set_default(value)
      }
    } else {
      prim.set_attribute(
        Attribute::new(name, type_name, value?, custom~, uniform~),
      )
    }
  }
  if self.current().kind == Symbol('(') {
    if type_name == "rel" {
      raise Unsupported("relationship metadata")
    }
    self.attribute_metadata(prim.attributes[name])
  }
  self.symbol(';') |> ignore
}

///|
/// Parse the documented USDA profile. Unsupported syntax is never silently skipped.
fn parse_layer_impl(
  identifier : String,
  source : String,
  max_depth~ : Int32 = 128,
  max_prims~ : Int32 = 100000,
) -> Layer raise UsdError {
  if max_depth < 1 || max_depth > 512 || max_prims < 1 {
    raise LimitExceeded("invalid parser budget")
  }
  let parser = Parser::{
    tokens: tokenize(source),
    index: 0,
    max_depth,
    max_prims,
    prim_count: 0,
  }
  let layer = Layer::new(identifier)
  parser.metadata(Some(layer), None)
  while parser.current().kind != End {
    parser.prim(layer, PrimPath::root(), 1)
  }
  layer
}

///|
pub fn parse_layer(
  identifier : String,
  source : String,
  max_depth~ : Int32 = 128,
  max_prims~ : Int32 = 100000,
) -> Layer raise UsdError {
  parse_layer_impl(identifier, source, max_depth~, max_prims~) catch {
    error => raise LayerError(identifier, error)
  }
}
