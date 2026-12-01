///|
/// Stable inspection data for authored properties; no schema fallback is synthesized.
pub fn Stage::to_json(self : Stage) -> Json {
  let prims = []
  for path in self.prim_paths() {
    let prim = self.layer.prims[path]
    let attributes = Map([])
    for name in prim.attribute_names() {
      let attr = prim.attributes[name]
      attributes[name] = Json::object(
        Map([
          ("type", Json::string(attr.type_name)),
          ("metadata", Json::object(attr.metadata.map((_, v) => v.to_json()))),
          (
            "default",
            match attr.default_value {
              Some(v) => v.to_json()
              None => Json::null()
            },
          ),
          (
            "timeSamples",
            Json::array(
              attr.samples.map(x => {
                Json::array([Json::number(x.0), x.1.to_json()])
              }),
            ),
          ),
        ]),
      )
    }
    let relationships = Map([])
    for name in prim.relationship_names() {
      relationships[name] = Json::array(
        prim.relationships[name].map(Json::string),
      )
    }
    prims.push(
      Json::object(
        Map([
          ("path", Json::string(path)),
          (
            "type",
            match prim.type_name {
              Some(t) => Json::string(t)
              None => Json::string("")
            },
          ),
          ("attributes", Json::object(attributes)),
          (
            "metadata",
            Json::object(prim.metadata.map((_, value) => value.to_json())),
          ),
          ("relationships", Json::object(relationships)),
        ]),
      ),
    )
  }
  Json::object(
    Map([
      ("prims", Json::array(prims)),
      (
        "metadata",
        Json::object(self.layer.metadata.map((_, value) => value.to_json())),
      ),
    ]),
  )
}

///|
fn json_string(value : Json?, field : String) -> String raise UsdError {
  guard value is Some(Json::String(text)) else {
    raise TypeMismatch("bundle field requires string: " + field)
  }
  text
}

///|
fn json_field(value : Json, key : String) -> Json? {
  match value {
    Json::Object(fields) => fields.get(key)
    _ => None
  }
}

///|
/// Compose an explicit bundle of logical layer identifiers and USDA source strings.
pub fn inspect_bundle(bundle : Json) -> Json raise UsdError {
  let root = json_string(json_field(bundle, "root"), "root")
  guard json_field(bundle, "layers") is Some(Json::Object(layers)) else {
    raise TypeMismatch("bundle layers requires an object of USDA strings")
  }
  if layers.length() > 1024 {
    raise LimitExceeded("bundle layer count")
  }
  let store = LayerStore::new()
  let seen = Map([])
  for id, source in layers {
    let canonical = normalize_identifier(id)
    if seen.contains(canonical) {
      raise CompositionError(
        "duplicate normalized layer identifier: " + canonical,
      )
    }
    seen[canonical] = true
    store.add(parse_layer(id, json_string(Some(source), id)))
  }
  let stage = compose(store, root)
  guard stage.to_json() is Json::Object(result) else {
    raise CompositionError("invalid inspection state")
  }
  let queries = match json_field(bundle, "queries") {
    None => []
    Some(Json::Array(xs)) => xs
    _ => raise TypeMismatch("bundle queries requires an array")
  }
  let values = []
  for query in queries {
    let path = json_string(json_field(query, "prim"), "prim")
    let name = json_string(json_field(query, "attribute"), "attribute")
    let value = match json_field(query, "time") {
      None => stage.attribute_value(path, name)
      Some(time) => {
        guard time is Json::Number(time, ..) else {
          raise TypeMismatch("query time requires a number")
        }
        let held = match json_field(query, "interpolation") {
          None => false
          Some(v) =>
            match v {
              Json::String("linear") => false
              Json::String("held") => true
              _ => raise Unsupported("query interpolation")
            }
        }
        stage.value_at(
          path,
          name,
          time,
          interpolation=if held { Held } else { Linear },
        )
      }
    }
    values.push(
      match value {
        Some(v) => v.to_json()
        None => Json::null()
      },
    )
  }
  result["queries"] = Json::array(values)
  if json_field(bundle, "export") != Some(Json::boolean(false)) {
    result["usda"] = Json::string(write_layer(stage.to_layer(root)))
  }
  Json::object(result)
}
