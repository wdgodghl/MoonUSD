///|
test "inspection bundle requires typed fields and unambiguous identifiers" {
  for
    bundle in [
      Json::null(),
      Json::object(
        Map([("root", Json::string("x")), ("layers", Json::array([]))]),
      ),
      Json::object(
        Map([
          ("root", Json::string("x")),
          (
            "layers",
            Json::object(
              Map([
                ("x", Json::string("#usda 1.0\n")),
                ("./x", Json::string("#usda 1.0\n")),
              ]),
            ),
          ),
        ]),
      ),
    ] {
    assert_true(
      try {
        @moonusd.inspect_bundle(bundle) |> ignore
        false
      } catch {
        _ => true
      },
    )
  }
}

///|
test "metadata normalizes schema values and rejects invalid opinions" {
  let source = "#usda 1.0\n(upAxis = \"Y\" startTimeCode = 0 customLayerData = { int[] ids = [1, 2] }) def \"A\" (kind = \"component\") {}"
  let layer = @moonusd.parse_layer("x", source)
  assert_eq(layer.metadata("upAxis"), Some(@moonusd.TokenValue("Y")))
  assert_eq(layer.metadata("startTimeCode"), Some(@moonusd.FloatValue(0.0)))
  assert_eq(layer, @moonusd.parse_layer("x", @moonusd.write_layer(layer)))
  for
    source in [
      "#usda 1.0\n(defaultPrim = 3)", "#usda 1.0\n(upAxis = \"X\")", "#usda 1.0\n(customLayerData = 1)",
      "#usda 1.0\ndef \"A\" (kind = 4) {}",
    ] {
    assert_true(
      try {
        @moonusd.parse_layer("x", source) |> ignore
        false
      } catch {
        _ => true
      },
    )
  }
}
