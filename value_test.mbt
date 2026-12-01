///|
test "scalar value types and signed integer bounds" {
  assert_eq(
    @moonusd.IntValue(9223372036854775807L).to_json().stringify(),
    "9223372036854775807",
  )
  @moonusd.BoolValue(true).validate("bool")
  @moonusd.IntValue(9223372036854775807L).validate("int64")
  @moonusd.IntValue(-2147483648L).validate("int")
  @moonusd.TokenValue("render").validate("token")
  @moonusd.AssetValue("textures/albedo.png").validate("asset")
  let invalid = try {
    @moonusd.IntValue(2147483648L).validate("int")
    false
  } catch {
    _ => true
  }
  assert_true(invalid)
}

///|
test "typed vectors and arrays reject mismatched elements" {
  @moonusd.TupleValue([0.2, 0.4, 0.6]).validate("color3f")
  @moonusd.ArrayValue([@moonusd.FloatValue(1.0), @moonusd.FloatValue(2.0)]).validate(
    "double[]",
  )
  for
    pair in [
      (@moonusd.TupleValue([1.0, 2.0]), "float3"),
      (@moonusd.ArrayValue([@moonusd.TokenValue("x")]), "int[]"),
      (@moonusd.StringValue("x"), "token"),
    ] {
    let rejected = try {
      pair.0.validate(pair.1)
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}

///|
test "unknown schema types are explicit unsupported errors" {
  assert_false(@moonusd.supported_type("notAType"))
  assert_false(@moonusd.supported_type("double[][]"))
  assert_true(@moonusd.supported_type("point3f[]"))
  let rejected = try {
    @moonusd.ValueBlock.validate("notAType")
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
}

///|
test "copying a nested value isolates mutable buffers" {
  let tuple = [1.0, 2.0, 3.0]
  let original = @moonusd.ArrayValue([@moonusd.TupleValue(tuple)])
  let copied = original.copy()
  tuple[0] = 9.0
  assert_eq(copied, @moonusd.ArrayValue([@moonusd.TupleValue([1.0, 2.0, 3.0])]))
}
