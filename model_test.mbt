///|
test "author a reusable scene layer" {
  let layer = @moonusd.Layer::new("scene.usda")
  let prim = layer.define_prim("/World/Car", type_name="Xform")
  prim.set_attribute(
    @moonusd.Attribute::new("size", "double", value=@moonusd.FloatValue(2.0)),
  )
  prim.set_relationship("material:binding", ["/World/Looks/Paint"])
  assert_eq(layer.prim_paths(), ["/World", "/World/Car"])
  assert_eq(
    layer.prim("/World/Car").unwrap().attribute("size").unwrap().default_value(),
    Some(@moonusd.FloatValue(2.0)),
  )
  assert_eq(prim.relationship("material:binding"), Some(["/World/Looks/Paint"]))
}

///|
test "layer copies isolate attribute and metadata edits" {
  let layer = @moonusd.Layer::new("asset.usda")
  let prim = layer.define_prim("/Car", type_name="Xform")
  prim.set_attribute(
    @moonusd.Attribute::new("size", "double", value=@moonusd.FloatValue(1.0)),
  )
  let copy = layer.copy()
  prim.attribute("size").unwrap().set_default(@moonusd.FloatValue(7.0))
  assert_eq(
    copy.prim("/Car").unwrap().attribute("size").unwrap().default_value(),
    Some(@moonusd.FloatValue(1.0)),
  )
  layer.set_metadata("upAxis", @moonusd.TokenValue("Y"))
  assert_eq(copy.metadata("upAxis"), None)
}

///|
test "property namespace cannot mix attribute and relationship" {
  let prim = @moonusd.PrimSpec::new("/Car", @moonusd.Def)
  prim.set_attribute(@moonusd.Attribute::new("target", "token"))
  let rejected = try {
    prim.set_relationship("target", ["/World"])
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
  let malformed = try {
    prim.set_relationship("other", ["relative/path"])
    false
  } catch {
    _ => true
  }
  assert_true(malformed)
}

///|
test "metadata sublayers and sorted names are stable" {
  let layer = @moonusd.Layer::new("scene.usda")
  layer.add_sublayer("lighting.usda")
  layer.add_sublayer("model.usda")
  assert_eq(layer.sublayers(), ["lighting.usda", "model.usda"])
  let prim = layer.define_prim("/World")
  prim.set_attribute(@moonusd.Attribute::new("z", "bool"))
  prim.set_attribute(@moonusd.Attribute::new("a", "token"))
  assert_eq(prim.attribute_names(), ["a", "z"])
}
