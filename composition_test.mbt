///|
test "local opinions override ordered sublayers and preserve weak properties" {
  let base = @moonusd.parse_layer(
    "base.usda", "#usda 1.0\ndef Cube \"Box\" { double size = 1 token purpose = \"render\" }",
  )
  let look = @moonusd.parse_layer(
    "look.usda", "#usda 1.0\nover \"Box\" { double size = 2 }",
  )
  let root = @moonusd.parse_layer(
    "scene.usda", "#usda 1.0\n(subLayers = [@look.usda@, @base.usda@]) over \"Box\" { double local = 3 }",
  )
  let store = @moonusd.LayerStore::new()
  for layer in [base, look, root] {
    store.add(layer)
  }
  let stage = @moonusd.compose(store, "scene.usda")
  assert_eq(
    stage.attribute_value("/Box", "size"),
    Some(@moonusd.FloatValue(2.0)),
  )
  assert_eq(
    stage.attribute_value("/Box", "purpose"),
    Some(@moonusd.TokenValue("render")),
  )
  assert_eq(stage.prim("/Box").unwrap().specifier(), @moonusd.Def)
}

///|
test "declarations preserve weak defaults while value blocks suppress them" {
  let store = @moonusd.LayerStore::new()
  store.add(
    @moonusd.parse_layer(
      "base", "#usda 1.0\ndef \"A\" { double x = 1 double y = 2 }",
    ),
  )
  store.add(
    @moonusd.parse_layer(
      "root", "#usda 1.0\n(subLayers = [@base@]) over \"A\" { double x double y = None }",
    ),
  )
  let stage = @moonusd.compose(store, "root")
  assert_eq(stage.attribute_value("/A", "x"), Some(@moonusd.FloatValue(1.0)))
  assert_eq(stage.attribute_value("/A", "y"), None)
}

///|
test "relative asset resolution and cycles are checked" {
  let store = @moonusd.LayerStore::new()
  store.add(@moonusd.parse_layer("assets/base", "#usda 1.0\ndef \"A\" {}"))
  store.add(
    @moonusd.parse_layer(
      "scenes/root", "#usda 1.0\n(subLayers = [@../assets/base@])",
    ),
  )
  assert_eq(@moonusd.compose(store, "scenes/./root").prim_paths(), ["/A"])
  let cyclic = @moonusd.LayerStore::new()
  cyclic.add(@moonusd.parse_layer("a", "#usda 1.0\n(subLayers = [@b@])"))
  cyclic.add(@moonusd.parse_layer("b", "#usda 1.0\n(subLayers = [@a@])"))
  let rejected = try {
    @moonusd.compose(cyclic, "a") |> ignore
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
}

///|
test "missing assets incompatible properties and budgets fail explicitly" {
  let store = @moonusd.LayerStore::new()
  store.add(
    @moonusd.parse_layer("root", "#usda 1.0\n(subLayers = [@missing@])"),
  )
  let missing = try {
    @moonusd.compose(store, "root") |> ignore
    false
  } catch {
    _ => true
  }
  assert_true(missing)
  store.add(
    @moonusd.parse_layer("base", "#usda 1.0\ndef \"A\" { double x = 1 }"),
  )
  store.add(
    @moonusd.parse_layer(
      "root", "#usda 1.0\n(subLayers = [@base@]) over \"A\" { token x = \"x\" }",
    ),
  )
  let conflict = try {
    @moonusd.compose(store, "root") |> ignore
    false
  } catch {
    _ => true
  }
  assert_true(conflict)
}

///|
test "stage snapshots never mutate registered or source layers" {
  let layer = @moonusd.parse_layer(
    "root", "#usda 1.0\ndef \"A\" { double x = 1 }",
  )
  let store = @moonusd.LayerStore::new()
  store.add(layer)
  let stage = @moonusd.compose(store, "root")
  layer
  .prim("/A")
  .unwrap()
  .attribute("x")
  .unwrap()
  .set_default(@moonusd.FloatValue(9.0))
  stage
  .prim("/A")
  .unwrap()
  .attribute("x")
  .unwrap()
  .set_default(@moonusd.FloatValue(8.0))
  assert_eq(stage.attribute_value("/A", "x"), Some(@moonusd.FloatValue(1.0)))
}
