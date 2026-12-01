///|
test "variants round trip and local opinions override chosen variant" {
  let layer = @moonusd.parse_layer(
    "scene", "#usda 1.0\ndef \"A\" (prepend variantSets = \"lod\" variants = { string lod = \"high\" }) { int x = 9 variantSet \"lod\" = { \"high\" { int x = 2 def \"Mesh\" { int faces = 10 } } \"low\" { int x = 1 } } }",
  )
  assert_eq(layer, @moonusd.parse_layer("scene", @moonusd.write_layer(layer)))
  let store = @moonusd.LayerStore::new()
  store.add(layer)
  let stage = @moonusd.compose(store, "scene")
  assert_eq(stage.attribute_value("/A", "x"), Some(@moonusd.IntValue(9L)))
  assert_eq(
    stage.attribute_value("/A/Mesh", "faces"),
    Some(@moonusd.IntValue(10L)),
  )
  layer.prim("/A").unwrap().select_variant("lod", "low")
  store.add(layer)
  assert_eq(@moonusd.compose(store, "scene").prim("/A/Mesh"), None)
  assert_true(stage.prim("/A/Mesh") is Some(_))
}

///|
test "unselected variants contribute no data and invalid selections fail" {
  let layer = @moonusd.parse_layer(
    "scene", "#usda 1.0\ndef \"A\" { variantSet \"lod\" = { \"high\" { int x = 2 } } }",
  )
  let store = @moonusd.LayerStore::new()
  store.add(layer)
  assert_eq(@moonusd.compose(store, "scene").attribute_value("/A", "x"), None)
  assert_eq(layer.prim("/A").unwrap().variant_names(), ["high"])
  layer.prim("/A").unwrap().select_variant("lod", "bad")
  store.add(layer)
  assert_true(
    try {
      @moonusd.compose(store, "scene") |> ignore
      false
    } catch {
      _ => true
    },
  )
}

///|
test "nested variants references within variants and multiple sets fail" {
  for
    body in [
      "variantSet \"lod\" = { \"a\" { variantSet \"inner\" = {} } }", "variantSet \"lod\" = { \"a\" { def \"Child\" (references = </X>) {} } }",
      "variantSet \"a\" = {} variantSet \"b\" = {}",
    ] {
    assert_true(
      try {
        @moonusd.parse_layer("scene", "#usda 1.0\ndef \"A\" { " + body + " }")
        |> ignore
        false
      } catch {
        _ => true
      },
    )
  }
}

///|
test "public variant authoring takes owned snapshots and selection can recompose" {
  let layer = @moonusd.Layer::new("scene")
  let owner = layer.define_prim("/A")
  let patch = @moonusd.Layer::new("patch")
  let root = @moonusd.PrimSpec::new("/A", @moonusd.Over)
  root.set_attribute(
    @moonusd.Attribute::new("x", "int", value=@moonusd.IntValue(2L)),
  )
  patch.add_prim(root)
  owner.set_variant("lod", "high", patch)
  root.set_attribute(
    @moonusd.Attribute::new("x", "int", value=@moonusd.IntValue(9L)),
  )
  owner.select_variant("lod", "high")
  let store = @moonusd.LayerStore::new()
  store.add(layer)
  assert_eq(
    @moonusd.compose(store, "scene").attribute_value("/A", "x"),
    Some(@moonusd.IntValue(2L)),
  )
  let copy = owner.variant("high").unwrap()
  copy
  .prim("/A")
  .unwrap()
  .set_attribute(
    @moonusd.Attribute::new("x", "int", value=@moonusd.IntValue(7L)),
  )
  assert_eq(owner.variant_set_name(), Some("lod"))
  assert_eq(owner.variant_selection(), Some("high"))
  assert_eq(
    owner
    .variant("high")
    .unwrap()
    .prim("/A")
    .unwrap()
    .attribute("x")
    .unwrap()
    .default_value(),
    Some(@moonusd.IntValue(2L)),
  )
}

///|
test "reference descendant selections use imported option catalogs" {
  let store = @moonusd.LayerStore::new()
  store.add(
    @moonusd.parse_layer(
      "asset", "#usda 1.0\ndef \"Asset\" { def \"Child\" (variants = { string lod = \"high\" }) { variantSet \"lod\" = { \"high\" { int x = 2 } \"low\" { int x = 1 } } } }",
    ),
  )
  store.add(
    @moonusd.parse_layer(
      "scene", "#usda 1.0\ndef \"Scene\" (references = @asset@</Asset>) { over \"Child\" (variants = { string lod = \"low\" }) {} }",
    ),
  )
  assert_eq(
    @moonusd.compose(store, "scene").attribute_value("/Scene/Child", "x"),
    Some(@moonusd.IntValue(1L)),
  )
}

///|
test "direct child variants override ancestral variant opinions" {
  let store = @moonusd.LayerStore::new()
  store.add(
    @moonusd.parse_layer(
      "scene", "#usda 1.0\ndef \"A\" (variants = { string lod = \"high\" }) { variantSet \"lod\" = { \"high\" { over \"B\" { int x = 1 } } } def \"B\" (variants = { string shade = \"chosen\" }) { variantSet \"shade\" = { \"chosen\" { int x = 2 } } } }",
    ),
  )
  assert_eq(
    @moonusd.compose(store, "scene").attribute_value("/A/B", "x"),
    Some(@moonusd.IntValue(2L)),
  )
}
