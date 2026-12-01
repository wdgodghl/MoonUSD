///|
test "USDA parser diagnostics identify layer and source coordinates" {
  let failure = try {
    @moonusd.parse_layer(
      "assets/broken.usda", "#usda 1.0\ndef \"A\" {\n double x =\n}",
    )
    |> ignore
    ""
  } catch {
    error => error.to_string()
  }
  assert_true(failure.contains("assets/broken.usda"))
  assert_true(failure.contains("ParseError(4, 1"))
}

///|
test "dependency discovery includes sublayers and reference list opinions" {
  let layer = @moonusd.parse_layer(
    "root", "#usda 1.0\n(subLayers = [@base@]) def \"A\" (prepend references = @asset@</X> delete references = @removed@</X>) {}",
  )
  assert_eq(layer.dependencies(), ["asset", "base", "removed"])
}
