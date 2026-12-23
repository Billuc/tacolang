////
//// The lexer never fails: lexical problems become diagnostics and scanning
//// continues, so a single run can report every bad character in a file. The
//// newline token is significant, because TacoLang is parsed line by line.
////
//// Names are classified here rather than in the parser: a name starting with an
//// upper case letter is a type name (a type or a variant), any other name is a
//// variable name, and a name starting with `_` is a hole.

import gleam/float
import gleam/int
import gleam/list
import gleam/string
import tacolang/diagnostic.{type Diagnostic, error, labelled}
import tacolang/token.{
  type Loc, type Token, type TokenKind, AmpAmp, Arrow, At, Bang, BangEqual,
  BoolLiteral, CaseKeyword, Colon, Comma, Dot, ElseKeyword, Eof, EqualEqual,
  Equals, FloatLiteral, FnKeyword, Greater, GreaterEqual, Hole, IntLiteral,
  IsKeyword, LeftBrace, LeftParen, Less, LessEqual, LetKeyword, Loc, Minus,
  Newline, Percent, Pipe, PipePipe, Plus, RightBrace, RightParen, Slash, Star,
  StringLiteral, Token, TypeKeyword, TypeName, Variable,
}

type State {
  State(
    /// Graphemes that have not been consumed yet.
    rest: List(String),
    line: Int,
    column: Int,
    /// Tokens produced so far, in reverse order.
    tokens: List(Token),
    /// Diagnostics produced so far, in reverse order.
    diagnostics: List(Diagnostic),
  )
}

/// Scans a whole file. The token list always ends with `Eof`.
pub fn lex(source: String) -> #(List(Token), List(Diagnostic)) {
  let state =
    State(
      rest: string.to_graphemes(source),
      line: 1,
      column: 1,
      tokens: [],
      diagnostics: [],
    )
  let state = loop(state)
  let eof = Token(kind: Eof, lexeme: "", loc: Loc(state.line, state.column))

  #(list.reverse([eof, ..state.tokens]), list.reverse(state.diagnostics))
}

// --- Scanning loop --------------------------------------------------------

fn loop(state: State) -> State {
  case state.rest {
    [] -> state
    [char, ..] -> {
      let loc = Loc(state.line, state.column)

      case char {
        // `\r\n` is a single grapheme, and every line ending means the same
        // thing: a line break.
        "\n" | "\r" | "\r\n" -> loop(push(consume(state), Newline, char, loc))
        " " | "\t" -> loop(consume(state))
        "(" -> loop(push(consume(state), LeftParen, "(", loc))
        ")" -> loop(push(consume(state), RightParen, ")", loc))
        "{" -> loop(push(consume(state), LeftBrace, "{", loc))
        "}" -> loop(push(consume(state), RightBrace, "}", loc))
        "," -> loop(push(consume(state), Comma, ",", loc))
        ":" -> loop(push(consume(state), Colon, ":", loc))
        "." -> loop(push(consume(state), Dot, ".", loc))
        "@" -> loop(push(consume(state), At, "@", loc))
        "+" -> loop(push(consume(state), Plus, "+", loc))
        "*" -> loop(push(consume(state), Star, "*", loc))
        "%" -> loop(push(consume(state), Percent, "%", loc))
        "-" -> loop(minus_or_negative_number(state, loc))
        "/" ->
          case second_char(state) {
            Ok("/") -> loop(skip_comment(state))
            _ -> loop(push(consume(state), Slash, "/", loc))
          }
        "=" ->
          case second_char(state) {
            Ok("=") ->
              loop(push(consume(consume(state)), EqualEqual, "==", loc))
            _ -> loop(push(consume(state), Equals, "=", loc))
          }
        "!" ->
          case second_char(state) {
            Ok("=") -> loop(push(consume(consume(state)), BangEqual, "!=", loc))
            _ -> loop(push(consume(state), Bang, "!", loc))
          }
        "<" ->
          case second_char(state) {
            Ok("=") -> loop(push(consume(consume(state)), LessEqual, "<=", loc))
            _ -> loop(push(consume(state), Less, "<", loc))
          }
        ">" ->
          case second_char(state) {
            Ok("=") ->
              loop(push(consume(consume(state)), GreaterEqual, ">=", loc))
            _ -> loop(push(consume(state), Greater, ">", loc))
          }
        "|" ->
          case second_char(state) {
            Ok("|") -> loop(push(consume(consume(state)), PipePipe, "||", loc))
            _ -> loop(push(consume(state), Pipe, "|", loc))
          }
        "&" ->
          case second_char(state) {
            Ok("&") -> loop(push(consume(consume(state)), AmpAmp, "&&", loc))
            _ ->
              state
              |> report(labelled(
                "Unexpected `&`",
                loc,
                1,
                "write `&&` for logical and",
              ))
              |> consume
              |> loop
          }
        "\"" -> loop(read_string(consume(state), loc, ""))
        _ ->
          case is_digit(char) {
            True -> loop(read_number(state, loc, False))
            False ->
              case is_ident_start(char) {
                True -> loop(read_identifier(state, loc))
                False -> loop(unexpected_char(state, char, loc))
              }
          }
      }
    }
  }
}

// --- Token kinds ----------------------------------------------------------

fn unexpected_char(state: State, char: String, loc: Loc) -> State {
  state
  |> report(error(
    "Unexpected character `" <> char <> "`",
    loc,
    string.length(char),
  ))
  |> consume
}

fn skip_comment(state: State) -> State {
  case state.rest {
    [] -> state
    ["\n", ..] -> state
    _ -> skip_comment(consume(state))
  }
}

fn read_identifier(state: State, loc: Loc) -> State {
  let #(text, state) = take_while(state, is_ident_continue, "")
  push(state, keyword_or_identifier(text), text, loc)
}

fn keyword_or_identifier(text: String) -> TokenKind {
  case text {
    "type" -> TypeKeyword
    "fn" -> FnKeyword
    "case" -> CaseKeyword
    "is" -> IsKeyword
    "else" -> ElseKeyword
    "let" -> LetKeyword
    "True" -> BoolLiteral(True)
    "False" -> BoolLiteral(False)
    _ ->
      case is_hole_name(text) {
        True -> Hole
        False ->
          case is_type_name(text) {
            True -> TypeName(text)
            False -> Variable(text)
          }
      }
  }
}

/// An arrow, or a minus sign that belongs to the number after it.
fn minus_or_negative_number(state: State, loc: Loc) -> State {
  case second_char(state) {
    Ok(">") -> loop(push(consume(consume(state)), Arrow, "->", loc))
    Ok(next) ->
      case is_digit(next) {
        True -> loop(read_number(consume(state), loc, True))
        False -> loop(push(consume(state), Minus, "-", loc))
      }
    Error(_) -> loop(push(consume(state), Minus, "-", loc))
  }
}

fn read_number(state: State, loc: Loc, negative: Bool) -> State {
  let #(whole, state) = take_while(state, is_digit, "")

  case state.rest {
    [".", next, ..] ->
      case is_digit(next) {
        True -> {
          let #(fraction, state) = take_while(consume(state), is_digit, "")
          let text = number_text(negative, whole <> "." <> fraction)

          case float.parse(whole <> "." <> fraction) {
            Ok(value) ->
              push(
                state,
                FloatLiteral(signed_float(negative, value)),
                text,
                loc,
              )
            Error(_) -> {
              state
              |> report(error(
                "Float literal `" <> text <> "` is not a valid 64 bit float",
                loc,
                string.length(text),
              ))
              |> push(FloatLiteral(0.0), text, loc)
            }
          }
        }
        False -> finish_integer(state, whole, loc, negative)
      }
    _ -> finish_integer(state, whole, loc, negative)
  }
}

fn finish_integer(
  state: State,
  digits: String,
  loc: Loc,
  negative: Bool,
) -> State {
  let text = number_text(negative, digits)

  case int.parse(digits) {
    Ok(value) -> push(state, IntLiteral(signed_int(negative, value)), text, loc)
    Error(_) ->
      state
      |> report(error(
        "Integer literal `" <> text <> "` does not fit in a 64 bit integer",
        loc,
        string.length(text),
      ))
      |> push(IntLiteral(0), text, loc)
  }
}

fn number_text(negative: Bool, digits: String) -> String {
  case negative {
    True -> "-" <> digits
    False -> digits
  }
}

fn signed_int(negative: Bool, value: Int) -> Int {
  case negative {
    True -> -value
    False -> value
  }
}

fn signed_float(negative: Bool, value: Float) -> Float {
  case negative {
    True -> float.negate(value)
    False -> value
  }
}

fn read_string(state: State, loc: Loc, acc: String) -> State {
  case state.rest {
    [] -> unterminated_string(state, loc)
    ["\n", ..] -> unterminated_string(state, loc)
    ["\"", ..] ->
      push(consume(state), StringLiteral(acc), "\"" <> acc <> "\"", loc)
    ["\\", ..] -> read_escape(consume(state), loc, acc)
    [char, ..] -> read_string(consume(state), loc, acc <> char)
  }
}

fn read_escape(state: State, loc: Loc, acc: String) -> State {
  let escape_loc = Loc(state.line, state.column)

  case state.rest {
    [] -> unterminated_string(state, loc)
    ["n", ..] -> read_string(consume(state), loc, acc <> "\n")
    ["t", ..] -> read_string(consume(state), loc, acc <> "\t")
    ["r", ..] -> read_string(consume(state), loc, acc <> "\r")
    ["0", ..] -> read_string(consume(state), loc, acc <> "\u{0000}")
    ["\\", ..] -> read_string(consume(state), loc, acc <> "\\")
    ["\"", ..] -> read_string(consume(state), loc, acc <> "\"")
    [other, ..] ->
      state
      |> report(labelled(
        "Unknown escape sequence `\\" <> other <> "`",
        escape_loc,
        1,
        "expected one of \\n \\t \\r \\0 \\\\ \\\"",
      ))
      |> consume
      |> read_string(loc, acc <> other)
  }
}

fn unterminated_string(state: State, loc: Loc) -> State {
  report(
    state,
    labelled(
      "Unterminated string literal",
      loc,
      1,
      "this string is never closed",
    ),
  )
}

// --- Small helpers --------------------------------------------------------

fn consume(state: State) -> State {
  case state.rest {
    [] -> state
    ["\n", ..rest] ->
      State(..state, rest: rest, line: state.line + 1, column: 1)
    ["\r\n", ..rest] ->
      State(..state, rest: rest, line: state.line + 1, column: 1)
    ["\r", ..rest] ->
      State(..state, rest: rest, line: state.line + 1, column: 1)
    [_, ..rest] -> State(..state, rest: rest, column: state.column + 1)
  }
}

fn second_char(state: State) -> Result(String, Nil) {
  case state.rest {
    [_, second, ..] -> Ok(second)
    _ -> Error(Nil)
  }
}

fn push(state: State, kind: TokenKind, lexeme: String, loc: Loc) -> State {
  State(..state, tokens: [
    Token(kind: kind, lexeme: lexeme, loc: loc),
    ..state.tokens
  ])
}

fn report(state: State, diagnostic: Diagnostic) -> State {
  State(..state, diagnostics: [diagnostic, ..state.diagnostics])
}

fn take_while(
  state: State,
  predicate: fn(String) -> Bool,
  acc: String,
) -> #(String, State) {
  case state.rest {
    [] -> #(acc, state)
    [char, ..] ->
      case predicate(char) {
        True -> take_while(consume(state), predicate, acc <> char)
        False -> #(acc, state)
      }
  }
}

fn is_digit(char: String) -> Bool {
  case char {
    "0" | "1" | "2" | "3" | "4" | "5" | "6" | "7" | "8" | "9" -> True
    _ -> False
  }
}

fn is_type_name(text: String) -> Bool {
  case string.first(text) {
    Ok(first) -> string.lowercase(first) != first
    Error(_) -> False
  }
}

fn is_hole_name(text: String) -> Bool {
  string.starts_with(text, "_")
}

fn is_ident_start(char: String) -> Bool {
  case char {
    "a"
    | "b"
    | "c"
    | "d"
    | "e"
    | "f"
    | "g"
    | "h"
    | "i"
    | "j"
    | "k"
    | "l"
    | "m"
    | "n"
    | "o"
    | "p"
    | "q"
    | "r"
    | "s"
    | "t"
    | "u"
    | "v"
    | "w"
    | "x"
    | "y"
    | "z"
    | "A"
    | "B"
    | "C"
    | "D"
    | "E"
    | "F"
    | "G"
    | "H"
    | "I"
    | "J"
    | "K"
    | "L"
    | "M"
    | "N"
    | "O"
    | "P"
    | "Q"
    | "R"
    | "S"
    | "T"
    | "U"
    | "V"
    | "W"
    | "X"
    | "Y"
    | "Z"
    | "_" -> True
    _ -> False
  }
}

fn is_ident_continue(char: String) -> Bool {
  case is_ident_start(char) {
    True -> True
    False -> is_digit(char)
  }
}
