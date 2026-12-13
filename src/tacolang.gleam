//// TacoLang's front end: lexing and parsing.
////
//// `parse` is the entry point every other phase should use.

import gleam/list
import tacolang/ast
import tacolang/cli
import tacolang/diagnostic
import tacolang/lexer
import tacolang/parser

pub fn main() -> Nil {
  cli.main()
}

/// Lexes and parses a source file, returning the AST and every problem found.
/// The AST is still returned when there are diagnostics: it holds whatever
/// could be recovered, so tools can keep working on a file with errors.
pub fn parse(source: String) -> #(ast.Program, List(diagnostic.Diagnostic)) {
  let #(tokens, lex_diagnostics) = lexer.lex(source)
  let #(program, parse_diagnostics) = parser.parse(tokens)

  #(program, list.append(lex_diagnostics, parse_diagnostics))
}
