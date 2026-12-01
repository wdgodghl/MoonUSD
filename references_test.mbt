///|
test "external defaultPrim references remap descendants and relationship paths" {
  let asset = @moonusd.parse_layer(
    "assets/cube.usda", "#usda 1.0\n(defaultPrim = \"Asset\") def Xform \"Asset\" { double scale = 1 def Cube \"Mesh\" { double size = 2 rel owner = </Asset> rel source = </Asset/Mesh.size> } }",
  )
  let scene = @moonusd.parse_layer(
    "scene.usda", "#usda 1.0\ndef Xform \"World\" { def \"Box\" (prepend references = @assets/cube.usda@) { double scale = 3 } }",
  )
  let store = @moonusd.LayerStore::new()
  store.add(asset)
  store.add(scene)
  let stage = @moonusd.compose(store, "scene.usda")
  assert_eq(stage.prim_paths(), ["/World", "/World/Box", "/World/Box/Mesh"])
  assert_eq(
    stage.attribute_value("/World/Box", "scale"),
    Some(@moonusd.FloatValue(3.0)),
  )
  assert_eq(
    stage.attribute_value("/World/Box/Mesh", "size"),
    Some(@moonusd.FloatValue(2.0)),
  )
  assert_eq(
    stage.prim("/World/Box/Mesh").unwrap().relationship("owner"),
    Some(["/World/Box"]),
  )
  assert_eq(
    stage.prim("/World/Box/Mesh").unwrap().relationship("source"),
    Some(["/World/Box/Mesh.size"]),
  )
  assert_eq(asset.prim_paths(), ["/Asset", "/Asset/Mesh"])
  assert_eq(scene.prim_paths(), ["/World", "/World/Box"])
}

///|
test "reference list edits compose and assets are anchored to their authoring layer" {
  let store = @moonusd.LayerStore::new()
  store.add(
    @moonusd.parse_layer(
      "assets/a", "#usda 1.0\ndef \"A\" { int x = 1 int a = 1 }",
    ),
  )
  store.add(
    @moonusd.parse_layer(
      "assets/b", "#usda 1.0\ndef \"B\" { int x = 2 int b = 2 }",
    ),
  )
  store.add(
    @moonusd.parse_layer(
      "layers/base", "#usda 1.0\ndef \"Box\" (references = [@../assets/a@</A>, @../assets/b@</B>]) {}",
    ),
  )
  store.add(
    @moonusd.parse_layer(
      "root", "#usda 1.0\n(subLayers = [@layers/base@]) over \"Box\" (delete references = @assets/a@</A>) {}",
    ),
  )
  let stage = @moonusd.compose(store, "root")
  assert_eq(stage.attribute_value("/Box", "x"), Some(@moonusd.IntValue(2L)))
  assert_eq(stage.attribute_value("/Box", "a"), None)
  let ordered = @moonusd.parse_layer(
    "ordered", "#usda 1.0\ndef \"Box\" (prepend references = [@assets/a@</A>, @assets/b@</B>]) {}",
  )
  store.add(ordered)
  assert_eq(
    @moonusd.compose(store, "ordered").attribute_value("/Box", "x"),
    Some(@moonusd.IntValue(1L)),
  )
  assert_eq(
    ordered,
    @moonusd.parse_layer("ordered", @moonusd.write_layer(ordered)),
  )
}

///|
test "internal references and local descendant opinions retain their strength" {
  let store = @moonusd.LayerStore::new()
  store.add(
    @moonusd.parse_layer(
      "scene", "#usda 1.0\ndef \"Asset\" { def \"Child\" { int x = 1 } } def \"Other\" { int x = 2 } def \"Copy\" (references = </Asset>) { over \"Child\" (references = </Other>) { int x = 3 } }",
    ),
  )
  let stage = @moonusd.compose(store, "scene")
  assert_eq(
    stage.attribute_value("/Copy/Child", "x"),
    Some(@moonusd.IntValue(3L)),
  )
  assert_eq(stage.prim("/Copy").unwrap().references(), [])
  let flattened = stage.to_layer("flat")
  assert_eq(
    flattened,
    @moonusd.parse_layer("flat", @moonusd.write_layer(flattened)),
  )
}

///|
test "reference cycles missing targets and absent defaultPrim are diagnosed" {
  for
    source in [
      "#usda 1.0\ndef \"A\" (references = </A>) {}", "#usda 1.0\ndef \"A\" (references = </Missing>) {}",
      "#usda 1.0\ndef \"A\" (references = @missing@) {}", "#usda 1.0\ndef \"A\" (references = @scene@) {}",
    ] {
    let store = @moonusd.LayerStore::new()
    store.add(@moonusd.parse_layer("scene", source))
    let rejected = try {
      @moonusd.compose(store, "scene") |> ignore
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}

///|
test "unsupported reference offsets and unrepresentable relationship opinions fail" {
  for
    source in [
      "#usda 1.0\ndef \"A\" (references = @x@</X> (offset = 2)) {}", "#usda 1.0\ndef \"A\" { rel target }",
      "#usda 1.0\ndef \"A\" (references = </B> prepend references = </C>) {}",
    ] {
    let rejected = try {
      @moonusd.parse_layer("x", source) |> ignore
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}

///|
test "activation and instancing metadata cannot silently alter composition" {
  for
    source in [
      "#usda 1.0\ndef \"A\" (active = false) {}", "#usda 1.0\ndef \"A\" (instanceable = true) {}",
    ] {
    let store = @moonusd.LayerStore::new()
    let layer = @moonusd.parse_layer("scene", source)
    assert_eq(layer, @moonusd.parse_layer("scene", @moonusd.write_layer(layer)))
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
}
