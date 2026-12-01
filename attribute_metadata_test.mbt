///|
test "attribute metadata round trips defaults declarations and animated properties" {
  let source = "#usda 1.0\ndef Mesh \"A\" { color3f[] primvars:displayColor = [(0.1, 0.2, 0.3)] (interpolation = \"constant\" doc = \"颜色\") double weight (doc = \"no default\") float motion (doc = \"sampled\") float motion.timeSamples = { 0: 0.1, 10: 0.9 } }"
  let layer = @moonusd.parse_layer("scene", source)
  let prim = layer.prim("/A").unwrap()
  assert_eq(
    prim.attribute("primvars:displayColor").unwrap().metadata("interpolation"),
    Some(@moonusd.TokenValue("constant")),
  )
  assert_eq(
    prim.attribute("motion").unwrap().metadata("doc"),
    Some(@moonusd.StringValue("sampled")),
  )
  assert_eq(layer, @moonusd.parse_layer("scene", @moonusd.write_layer(layer)))
}

///|
test "attribute metadata opinions compose independently from attribute values" {
  let store = @moonusd.LayerStore::new()
  store.add(
    @moonusd.parse_layer(
      "weak", "#usda 1.0\ndef \"A\" { color3f[] primvars:c = [(1, 0, 0)] (interpolation = \"constant\" doc = \"base\") }",
    ),
  )
  store.add(
    @moonusd.parse_layer(
      "strong", "#usda 1.0\n(subLayers = [@weak@]) over \"A\" { color3f[] primvars:c (interpolation = \"vertex\") }",
    ),
  )
  let stage = @moonusd.compose(store, "strong")
  let attr = stage.prim("/A").unwrap().attribute("primvars:c").unwrap()
  assert_eq(attr.metadata("interpolation"), Some(@moonusd.TokenValue("vertex")))
  assert_eq(attr.metadata("doc"), Some(@moonusd.StringValue("base")))
  assert_eq(
    attr.default_value(),
    Some(@moonusd.ArrayValue([@moonusd.TupleValue([1.0, 0.0, 0.0])])),
  )
  attr.set_metadata("doc", @moonusd.StringValue("copy"))
  assert_eq(
    stage.prim("/A").unwrap().attribute("primvars:c").unwrap().metadata("doc"),
    Some(@moonusd.StringValue("base")),
  )
}

///|
test "attribute metadata rejects wrong types unknown domains duplicate and unsupported fields" {
  for
    body in [
      "float x (doc = 3)", "float x (interpolation = \"bad\")", "float x (doc = \"a\" doc = \"b\")",
      "float x (customData = {})", "rel x = </A> (doc = \"relationship\")", "float x.timeSamples = { 0: 1 } (doc = \"misplaced\")",
    ] {
    assert_true(
      try {
        @moonusd.parse_layer("bad", "#usda 1.0\ndef \"A\" { " + body + " }")
        |> ignore
        false
      } catch {
        _ => true
      },
    )
  }
  let attr = @moonusd.Attribute::new("a", "float")
  for domain in ["constant", "uniform", "varying", "vertex", "faceVarying"] {
    attr.set_metadata("interpolation", @moonusd.TokenValue(domain))
    assert_eq(attr.metadata("interpolation"), Some(@moonusd.TokenValue(domain)))
  }
}

///|
test "float precision is normalized on all attribute authoring and query paths" {
  let f = @moonusd.Attribute::new("f", "float", value=@moonusd.FloatValue(0.1))
  assert_eq(f.default_value(), Some(@moonusd.FloatValue(0.10000000149011612)))
  f.set_default(@moonusd.FloatValue(16777217.0))
  assert_eq(f.default_value(), Some(@moonusd.FloatValue(16777216.0)))
  f.set_time_sample(0.0, @moonusd.FloatValue(0.1))
  f.set_time_sample(10.0, @moonusd.FloatValue(0.3))
  assert_eq(f.value_at(5.0), Some(@moonusd.FloatValue(0.20000000298023224)))
  let d = @moonusd.Attribute::new("d", "double", value=@moonusd.FloatValue(0.1))
  assert_eq(d.default_value(), Some(@moonusd.FloatValue(0.1)))
  assert_eq(
    @moonusd.ArrayValue([@moonusd.TupleValue([0.1, 0.1, 0.1])]).normalized(
      "point3f[]",
    ),
    @moonusd.ArrayValue([
      @moonusd.TupleValue([
        0.10000000149011612, 0.10000000149011612, 0.10000000149011612,
      ]),
    ]),
  )
  assert_true(
    try {
      f.set_default(@moonusd.FloatValue(1.0e40))
      false
    } catch {
      _ => true
    },
  )
  assert_eq(f.default_value(), Some(@moonusd.FloatValue(16777216.0)))
  assert_true(
    try {
      @moonusd.TupleValue([1.0e40, 0.0, 0.0]).validate("float3")
      false
    } catch {
      _ => true
    },
  )
}
