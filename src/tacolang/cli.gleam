//// The command line front end:
////
////   tacolang <file>            print the AST, or the errors found
////   tacolang --tokens <file>   print the token stream
////   tacolang --help            print this message
////
//// The process exits with 0 when the file is clean, 1 when it has problems and
//// 2 when the arguments are wrong.

import gleam/bit_array
import gleam/dynamic.{type Dynamic}
import gleam/int
import gleam/io
import gleam/list
import gleam/string
import tacolang/diagnostic.{type Diagnostic}
import tacolang/format
import tacolang/lexer
import tacolang/parser
import tacolang/token.{type Token}

pub type Mode {
  AstMode
  TokensMode
}

const usage = "Usage: tacolang [--tokens] <file>

  <file>        a TacoLang source file, for example examples/test.taco
  --tokens      print the token stream instead of the AST
  --help, -h    print this message"

// --- Erlang interop -------------------------------------------------------

/// Erlang hands command line arguments over as charlists, so they are turned
/// into strings before the rest of the program sees them.
@external(erlang, "init", "get_plain_arguments")
fn raw_arguments() -> List(List(Int))

@external(erlang, "unicode", "characters_to_binary")
fn characters_to_binary(characters: List(Int)) -> BitArray

fn plain_arguments() -> List(String) {
  raw_arguments()
  |> list.map(characters_to_binary)
  |> list.filter_map(bit_array.to_string)
}

@external(erlang, "file", "read_file")
fn read_file(path: String) -> Result(BitArray, Dynamic)

/// Never returns, so it can be used wherever any type is expected.
@external(erlang, "erlang", "halt")
fn halt(status: Int) -> a

// --- Entry point ----------------------------------------------------------

pub fn main() -> Nil {
  let arguments = plain_arguments()

  case list.contains(arguments, "--help") || list.contains(arguments, "-h") {
    True -> io.println(usage)
    False ->
      case parse_arguments(arguments, AstMode, []) {
        Ok(#(mode, path)) -> run(mode, path)
        Error(message) -> {
          io.println_error("error: " <> message)
          io.println_error("")
          io.println_error(usage)
          halt(2)
        }
      }
  }
}

fn parse_arguments(
  arguments: List(String),
  mode: Mode,
  paths: List(String),
) -> Result(#(Mode, String), String) {
  case arguments {
    [] ->
      case paths {
        [path] -> Ok(#(mode, path))
        [] -> Error("No input file given.")
        _ -> Error("Expected exactly one input file, got several.")
      }
    ["--tokens", ..rest] -> parse_arguments(rest, TokensMode, paths)
    ["--ast", ..rest] -> parse_arguments(rest, AstMode, paths)
    [unknown, ..] ->
      case string.starts_with(unknown, "-") {
        True -> Error("Unknown option `" <> unknown <> "`.")
        False -> parse_arguments([], mode, list.append(paths, [unknown]))
      }
  }
}

fn run(mode: Mode, path: String) -> Nil {
  case read_file(path) {
    Error(reason) -> {
      io.println_error(
        "error: could not read `" <> path <> "`: " <> string.inspect(reason),
      )
      halt(1)
    }
    Ok(bytes) ->
      case bit_array.to_string(bytes) {
        Error(_) -> {
          io.println_error("error: `" <> path <> "` is not valid UTF-8.")
          halt(1)
        }
        Ok(source) -> {
          let source = string.replace(source, "\r\n", "\n")
          let #(tokens, lex_diagnostics) = lexer.lex(source)

          case mode {
            TokensMode ->
              case finish(source, path, lex_diagnostics) {
                True -> {
                  io.println(tokens_output(tokens))
                  Nil
                }
                False -> Nil
              }
            AstMode -> {
              let #(program, parse_diagnostics) = parser.parse(tokens)
              let diagnostics = list.append(lex_diagnostics, parse_diagnostics)

              case finish(source, path, diagnostics) {
                True -> {
                  io.println(format.program(program))
                  Nil
                }
                False -> Nil
              }
            }
          }
        }
      }
  }
}

/// Reports any diagnostics and returns whether the file was clean, so the
/// caller can decide whether to print its result.
fn finish(source: String, path: String, diagnostics: List(Diagnostic)) -> Bool {
  case diagnostics {
    [] -> True
    _ -> {
      io.println_error(diagnostic.render(source, path, diagnostics))
      io.println_error("")
      io.println_error(summary(diagnostics))
      halt(1)
    }
  }
}

fn summary(diagnostics: List(Diagnostic)) -> String {
  case list.length(diagnostics) {
    1 -> "1 error found"
    count -> int.to_string(count) <> " errors found"
  }
}

// --- Token dump -----------------------------------------------------------

fn tokens_output(tokens: List(Token)) -> String {
  tokens
  |> list.map(token_line)
  |> string.join("\n")
}

fn token_line(token: Token) -> String {
  int.to_string(token.loc.line)
  <> ":"
  <> int.to_string(token.loc.column)
  <> "  "
  <> string.inspect(token.kind)
}
