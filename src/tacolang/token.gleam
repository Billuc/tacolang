//// Tokens produced by the lexer.
////
//// Every token records the source location of its first character so that the
//// parser and the diagnostic renderer can point at the exact spot.

/// A one-based source position. `column` counts characters, not bytes.
pub type Loc {
  Loc(line: Int, column: Int)
}

pub type TokenKind {
  // Layout
  Newline
  Eof

  // Literals
  IntLiteral(value: Int)
  FloatLiteral(value: Float)
  StringLiteral(value: String)
  BoolLiteral(value: Bool)

  // Names. The lexer decides which class a name belongs to from its first
  // character, so the parser never has to guess.
  /// A name starting with a lower case letter: a variable, parameter, field,
  /// label, function or value macro.
  Variable(name: String)
  /// A name starting with an upper case letter: a type or a variant. The lexer
  /// cannot tell those two apart, so only the type checker can.
  TypeName(name: String)
  /// `_`, or any name starting with `_`.
  Hole

  // Keywords
  TypeKeyword
  FnKeyword
  CaseKeyword
  IsKeyword
  ElseKeyword
  LetKeyword

  // Punctuation
  LeftParen
  RightParen
  LeftBrace
  RightBrace
  Comma
  Colon
  Equals
  Arrow
  Pipe
  At
  Dot

  // Operators
  Plus
  Minus
  Star
  Slash
  Percent
  EqualEqual
  BangEqual
  Less
  LessEqual
  Greater
  GreaterEqual
  AmpAmp
  PipePipe
  Bang
}

pub type Token {
  Token(kind: TokenKind, lexeme: String, loc: Loc)
}

/// The token used when the end of the token list is reached. The lexer always
/// emits a real `Eof` token, so this only guards against programmer error.
pub fn eof_token(loc: Loc) -> Token {
  Token(kind: Eof, lexeme: "", loc: loc)
}

/// How a token is named in a "found ..." part of an error message. Tokens with
/// no useful text of their own are described instead.
pub fn found(token: Token) -> String {
  case token.kind {
    Eof -> "end of file"
    Newline -> "a line break"
    StringLiteral(_) -> "a string"
    TypeName(name) -> "the type or variant name `" <> name <> "`"
    Variable(name) -> "the name `" <> name <> "`"
    _ -> "`" <> token.lexeme <> "`"
  }
}
