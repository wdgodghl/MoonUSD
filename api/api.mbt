///|
/// Host boundary: input and output are JSON strings; failures have an error field.
#export_name("inspectBundle")
pub fn inspect_bundle(source : String) -> String {
  @moonusd.inspect_bundle(@json.parse(source)).stringify() catch {
    error =>
      Json::object(Map([("error", Json::string(error.to_string()))])).stringify()
  }
}

///|
#export_name("layerDependencies")
pub fn layer_dependencies(identifier : String, source : String) -> String {
  Json::object(
    Map([
      (
        "assets",
        Json::array(
          @moonusd.parse_layer(identifier, source)
          .dependencies()
          .map(Json::string),
        ),
      ),
    ]),
  ).stringify() catch {
    error =>
      Json::object(Map([("error", Json::string(error.to_string()))])).stringify()
  }
}
