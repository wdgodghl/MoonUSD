///|
/// Recoverable errors at the scene-data and interchange boundaries.
#derive(Eq, @debug.Debug)
pub(all) suberror UsdError {
  InvalidPath(String)
  ParseError(Int32, Int32, String)
  Unsupported(String)
  CompositionError(String)
  LimitExceeded(String)
  TypeMismatch(String)
  LayerError(String, UsdError)
}

///|
pub impl Show for UsdError with fn output(self, logger) {
  logger.write_string(@debug.Debug::to_repr(self).to_string())
}

///|
pub fn UsdError::to_string(self : UsdError) -> String {
  Show::to_string(self)
}

///|
/// Library version. Supported USD behavior is documented separately.
pub fn version() -> String {
  "0.1.1"
}
