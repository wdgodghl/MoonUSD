///|
fn metadata_value(
  key : String,
  value : Value,
  is_layer : Bool,
) -> Value raise UsdError {
  let type_name = if is_layer {
    match key {
      "defaultPrim" | "doc" => "string"
      "upAxis" => "token"
      "customLayerData" => "dictionary"
      "metersPerUnit"
      | "startTimeCode"
      | "endTimeCode"
      | "timeCodesPerSecond"
      | "framesPerSecond" => "double"
      _ => raise Unsupported("layer metadata: " + key)
    }
  } else {
    match key {
      "active" | "hidden" | "instanceable" => "bool"
      "kind" => "token"
      "doc" => "string"
      "customData" => "dictionary"
      _ => raise Unsupported("prim metadata: " + key)
    }
  }
  let result = match (type_name, value) {
    ("token", StringValue(text)) => TokenValue(text)
    ("double", IntValue(n)) => FloatValue(n.to_double())
    _ => value.copy()
  }
  if type_name == "dictionary" {
    if !(result is DictionaryValue(_)) {
      raise TypeMismatch(key + " requires dictionary")
    }
  } else {
    if result is ValueBlock {
      raise TypeMismatch("metadata cannot be blocked: " + key)
    }
    result.validate(type_name)
  }
  if key == "defaultPrim" &&
    result is StringValue(name) &&
    !valid_identifier(name) {
    raise InvalidPath("defaultPrim must be a root prim name")
  }
  if key == "upAxis" && result != TokenValue("Y") && result != TokenValue("Z") {
    raise TypeMismatch("upAxis must be Y or Z")
  }
  result
}
