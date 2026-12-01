///|
test "5000 prim wide scene composes and round trips with exact counts" {
  let layer = @moonusd.Layer::new("wide")
  for i in 0..<5000 {
    layer
    .define_prim("/P" + i.to_string())
    .set_attribute(
      @moonusd.Attribute::new(
        "index",
        "int",
        value=@moonusd.IntValue(i.to_int64()),
      ),
    )
  }
  let store = @moonusd.LayerStore::new()
  store.add(layer)
  let stage = @moonusd.compose(store, "wide")
  assert_eq(stage.prim_paths().length(), 5000)
  assert_eq(
    stage.attribute_value("/P4999", "index"),
    Some(@moonusd.IntValue(4999L)),
  )
  let restored = @moonusd.parse_layer(
    "wide",
    @moonusd.write_layer(stage.to_layer("wide")),
  )
  assert_eq(restored.prim_paths().length(), 5000)
  assert_eq(
    restored.prim("/P42").unwrap().attribute("index").unwrap().default_value(),
    Some(@moonusd.IntValue(42L)),
  )
}

///|
test "32 level hierarchy and 32 dependency layers preserve deep values" {
  let layer = @moonusd.Layer::new("deep")
  let mut path = ""
  for i in 0..<32 {
    path += "/L" + i.to_string()
  }
  layer
  .define_prim(path)
  .set_attribute(
    @moonusd.Attribute::new("x", "double", value=@moonusd.FloatValue(32.0)),
  )
  let store = @moonusd.LayerStore::new()
  store.add(layer)
  assert_eq(
    @moonusd.parse_layer("deep", @moonusd.write_layer(layer))
    .prim_paths()
    .length(),
    32,
  )
  assert_eq(
    @moonusd.compose(store, "deep").attribute_value(path, "x"),
    Some(@moonusd.FloatValue(32.0)),
  )
  for i in 0..<33 {
    let layer = @moonusd.Layer::new("layer" + i.to_string())
    if i < 32 {
      layer.add_sublayer("layer" + (i + 1).to_string())
    }
    layer
    .define_prim("/A")
    .set_attribute(
      @moonusd.Attribute::new(
        "value" + i.to_string(),
        "int",
        value=@moonusd.IntValue(i.to_int64()),
      ),
    )
    store.add(layer)
  }
  let stage = @moonusd.compose(store, "layer0")
  assert_eq(stage.prim("/A").unwrap().attribute_names().length(), 33)
  assert_eq(
    stage.attribute_value("/A", "value32"),
    Some(@moonusd.IntValue(32L)),
  )
}
