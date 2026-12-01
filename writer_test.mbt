///|
test "USDA canonical writer preserves supported authored data" {
  let source = "#usda 1.0\n(defaultPrim = \"World\" subLayers = [@base.usda@])\ndef Xform \"World\" (customData = { string note = \"中文\\ntext\" int64 revision = 2 }) { custom uniform token label = \"render\" def Cube \"Box\" { double size = 2 int[] counts = [1, 2, 3] color3f[] primvars:displayColor = [(1, 0, 0)] rel links = [</World>, </World/Box.size>] } }"
  let first = @moonusd.parse_layer("scene.usda", source)
  let encoded = @moonusd.write_layer(first)
  let second = @moonusd.parse_layer("scene.usda", encoded)
  assert_eq(first, second)
  assert_eq(encoded, @moonusd.write_layer(second))
}

///|
test "canonical property order is independent of insertion order" {
  let first = @moonusd.Layer::new("x")
  let a = first.define_prim("/World")
  a.set_attribute(
    @moonusd.Attribute::new("z", "double", value=@moonusd.FloatValue(2.0)),
  )
  a.set_attribute(
    @moonusd.Attribute::new("a", "token", value=@moonusd.TokenValue("x")),
  )
  let second = @moonusd.Layer::new("x")
  let b = second.define_prim("/World")
  b.set_attribute(
    @moonusd.Attribute::new("a", "token", value=@moonusd.TokenValue("x")),
  )
  b.set_attribute(
    @moonusd.Attribute::new("z", "double", value=@moonusd.FloatValue(2.0)),
  )
  assert_eq(@moonusd.write_layer(first), @moonusd.write_layer(second))
}

///|
test "writer rejects unrepresentable assets and orphan specs" {
  let layer = @moonusd.Layer::new("x")
  layer.add_prim(@moonusd.PrimSpec::new("/Missing/Child", @moonusd.Def))
  let orphan = try {
    @moonusd.write_layer(layer) |> ignore
    false
  } catch {
    _ => true
  }
  assert_true(orphan)
  let asset_layer = @moonusd.Layer::new("x")
  asset_layer
  .define_prim("/World")
  .set_attribute(
    @moonusd.Attribute::new(
      "file",
      "asset",
      value=@moonusd.AssetValue("a@b.png"),
    ),
  )
  let bad_asset = try {
    @moonusd.write_layer(asset_layer) |> ignore
    false
  } catch {
    _ => true
  }
  assert_true(bad_asset)
}
