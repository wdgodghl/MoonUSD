///|
test "USDA tokens carry exact source positions" {
  let tokens = @moonusd.tokenize(
    "#usda 1.0\ndef Xform \"World\" { double size = -2.5e+2 }",
  )
  assert_eq(tokens[0].kind(), @moonusd.Word("def"))
  assert_eq(tokens[0].line(), 2)
  assert_eq(tokens[2].kind(), @moonusd.Quoted("World"))
  assert_eq(tokens[2].column(), 11)
  assert_eq(tokens[7].kind(), @moonusd.NumberToken("-2.5e+2"))
}

///|
test "comments assets paths escaped strings and unicode" {
  let tokens = @moonusd.tokenize(
    "#usda 1.0\n# comment\n@asset.usda@ </World/Car> \"中文\\n\\\"text\\\"\"",
  )
  assert_eq(tokens[0].kind(), @moonusd.AssetToken("asset.usda"))
  assert_eq(tokens[1].kind(), @moonusd.PathToken("/World/Car"))
  assert_eq(tokens[2].kind(), @moonusd.Quoted("中文\n\"text\""))
}

///|
test "invalid headers strings and unknown punctuation fail" {
  for
    source in [
      "def Xform \"World\" {}", "#usda 1.0bad\n", "#usda 1.0\n\"broken", "#usda 1.0\n@broken",
      "#usda 1.0\n!", "#usda 1.0\n\"\\q\"",
    ] {
    let rejected = try {
      @moonusd.tokenize(source) |> ignore
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}

///|
test "lexer enforces source and token budgets" {
  let token_limit = try {
    @moonusd.tokenize("#usda 1.0\na b", max_tokens=1) |> ignore
    false
  } catch {
    _ => true
  }
  let source_limit = try {
    @moonusd.tokenize("#usda 1.0", max_source_units=3) |> ignore
    false
  } catch {
    _ => true
  }
  assert_true(token_limit)
  assert_true(source_limit)
}
