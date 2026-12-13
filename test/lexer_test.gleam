import gleam/list
import gleam/string
import gleeunit/should
import tacolang/diagnostic
import tacolang/lexer
import tacolang/token.{
  type TokenKind, AmpAmp, Arrow, At, Bang, BangEqual, BoolLiteral, CaseKeyword,
  Colon, Comma, Dot, ElseKeyword, Eof, EqualEqual, Equals, FloatLiteral,
  FnKeyword, Greater, GreaterEqual, Hole, Identifier, IntLiteral, IsKeyword,
  LeftBrace, LeftParen, Less, LessEqual, Minus, Newline, Percent, Pipe, PipePipe,
  Plus, RightBrace, RightParen, Slash, Star, StringLiteral, TypeKeyword,
}

fn kinds(source: String) -> List(TokenKind) {
  let #(tokens, diagnostics) = lexer.lex(source)
  should.equal(diagnostics, [])
  list.map(tokens, fn(token) { token.kind })
}

fn single_diagnostic(source: String) -> diagnostic.Diagnostic {
  let #(_, diagnostics) = lexer.lex(source)

  case diagnostics {
    [diagnostic] -> diagnostic
    _ -> panic as "expected exactly one diagnostic"
  }
}

// --- Token kinds ----------------------------------------------------------

pub fn keywords_test() {
  should.equal(kinds("type fn case is else True False _"), [
    TypeKeyword,
    FnKeyword,
    CaseKeyword,
    IsKeyword,
    ElseKeyword,
    BoolLiteral(True),
    BoolLiteral(False),
    Hole,
    Eof,
  ])
}

pub fn symbols_test() {
  should.equal(kinds("( ) { } , : = -> | @ . + - * / %"), [
    LeftParen,
    RightParen,
    LeftBrace,
    RightBrace,
    Comma,
    Colon,
    Equals,
    Arrow,
    Pipe,
    At,
    Dot,
    Plus,
    Minus,
    Star,
    Slash,
    Percent,
    Eof,
  ])
}

pub fn operators_test() {
  should.equal(kinds("== != < <= > >= && || !"), [
    EqualEqual,
    BangEqual,
    Less,
    LessEqual,
    Greater,
    GreaterEqual,
    AmpAmp,
    PipePipe,
    Bang,
    Eof,
  ])
}

pub fn literals_test() {
  should.equal(kinds("42 3.5 \"hi\" False"), [
    IntLiteral(42),
    FloatLiteral(3.5),
    StringLiteral("hi"),
    BoolLiteral(False),
    Eof,
  ])
}

pub fn string_escapes_test() {
  should.equal(kinds("\"a\\nb\""), [StringLiteral("a\nb"), Eof])
}

pub fn identifiers_test() {
  should.equal(kinds("my_func _private a1"), [
    Identifier("my_func"),
    Identifier("_private"),
    Identifier("a1"),
    Eof,
  ])
}

// --- Layout ---------------------------------------------------------------

pub fn newlines_are_tokens_test() {
  should.equal(kinds("1\n2"), [IntLiteral(1), Newline, IntLiteral(2), Eof])
}

pub fn crlf_is_one_line_break_test() {
  should.equal(kinds("1\r\n2"), [IntLiteral(1), Newline, IntLiteral(2), Eof])
}

pub fn blank_lines_test() {
  should.equal(kinds("1\n\n\n2"), [
    IntLiteral(1),
    Newline,
    Newline,
    Newline,
    IntLiteral(2),
    Eof,
  ])
}

pub fn line_and_column_test() {
  let #(tokens, _) = lexer.lex("fn\n  foo")

  should.equal(list.map(tokens, fn(token) { #(token.kind, token.loc) }), [
    #(FnKeyword, token.Loc(1, 1)),
    #(Newline, token.Loc(1, 3)),
    #(Identifier("foo"), token.Loc(2, 3)),
    #(Eof, token.Loc(2, 6)),
  ])
}

pub fn comment_runs_to_the_end_of_the_line_test() {
  should.equal(kinds("1 // ignore me\n2"), [
    IntLiteral(1),
    Newline,
    IntLiteral(2),
    Eof,
  ])
}

// --- Lexical errors -------------------------------------------------------

pub fn unterminated_string_is_reported_test() {
  let diagnostic = single_diagnostic("\"abc")
  should.be_true(string.contains(diagnostic.message, "Unterminated"))
}

pub fn unterminated_string_stops_at_the_line_end_test() {
  let #(tokens, diagnostics) = lexer.lex("\"abc\n1")
  should.equal(list.length(diagnostics), 1)
  should.equal(list.map(tokens, fn(token) { token.kind }), [
    Newline,
    IntLiteral(1),
    Eof,
  ])
}

pub fn unexpected_character_is_reported_test() {
  let diagnostic = single_diagnostic("&")
  should.be_true(string.contains(diagnostic.message, "Unexpected"))
}

pub fn lexing_continues_after_an_error_test() {
  let #(tokens, diagnostics) = lexer.lex("& 1")
  should.equal(list.length(diagnostics), 1)
  should.equal(list.map(tokens, fn(token) { token.kind }), [
    IntLiteral(1),
    Eof,
  ])
}

pub fn unknown_escape_is_reported_test() {
  let diagnostic = single_diagnostic("\"a\\qb\"")
  should.be_true(string.contains(diagnostic.message, "escape"))
}
