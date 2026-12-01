///|
/// USD values supported by the initial interchange profile.
#derive(Eq, @debug.Debug)
pub(all) enum Value {
  BoolValue(Bool)
  IntValue(Int64)
  FloatValue(Double)
  StringValue(String)
  TokenValue(String)
  AssetValue(String)
  PathValue(String)
  TupleValue(Array[Double])
  ArrayValue(Array[Value])
  DictionaryValue(Map[String, Value])
  ValueBlock
}

///|
pub fn Value::copy(self : Value) -> Value {
  match self {
    TupleValue(items) => TupleValue(items.copy())
    ArrayValue(items) => ArrayValue(items.map(x => x.copy()))
    DictionaryValue(items) => {
      let result = Map([])
      for key, value in items {
        result[key] = value.copy()
      }
      DictionaryValue(result)
    }
    _ => self
  }
}

///|
fn tuple_width(type_name : String) -> Int32? {
  match type_name {
    "float2" | "double2" | "texCoord2f" | "texCoord2d" => Some(2)
    "float3"
    | "double3"
    | "color3f"
    | "color3d"
    | "point3f"
    | "point3d"
    | "normal3f"
    | "normal3d"
    | "vector3f"
    | "vector3d" => Some(3)
    "float4" | "double4" | "color4f" | "color4d" => Some(4)
    _ => None
  }
}

///|
pub fn supported_type(type_name : String) -> Bool {
  if type_name.has_suffix("[]") {
    return supported_type(type_name[:type_name.length() - 2].to_owned()) &&
      !type_name[:type_name.length() - 2].has_suffix("[]")
  }
  match type_name {
    "bool"
    | "int"
    | "int64"
    | "float"
    | "double"
    | "string"
    | "token"
    | "asset" => true
    _ => tuple_width(type_name) is Some(_)
  }
}

///|
pub fn Value::validate(self : Value, type_name : String) -> Unit raise UsdError {
  if !supported_type(type_name) {
    raise Unsupported("attribute type: " + type_name)
  }
  if self is ValueBlock {
    return
  }
  if type_name.has_suffix("[]") {
    guard self is ArrayValue(items) else { raise TypeMismatch(type_name) }
    let element_type = type_name[:type_name.length() - 2].to_owned()
    for item in items {
      if item is ValueBlock {
        raise TypeMismatch("array elements cannot be blocked")
      }
      item.validate(element_type)
    }
    return
  }
  let valid = match (type_name, self) {
    ("bool", BoolValue(_)) => true
    ("int", IntValue(n)) => n >= -2147483648L && n <= 2147483647L
    ("int64", IntValue(_)) => true
    ("float", FloatValue(n)) =>
      n.is_finite() && @float.Float::from_double(n).is_finite()
    ("double", FloatValue(n)) => n.is_finite()
    ("string", StringValue(_)) => true
    ("token", TokenValue(_)) => true
    ("asset", AssetValue(_)) => true
    (_, TupleValue(values)) =>
      match tuple_width(type_name) {
        Some(n) =>
          values.length() == n &&
          values.all(x => {
            x.is_finite() &&
            (
              !(type_name.has_prefix("float") || type_name.has_suffix("f")) ||
              @float.Float::from_double(x).is_finite()
            )
          })
        None => false
      }
    _ => false
  }
  if !valid {
    raise TypeMismatch(type_name)
  }
}

///|
/// JSON keeps int64 decimal spelling, including values beyond JavaScript's exact range.
pub fn Value::to_json(self : Value) -> Json {
  match self {
    BoolValue(x) => Json::boolean(x)
    IntValue(x) => Json::number(x.to_double(), repr=x.to_string())
    FloatValue(x) => Json::number(x)
    StringValue(x) | TokenValue(x) | AssetValue(x) | PathValue(x) =>
      Json::string(x)
    TupleValue(xs) => Json::array(xs.map(x => Json::number(x)))
    ArrayValue(xs) => Json::array(xs.map(x => x.to_json()))
    DictionaryValue(xs) => {
      let object = Map([])
      for key, value in xs {
        object[key] = value.to_json()
      }
      Json::object(object)
    }
    ValueBlock => Json::null()
  }
}

///|
/// Validate and take an owned copy in the declared USD numeric precision.
pub fn Value::normalized(
  self : Value,
  type_name : String,
) -> Value raise UsdError {
  self.validate(type_name)
  if self is ValueBlock {
    return ValueBlock
  }
  if type_name.has_suffix("[]") && self is ArrayValue(values) {
    let inner = type_name[:type_name.length() - 2].to_owned()
    return ArrayValue(values.map(v => v.normalized(inner)))
  }
  let is_float32 = type_name == "float" ||
    type_name.has_prefix("float") ||
    type_name.has_suffix("f")
  fn round32(n : Double) -> Double raise UsdError {
    let rounded = @float.Float::from_double(n).to_double()
    if !rounded.is_finite() {
      raise TypeMismatch("value exceeds finite binary32 range")
    }
    rounded
  }
  if is_float32 {
    match self {
      FloatValue(n) => return FloatValue(round32(n))
      TupleValue(values) => return TupleValue(values.map(round32))
      _ => ()
    }
  }
  self.copy()
}
