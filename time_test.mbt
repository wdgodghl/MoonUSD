///|
test "time sample queries interpolate float tuples arrays and hold discrete values" {
  let layer = @moonusd.parse_layer(
    "animation", "#usda 1.0\ndef \"A\" { double x = 99 double x.timeSamples = { 0: 0, 10: 10 } double3 p.timeSamples = { 0: (0, 2, 4), 10: (10, 12, 14) } int n.timeSamples = { 0: 1, 10: 2 } double[] a.timeSamples = { 0: [0, 2], 10: [10, 12] } }",
  )
  let a = layer.prim("/A").unwrap()
  assert_eq(
    a.attribute("x").unwrap().default_value(),
    Some(@moonusd.FloatValue(99.0)),
  )
  assert_eq(
    a.attribute("x").unwrap().value_at(5.0),
    Some(@moonusd.FloatValue(5.0)),
  )
  assert_eq(
    a.attribute("x").unwrap().value_at(-2.0),
    Some(@moonusd.FloatValue(0.0)),
  )
  assert_eq(
    a.attribute("x").unwrap().value_at(12.0),
    Some(@moonusd.FloatValue(10.0)),
  )
  assert_eq(
    a.attribute("x").unwrap().value_at(5.0, interpolation=@moonusd.Held),
    Some(@moonusd.FloatValue(0.0)),
  )
  assert_eq(
    a.attribute("p").unwrap().value_at(5.0),
    Some(@moonusd.TupleValue([5.0, 7.0, 9.0])),
  )
  assert_eq(
    a.attribute("n").unwrap().value_at(5.0),
    Some(@moonusd.IntValue(1L)),
  )
  assert_eq(
    a.attribute("n").unwrap().value_at(10.0),
    Some(@moonusd.IntValue(2L)),
  )
  assert_eq(
    a.attribute("a").unwrap().value_at(5.0),
    Some(
      @moonusd.ArrayValue([@moonusd.FloatValue(5.0), @moonusd.FloatValue(7.0)]),
    ),
  )
  assert_eq(
    layer,
    @moonusd.parse_layer("animation", @moonusd.write_layer(layer)),
  )
}

///|
test "sample maps are replaced by stronger samples and suppressed by stronger defaults" {
  let store = @moonusd.LayerStore::new()
  store.add(
    @moonusd.parse_layer(
      "weak", "#usda 1.0\ndef \"A\" { double x = 8 double x.timeSamples = { 0: 0, 10: 10 } double y.timeSamples = { 0: 0, 10: 10 } }",
    ),
  )
  store.add(
    @moonusd.parse_layer(
      "strong", "#usda 1.0\n(subLayers = [@weak@]) over \"A\" { double x.timeSamples = { 2: 20, 8: 80 } double y = 3 }",
    ),
  )
  let stage = @moonusd.compose(store, "strong")
  assert_eq(stage.attribute_value("/A", "x"), Some(@moonusd.FloatValue(8.0)))
  assert_eq(stage.value_at("/A", "x", 5.0), Some(@moonusd.FloatValue(50.0)))
  assert_eq(stage.value_at("/A", "x", 0.0), Some(@moonusd.FloatValue(20.0)))
  assert_eq(stage.value_at("/A", "y", 5.0), Some(@moonusd.FloatValue(3.0)))
}

///|
test "sample authoring validates duplicates uniform values and owned copies" {
  for
    source in [
      "#usda 1.0\ndef \"A\" { double x.timeSamples = { 1: 2, 1: 3 } }", "#usda 1.0\ndef \"A\" { uniform double x.timeSamples = { 1: 2 } }",
      "#usda 1.0\ndef \"A\" { int x.timeSamples = { 1: 2.5 } }", "#usda 1.0\ndef \"A\" { double x.timeSamples = { 1: None } }",
    ] {
    assert_true(
      try {
        @moonusd.parse_layer("bad", source) |> ignore
        false
      } catch {
        _ => true
      },
    )
  }
  let attr = @moonusd.Attribute::new("x", "double")
  attr.set_time_sample(10.0, @moonusd.FloatValue(1.0))
  attr.set_time_sample(0.0, @moonusd.FloatValue(0.0))
  attr.set_time_sample(10.0, @moonusd.FloatValue(2.0))
  let copy = attr.time_samples()
  copy.clear()
  assert_eq(attr.time_samples().length(), 2)
  assert_eq(attr.value_at(5.0), Some(@moonusd.FloatValue(1.0)))
}
