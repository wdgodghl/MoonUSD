///|
test "absolute paths traverse and append" {
  let path = @moonusd.PrimPath::parse("/World/Car")
  assert_eq(path.name(), "Car")
  assert_eq(path.parent().unwrap().to_string(), "/World")
  assert_eq(path.child("Wheel").to_string(), "/World/Car/Wheel")
  assert_eq(@moonusd.PrimPath::root().parent(), None)
}

///|
test "prefix replacement respects component boundaries" {
  let source = @moonusd.PrimPath::parse("/Asset")
  let destination = @moonusd.PrimPath::parse("/World/Car")
  let wheel = @moonusd.PrimPath::parse("/Asset/Wheel")
  assert_eq(
    wheel.replace_prefix(source, destination).to_string(),
    "/World/Car/Wheel",
  )
  assert_false(source.contains(@moonusd.PrimPath::parse("/AssetExtra")))
  assert_eq(
    wheel.replace_prefix(@moonusd.PrimPath::root(), destination).to_string(),
    "/World/Car/Asset/Wheel",
  )
}

///|
test "malformed and unsupported prim identifiers are rejected" {
  for
    text in [
      "", "World", "/World/", "/World//Car", "/../Car", "/1Car", "/Car.attr", "/Car{v=x}",
    ] {
    let rejected = try {
      @moonusd.PrimPath::parse(text) |> ignore
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}

///|
test "namespaced property names are validated" {
  for name in ["size", "xformOp:translate", "primvars:displayColor"] {
    assert_true(@moonusd.valid_property_name(name))
  }
  for name in ["", ":size", "size:", "a::b", "1value", "has space"] {
    assert_false(@moonusd.valid_property_name(name))
  }
}
