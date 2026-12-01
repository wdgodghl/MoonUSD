///|
#derive(Eq, @debug.Debug)
pub(all) enum TokenKind {
  Word(String)
  Quoted(String)
  AssetToken(String)
  PathToken(String)
  NumberToken(String)
  Symbol(Char)
  End
}

///|
#derive(Eq, @debug.Debug)
pub struct LexToken {
  kind : TokenKind
  line : Int32
  column : Int32
}

///|
pub fn LexToken::kind(self : LexToken) -> TokenKind {
  self.kind
}

///|
pub fn LexToken::line(self : LexToken) -> Int32 {
  self.line
}

///|
pub fn LexToken::column(self : LexToken) -> Int32 {
  self.column
}

///|
priv struct Scanner {
  chars : Array[Char]
  mut index : Int32
  mut line : Int32
  mut column : Int32
}

///|
fn Scanner::peek(self : Scanner) -> Char {
  if self.index < self.chars.length() {
    self.chars[self.index]
  } else {
    '\u{0}'
  }
}

///|
fn Scanner::take(self : Scanner) -> Char {
  let c = self.chars[self.index]
  self.index += 1
  if c == '\n' {
    self.line += 1
    self.column = 1
  } else {
    self.column += 1
  }
  c
}

///|
fn digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn word_start(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

///|
fn Scanner::delimited(
  self : Scanner,
  delimiter : Char,
  escapes : Bool,
) -> String raise UsdError {
  let start_line = self.line
  let start_column = self.column
  self.take() |> ignore
  let text = StringBuilder()
  while self.index < self.chars.length() {
    let c = self.take()
    if c == delimiter {
      return text.to_string()
    }
    if c == '\n' || c == '\r' {
      raise ParseError(start_line, start_column, "unterminated delimited value")
    }
    if escapes && c == '\\' {
      if self.index == self.chars.length() {
        break
      }
      let escaped = match self.take() {
        'n' => '\n'
        'r' => '\r'
        't' => '\t'
        '"' => '"'
        '\\' => '\\'
        _ =>
          raise ParseError(
            self.line,
            self.column - 1,
            "unsupported string escape",
          )
      }
      text.write_char(escaped)
    } else {
      text.write_char(c)
    }
  }
  raise ParseError(start_line, start_column, "unterminated delimited value")
}

///|
/// Tokenize USDA with bounded input and one-based Unicode-scalar source positions.
pub fn tokenize(
  source : String,
  max_tokens~ : Int32 = 200000,
  max_source_units~ : Int32 = 2000000,
) -> Array[LexToken] raise UsdError {
  if max_tokens < 1 ||
    max_source_units < 1 ||
    source.length() > max_source_units {
    raise LimitExceeded("USDA source or token budget")
  }
  let first_line = source.split("\n").next().unwrap_or("").trim().to_owned()
  if first_line != "#usda 1.0" {
    raise ParseError(1, 1, "expected #usda 1.0 header")
  }
  let scanner = Scanner::{
    chars: source.to_array(),
    index: 0,
    line: 1,
    column: 1,
  }
  let tokens = []
  while scanner.index < scanner.chars.length() {
    let c = scanner.peek()
    if c == ' ' || c == '\t' || c == '\r' || c == '\n' {
      scanner.take() |> ignore
      continue
    }
    if c == '#' {
      while scanner.index < scanner.chars.length() && scanner.peek() != '\n' {
        scanner.take() |> ignore
      }
      continue
    }
    if tokens.length() >= max_tokens {
      raise LimitExceeded("USDA token budget")
    }
    let line = scanner.line
    let column = scanner.column
    let kind = if c == '"' {
      Quoted(scanner.delimited('"', true))
    } else if c == '@' {
      AssetToken(scanner.delimited('@', false))
    } else if c == '<' {
      PathToken(scanner.delimited('>', false))
    } else if word_start(c) {
      let text = StringBuilder()
      while scanner.index < scanner.chars.length() &&
            (
              word_start(scanner.peek()) ||
              digit(scanner.peek()) ||
              scanner.peek() == ':' ||
              scanner.peek() == '.'
            ) {
        text.write_char(scanner.take())
      }
      Word(text.to_string())
    } else if digit(c) || c == '+' || c == '-' || c == '.' {
      let text = StringBuilder()
      while scanner.index < scanner.chars.length() &&
            (
              digit(scanner.peek()) ||
              scanner.peek() == '+' ||
              scanner.peek() == '-' ||
              scanner.peek() == '.' ||
              scanner.peek() == 'e' ||
              scanner.peek() == 'E'
            ) {
        text.write_char(scanner.take())
      }
      NumberToken(text.to_string())
    } else if c == '{' ||
      c == '}' ||
      c == '[' ||
      c == ']' ||
      c == '(' ||
      c == ')' ||
      c == '=' ||
      c == ',' ||
      c == ';' ||
      c == ':' {
      Symbol(scanner.take())
    } else {
      raise ParseError(line, column, "unexpected character: " + c.to_string())
    }
    tokens.push({ kind, line, column, })
  }
  tokens.push({ kind: End, line: scanner.line, column: scanner.column, })
  tokens
}
