///|
/// Generate an exchangeable triangle through the public authoring API.
fn main {
  try {
    let layer = @moonusd.Layer::new("mesh.usda")
    layer.set_metadata("defaultPrim", @moonusd.StringValue("Triangle"))
    layer.set_metadata("upAxis", @moonusd.TokenValue("Y"))
    layer.set_metadata("metersPerUnit", @moonusd.FloatValue(1.0))
    let mesh = layer.define_prim("/Triangle", type_name="Mesh")
    mesh.set_attribute(
      @moonusd.Attribute::new(
        "points",
        "point3f[]",
        value=@moonusd.ArrayValue([
          @moonusd.TupleValue([0.0, 0.0, 0.0]),
          @moonusd.TupleValue([1.0, 0.0, 0.0]),
          @moonusd.TupleValue([0.0, 1.0, 0.0]),
        ]),
      ),
    )
    mesh.set_attribute(
      @moonusd.Attribute::new(
        "faceVertexCounts",
        "int[]",
        value=@moonusd.ArrayValue([@moonusd.IntValue(3L)]),
      ),
    )
    mesh.set_attribute(
      @moonusd.Attribute::new(
        "faceVertexIndices",
        "int[]",
        value=@moonusd.ArrayValue([
          @moonusd.IntValue(0L),
          @moonusd.IntValue(1L),
          @moonusd.IntValue(2L),
        ]),
      ),
    )
    mesh.set_attribute(
      @moonusd.Attribute::new(
        "subdivisionScheme",
        "token",
        value=@moonusd.TokenValue("none"),
        uniform=true,
      ),
    )
    let color = @moonusd.Attribute::new(
      "primvars:displayColor",
      "color3f[]",
      value=@moonusd.ArrayValue([@moonusd.TupleValue([0.25, 0.5, 1.0])]),
    )
    color.set_metadata("interpolation", @moonusd.TokenValue("constant"))
    mesh.set_attribute(color)
    println(@moonusd.write_layer(layer))
  } catch {
    error => println(error.to_string())
  }
}
