import gleam/list
import gleam/string
import gleeunit/should
import tacolang
import tacolang/ast
import tacolang/diagnostic
import tacolang/token.{Loc}

fn messages(source: String) -> List(String) {
  let #(_, diagnostics) = tacolang.parse(source)
  list.map(diagnostics, fn(diagnostic) { diagnostic.message })
}

fn single_message(source: String) -> String {
  case messages(source) {
    [message] -> message
    _ -> panic as "expected exactly one diagnostic"
  }
}

fn contains(haystack: String, needle: String) -> Bool {
  string.contains(haystack, needle)
}

// --- One problem per construct --------------------------------------------

pub fn missing_equals_test() {
  let message = single_message("fn f() -> I8 {\n    y: I8 @own(0)\n}\n")
  should.be_true(contains(message, "Expected `=` after the binding's type"))
}

pub fn missing_type_in_binding_test() {
  let message = single_message("fn f() -> I8 {\n    y: = 1\n}\n")
  should.be_true(contains(message, "Expected a type"))
}

pub fn missing_variant_pipe_test() {
  let message = single_message("type MyType {\n    | A\n    B\n}\n")
  should.be_true(contains(message, "`|` or `}`"))
  should.be_true(contains(message, "found `B`"))
}

pub fn missing_arrow_in_case_arm_test() {
  let message =
    single_message(
      "fn f(v: T) -> I8 {\n    case v {\n        is A { 1 }\n    }\n}\n",
    )
  should.be_true(contains(message, "Expected `->` after the pattern"))
}

pub fn bad_assignment_target_test() {
  let message = single_message("fn f() -> I8 {\n    1 = 2\n}\n")
  should.be_true(contains(message, "left of `=`"))
}

pub fn missing_statement_terminator_test() {
  let message = single_message("fn f() -> I8 {\n    1 2\n}\n")
  should.be_true(contains(message, "the end of the line after the expression"))
  should.be_true(contains(message, "found `2`"))
}

pub fn unclosed_block_test() {
  let message = single_message("fn f() -> I8 {\n    1\n")
  should.be_true(contains(message, "`}` to close the block"))
  should.be_true(contains(message, "end of file"))
}

pub fn unclosed_case_test() {
  let #(_, diagnostics) = tacolang.parse("fn f(v: T) -> I8 {\n    case v {\n")
  should.be_true(diagnostics != [])
}

pub fn unclosed_parenthesis_test() {
  let message = single_message("fn f(a: I8 -> I8 {\n    a\n}\n")
  should.be_true(contains(message, "`)` after the parameters"))
}

pub fn missing_function_body_test() {
  let message = single_message("fn f() -> I8\n")
  should.be_true(contains(message, "`{`"))
}

// --- Recovery -------------------------------------------------------------

pub fn every_broken_line_is_reported_test() {
  let source =
    "fn f() -> I8 {\n"
    <> "    y: I8 @own(0)\n"
    <> "    z: I8 @own(0)\n"
    <> "}\n"

  should.equal(list.length(messages(source)), 2)
}

pub fn parsing_continues_after_a_broken_item_test() {
  let source =
    "type A {\n"
    <> "    | X\n"
    <> "    Y\n"
    <> "}\n"
    <> "\n"
    <> "fn good() -> I8 {\n"
    <> "    1\n"
    <> "}\n"

  let #(program, diagnostics) = tacolang.parse(source)
  should.equal(list.length(diagnostics), 1)

  let function_names =
    list.filter_map(program.items, fn(item) {
      case item {
        ast.FnItem(declaration) -> Ok(declaration.name)
        _ -> Error(Nil)
      }
    })

  should.equal(function_names, ["good"])
}

pub fn unclosed_type_body_is_reported_test() {
  // A declaration that never closes is dropped, but its problem is reported
  // and the rest of the file is still parsed.
  let #(program, diagnostics) = tacolang.parse("type A {\n    | X\n")
  should.equal(list.length(diagnostics), 1)
  should.equal(program.items, [])
}

pub fn garbage_terminates_test() {
  // None of these may hang or crash the parser, however broken they are.
  let broken = [
    "}",
    "{",
    "fn",
    "type",
    "case",
    "@",
    "))))",
    "\"unterminated",
    "fn f() -> {\n}\n",
    "type A(b,) {\n}\n",
    "fn f() { case }\n",
    "@loop(\n",
    "type A {\n    | B(\n",
    "fn f(x: ) -> I8 { }",
    "|",
  ]

  list.each(broken, fn(source) {
    let #(_, diagnostics) = tacolang.parse(source)
    should.be_true(diagnostics != [])
  })
}

pub fn missing_file_is_not_a_parse_problem_test() {
  // A clean file reports nothing at all.
  should.equal(messages(""), [])
}

// --- Rendering ------------------------------------------------------------

pub fn rendered_diagnostic_points_at_the_problem_test() {
  let source = "fn f() -> I8 {\n    y: I8 @own(0)\n}\n"
  let #(_, diagnostics) = tacolang.parse(source)

  let rendered = diagnostic.render(source, "test.taco", diagnostics)

  should.be_true(contains(
    rendered,
    "error: Expected `=` after the binding's type",
  ))
  should.be_true(contains(rendered, "--> test.taco:2:11"))
  should.be_true(contains(rendered, "2 |     y: I8 @own(0)"))
  should.be_true(contains(rendered, "  |           ^"))
}

pub fn rendered_diagnostics_are_separated_test() {
  let source = "fn f() -> I8 {\n    a: I8 @x\n    b: I8 @y\n}\n"
  let #(_, diagnostics) = tacolang.parse(source)

  let rendered = diagnostic.render(source, "test.taco", diagnostics)
  should.equal(list.length(diagnostics), 2)
  should.equal(list.length(string.split(rendered, "error: ")), 3)
}

pub fn loc_is_one_based_test() {
  let #(_, diagnostics) = tacolang.parse("fn f() -> I8 {\n    1 2\n}\n")

  case diagnostics {
    [diagnostic] -> should.equal(diagnostic.loc, Loc(2, 7))
    _ -> panic as "expected exactly one diagnostic"
  }
}
