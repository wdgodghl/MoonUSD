///|
#derive(Eq, @debug.Debug)
pub(all) enum Interpolation {
  Linear
  Held
}

///|
pub fn Attribute::set_time_sample(
  self : Attribute,
  time : Double,
  value : Value,
) -> Unit raise UsdError {
  if !time.is_finite() {
    raise TypeMismatch("non-finite time code")
  }
  if self.uniform {
    raise Unsupported("time samples on uniform attribute")
  }
  if value is ValueBlock {
    raise Unsupported("time-sample value blocks")
  }
  let value = value.normalized(self.type_name)
  self.samples_authored = true
  for i in 0..<self.samples.length() {
    if self.samples[i].0 == time {
      self.samples[i] = (time, value.copy())
      return
    }
  }
  self.samples.push((time, value.copy()))
  self.samples.sort_by((a, b) => a.0.compare(b.0))
}

///|
pub fn Attribute::time_samples(self : Attribute) -> Array[(Double, Value)] {
  self.samples.map(x => (x.0, x.1.copy()))
}

///|
fn interpolate_value(a : Value, b : Value, alpha : Double) -> Value {
  match (a, b) {
    (FloatValue(x), FloatValue(y)) => FloatValue(x * (1.0 - alpha) + y * alpha)
    (TupleValue(xs), TupleValue(ys)) if xs.length() == ys.length() => {
      let values = []
      for i in 0..<xs.length() {
        values.push(xs[i] * (1.0 - alpha) + ys[i] * alpha)
      }
      TupleValue(values)
    }
    (ArrayValue(xs), ArrayValue(ys)) if xs.length() == ys.length() => {
      let values = []
      for i in 0..<xs.length() {
        values.push(interpolate_value(xs[i], ys[i], alpha))
      }
      ArrayValue(values)
    }
    _ => a.copy()
  }
}

///|
/// Query a numeric time code; without samples, use the authored default.
pub fn Attribute::value_at(
  self : Attribute,
  time : Double,
  interpolation~ : Interpolation = Linear,
) -> Value? raise UsdError {
  if !time.is_finite() {
    raise TypeMismatch("non-finite time code")
  }
  if self.samples.is_empty() {
    return match self.default_value {
      Some(ValueBlock) | None => None
      Some(value) => Some(value.copy())
    }
  }
  if time <= self.samples[0].0 {
    return Some(self.samples[0].1.copy())
  }
  for i in 1..<self.samples.length() {
    let upper = self.samples[i]
    let lower = self.samples[i - 1]
    if time == upper.0 {
      return Some(upper.1.copy())
    }
    if time < upper.0 {
      return Some(
        if interpolation == Held {
          lower.1.copy()
        } else {
          interpolate_value(
            lower.1,
            upper.1,
            (time - lower.0) / (upper.0 - lower.0),
          ).normalized(self.type_name)
        },
      )
    }
  }
  Some(self.samples[self.samples.length() - 1].1.copy())
}

///|
pub fn Stage::value_at(
  self : Stage,
  path : String,
  name : String,
  time : Double,
  interpolation~ : Interpolation = Linear,
) -> Value? raise UsdError {
  match self.layer.prims.get(path) {
    Some(prim) =>
      match prim.attributes.get(name) {
        Some(attr) => attr.value_at(time, interpolation~)
        None => None
      }
    None => None
  }
}

///|
fn Parser::time_samples(
  self : Parser,
  attribute : Attribute,
) -> Unit raise UsdError {
  if attribute.samples_authored {
    raise self.error("duplicate timeSamples: " + attribute.name)
  }
  attribute.samples_authored = true
  self.expect_symbol('=')
  self.expect_symbol('{')
  let times = []
  if !self.symbol('}') {
    while true {
      let time = self.number()
      if times.contains(time) {
        raise self.error("duplicate time code")
      }
      times.push(time)
      self.expect_symbol(':')
      let value = self.value(Some(attribute.type_name), 0)
      attribute.set_time_sample(time, value)
      if self.symbol('}') {
        break
      }
      self.expect_symbol(',')
      if self.symbol('}') {
        break
      }
    }
  }
}
