///|
test "parse nested scene typed attributes and metadata" {
  let text = "#usda 1.0\n(defaultPrim = \"World\" subLayers = [@model.usda@])\ndef Xform \"World\" { def Cube \"Box\" { double size = 2 color3f[] primvars:displayColor = [(1, 0.5, 0)] uniform token purpose = \"render\" } }"
  let layer = @moonusd.parse_layer("scene.usda", text)
  assert_eq(layer.sublayers(), ["model.usda"])
  assert_eq(layer.metadata("defaultPrim"), Some(@moonusd.StringValue("World")))
  let cube = layer.prim("/World/Box").unwrap()
  assert_eq(cube.type_name(), Some("Cube"))
  assert_eq(
    cube.attribute("size").unwrap().default_value(),
    Some(@moonusd.FloatValue(2.0)),
  )
  assert_eq(
    cube.attribute("purpose").unwrap().default_value(),
    Some(@moonusd.TokenValue("render")),
  )
}

///|
test "parse asset attributes blocked values and relationships" {
  let text = "#usda 1.0\ndef \"World\" { asset file = @textures/a.png@ double size = None rel target = [</World>, </World.attr>] }"
  let prim = @moonusd.parse_layer("x", text).prim("/World").unwrap()
  assert_eq(
    prim.attribute("size").unwrap().default_value(),
    Some(@moonusd.ValueBlock),
  )
  assert_eq(prim.relationship("target"), Some(["/World", "/World.attr"]))
}

///|
test "custom metadata dictionaries preserve nested values" {
  let text = "#usda 1.0\ndef \"World\" (customData = { string note = \"中文\" dictionary nested = { int version = 2 } }) {}"
  let prim = @moonusd.parse_layer("x", text).prim("/World").unwrap()
  assert_true(prim.metadata("customData") is Some(@moonusd.DictionaryValue(_)))
}

///|
test "duplicate malformed and unsupported input is rejected" {
  for
    body in [
      "def \"A\" {} def \"A\" {}", "def \"A\" { double x = 1 double x = 2 }", "def \"A\" { double[] x = [1 2] }",
      "def \"A\" { double x = 1", "def \"A\" { notAType x = 1 }", "def \"A\" (inherits = </B>) {}",
      "def \"A\" { rel x = \"wrong\" }", "def \"A\" { color3f x = (1, 2) }",
    ] {
    let rejected = try {
      @moonusd.parse_layer("x", "#usda 1.0\n" + body) |> ignore
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}

///|
test "parser budgets stop nested and wide scenes" {
  let nested = try {
    @moonusd.parse_layer(
      "x",
      "#usda 1.0\ndef \"A\" { def \"B\" {} }",
      max_depth=1,
    )
    |> ignore
    false
  } catch {
    _ => true
  }
  let wide = try {
    @moonusd.parse_layer(
      "x",
      "#usda 1.0\ndef \"A\" {} def \"B\" {}",
      max_prims=1,
    )
    |> ignore
    false
  } catch {
    _ => true
  }
  assert_true(nested)
  assert_true(wide)
}
