///|
/// Compose a reusable animated asset, override it, and export a flattened USDA scene.
fn main {
  try {
    let asset = @moonusd.Layer::new("asset.usda")
    asset.set_metadata("defaultPrim", @moonusd.StringValue("Asset"))
    let cube = asset.define_prim("/Asset", type_name="Cube")
    let size = @moonusd.Attribute::new(
      "size",
      "double",
      value=@moonusd.FloatValue(2.0),
    )
    size.set_time_sample(0.0, @moonusd.FloatValue(1.0))
    size.set_time_sample(10.0, @moonusd.FloatValue(3.0))
    cube.set_attribute(size)
    let scene = @moonusd.parse_layer(
      "scene.usda", "#usda 1.0\ndef Xform \"World\" { def \"Box\" (prepend references = @asset.usda@) { custom token label = \"demo\" } }",
    )
    let store = @moonusd.LayerStore::new()
    store.add(asset)
    store.add(scene)
    let stage = @moonusd.compose(store, "scene.usda")
    println(
      "MoonUSD: animated size at frame 5 = " +
      stage.value_at("/World/Box", "size", 5.0).unwrap().to_json().stringify(),
    )
    println(@moonusd.write_layer(stage.to_layer("flattened.usda")))
  } catch {
    error => println("MoonUSD demo failed: " + error.to_string())
  }
}
