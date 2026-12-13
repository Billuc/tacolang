//// Diagnostics are the parser's only way of reporting a problem. They carry a
//// message, the source location to point at, and an optional short label that
//// is printed under the source line.

import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string
import tacolang/token.{type Loc, Loc}

pub type Diagnostic {
  Diagnostic(
    /// The main problem, in a full sentence: "Expected `=` after ..."
    message: String,
    /// Where to point in the source.
    loc: Loc,
    /// How many characters to underline. Always at least one.
    width: Int,
    /// A short note under the underline: "expected here".
    label: Option(String),
  )
}

/// Builds a diagnostic without a label.
pub fn error(message: String, loc: Loc, width: Int) -> Diagnostic {
  Diagnostic(message: message, loc: loc, width: width, label: None)
}

pub fn labelled(
  message: String,
  loc: Loc,
  width: Int,
  label: String,
) -> Diagnostic {
  Diagnostic(message: message, loc: loc, width: width, label: Some(label))
}

/// Renders every diagnostic against the original source, in the familiar
/// compiler style:
///
/// ```text
/// error: Expected `=` after the binding's type
///  --> examples/test.taco:26:26
///    |
/// 26 |     result: @Owned(I8) @own(0)
///    |                       ^~~~~~ expected `=` here
/// ```
pub fn render(
  source: String,
  file: String,
  diagnostics: List(Diagnostic),
) -> String {
  let lines = string.split(source, "\n")

  diagnostics
  |> list.map(fn(diagnostic) { render_one(lines, file, diagnostic) })
  |> string.join("\n\n")
}

fn render_one(
  lines: List(String),
  file: String,
  diagnostic: Diagnostic,
) -> String {
  let Loc(line, column) = diagnostic.loc
  let number = int.to_string(line)
  let gutter = string.repeat(" ", string.length(number))

  // Tab stops do not line up with a fixed-width caret, so widen them out.
  let source_line = case line_at(lines, line) {
    Ok(text) -> string.replace(text, "\t", "    ")
    Error(_) -> ""
  }

  let padding = string.repeat(" ", int.max(column - 1, 0))
  let carets = string.repeat("^", int.max(diagnostic.width, 1))
  let label = case diagnostic.label {
    Some(text) -> " " <> text
    None -> ""
  }

  "error: "
  <> diagnostic.message
  <> "\n"
  <> gutter
  <> " --> "
  <> file
  <> ":"
  <> number
  <> ":"
  <> int.to_string(column)
  <> "\n"
  <> gutter
  <> " |\n"
  <> number
  <> " | "
  <> source_line
  <> "\n"
  <> gutter
  <> " | "
  <> padding
  <> carets
  <> label
}

/// One-based line lookup over the source split into lines.
fn line_at(lines: List(String), line: Int) -> Result(String, Nil) {
  case lines {
    [] -> Error(Nil)
    [text, ..rest] ->
      case line {
        1 -> Ok(text)
        _ -> line_at(rest, line - 1)
      }
  }
}
