//// Robustness tests: the parser must always terminate, never crash, and never
//// loop, whatever it is fed.

import gleam/list
import gleam/string
import gleeunit/should
import tacolang
import tacolang/format

const vocabulary = [
  "type", "fn", "case", "is", "else", "True", "False", "_", "|", "@", "(", ")",
  "{", "}", ",", ":", "=", "->", ".", "+", "-", "*", "/", "%", "==", "<", "&&",
  "one", "Two", "3", "4.5", "-1", "\"s\"", "@own", "@loop", "// note", "let",
  "_x", "X()",
]

/// A tiny deterministic generator, so failures are reproducible.
fn step(state: Int) -> Int {
  { state * 1_103_515_245 + 12_345 } % 2_147_483_648
}

fn soup(seed: Int, length: Int) -> String {
  do_soup(seed, length, [])
}

fn do_soup(seed: Int, remaining: Int, acc: List(String)) -> String {
  case remaining {
    0 -> string.join(acc, " ")
    _ -> {
      let seed = step(seed)
      let index = seed % list.length(vocabulary)
      let token = case list.drop(vocabulary, index) {
        [token, ..] -> token
        [] -> "_"
      }
      do_soup(seed, remaining - 1, [token, ..acc])
    }
  }
}

pub fn random_soup_is_survived_test() {
  range(1, 200)
  |> list.each(fn(iteration) {
    let source = soup(iteration * 7919, 40)
    let #(program, diagnostics) = tacolang.parse(source)
    let #(again_program, again_diagnostics) = tacolang.parse(source)

    // The AST must always be renderable, and parsing must be deterministic.
    should.be_true(string.starts_with(format.program(program), "Program"))
    should.equal(diagnostics, again_diagnostics)
    should.equal(format.program(program), format.program(again_program))
  })
}

pub fn every_prefix_of_the_example_is_survived_test() {
  let source =
    "type A(a) {\n    | X(v: a)\n}\n\nfn f(x: I8) -> I8 {\n    case x {\n        is Y(a) -> { a }\n        else -> { 0 }\n    }\n}\n"

  range(0, string.length(source))
  |> list.each(fn(length) {
    let prefix = string.slice(source, 0, length)
    let #(program, _) = tacolang.parse(prefix)
    should.be_true(string.starts_with(format.program(program), "Program"))
  })
}

pub fn deeply_nested_blocks_test() {
  let depth = 100
  let source =
    "fn f() -> I8 {\n"
    <> string.repeat("{\n", depth)
    <> "1\n"
    <> string.repeat("}\n", depth)
    <> "}\n"

  let #(program, diagnostics) = tacolang.parse(source)
  should.equal(diagnostics, [])
  should.equal(list.length(program.items), 1)
}

pub fn deeply_nested_parentheses_test() {
  let depth = 100
  let source =
    "fn f() -> I8 {\n"
    <> string.repeat("(", depth)
    <> "1"
    <> string.repeat(")", depth)
    <> "\n}\n"

  let #(_, diagnostics) = tacolang.parse(source)
  should.equal(diagnostics, [])
}

pub fn unclosed_braces_terminate_test() {
  let #(_, diagnostics) = tacolang.parse(string.repeat("{\n", 200))
  should.be_true(diagnostics != [])
}

pub fn extra_closing_braces_terminate_test() {
  let #(_, diagnostics) = tacolang.parse(string.repeat("}\n", 200))
  should.be_true(diagnostics != [])
}

pub fn very_long_line_test() {
  let source =
    "fn f() -> I8 {\n    "
    <> string.join(list.repeat("1", 1000), " + ")
    <> "\n}\n"

  let #(_, diagnostics) = tacolang.parse(source)
  should.equal(diagnostics, [])
}

fn range(from: Int, to: Int) -> List(Int) {
  case from > to {
    True -> []
    False -> [from, ..range(from + 1, to)]
  }
}
