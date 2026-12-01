///|
test "acceptance failures cover malformed data dependencies variants and budgets" {
  let invalid_sources = [
    "#usda 1.0\ndef \"bad/name\" {}", "#usda 1.0\ndef \"A\" { int x = 2147483648 }",
    "#usda 1.0\ndef \"A\" { float x = 1e50 }", "#usda 1.0\ndef \"A\" { double x = }",
    "#usda 1.0\ndef \"A\" { int x = 1 int x = 2 }", "#usda 1.0\ndef \"A\" { int x = 1.5 }",
    "#usda 1.0\ndef \"A\" { variantSet \"a\" = { \"v\" { def \"B\" (references = </X>) {} } } }",
    "#usda 1.0\ndef \"A\" { variantSet \"a\" = { \"v\" { variantSet \"nested\" = {} } } }",
  ]
  for source in invalid_sources {
    assert_true(
      try {
        @moonusd.parse_layer("bad.usda", source) |> ignore
        false
      } catch {
        _ => true
      },
    )
  }
  for
    source in [
      "#usda 1.0\n(subLayers = [@missing@])", "#usda 1.0\ndef \"A\" (references = </Missing>) {}",
      "#usda 1.0\n(subLayers = [@scene@])", "#usda 1.0\ndef \"A\" (references = </A>) {}",
      "#usda 1.0\ndef \"A\" (variants = { string lod = \"missing\" }) { variantSet \"lod\" = { \"high\" {} } }",
    ] {
    let store = @moonusd.LayerStore::new()
    store.add(@moonusd.parse_layer("scene", source))
    assert_true(
      try {
        @moonusd.compose(store, "scene") |> ignore
        false
      } catch {
        _ => true
      },
    )
  }
  assert_true(
    try {
      @moonusd.parse_layer(
        "x",
        "#usda 1.0\ndef \"A\" {} def \"B\" {}",
        max_prims=1,
      )
      |> ignore
      false
    } catch {
      _ => true
    },
  )
}
