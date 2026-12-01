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
}

///|
/// Library version. Supported USD behavior is documented separately.
pub fn version() -> String {
  "0.1.0"
}
