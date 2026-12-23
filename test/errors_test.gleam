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
  let message = single_message("fn f() -> I8 {\n    let y: I8 @own(0)\n}\n")
  should.be_true(contains(message, "Expected `=` after the binding"))
}

pub fn missing_type_in_binding_test() {
  let message = single_message("fn f() -> I8 {\n    let y: = 1\n}\n")
  should.be_true(contains(message, "Expected a type"))
}

pub fn missing_variant_pipe_test() {
  let message = single_message("type MyType {\n    | A\n    B\n}\n")
  should.be_true(contains(message, "`|` or `}`"))
  should.be_true(contains(message, "type or variant name `B`"))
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

// --- Names ----------------------------------------------------------------

pub fn uppercase_function_name_is_rejected_test() {
  let message = single_message("fn Foo() -> I8 {\n    1\n}\n")
  should.be_true(contains(message, "Expected a function name"))
  should.be_true(contains(message, "type or variant name `Foo`"))
}

pub fn lowercase_type_name_is_rejected_test() {
  let message = single_message("type foo {\n    | X\n}\n")
  should.be_true(contains(message, "Expected a type name"))
  should.be_true(contains(message, "the name `foo`"))
}

pub fn lowercase_variant_name_is_rejected_test() {
  let message = single_message("type A {\n    | x\n}\n")
  should.be_true(contains(message, "Expected a variant name"))
}

pub fn uppercase_binding_name_is_rejected_test() {
  let message = single_message("let X = 1\n")
  should.be_true(contains(message, "Expected a name after `let`"))
}

pub fn underscore_prefixed_binding_name_is_a_hole_test() {
  let message = single_message("let _x = 1\n")
  should.be_true(contains(message, "Expected a name after `let`"))
  should.be_true(contains(message, "`_x`"))
}

// --- Variants and signed literals -----------------------------------------

pub fn nullary_variant_with_parentheses_is_rejected_test() {
  let message = single_message("fn f() -> T {\n    X()\n}\n")
  should.be_true(contains(message, "`X()` is not valid"))
  should.be_true(contains(message, "without parentheses"))
}

pub fn a_minus_against_a_digit_needs_spacing_test() {
  let message = single_message("fn f(a: I8) -> I8 {\n    a -1\n}\n")
  should.be_true(contains(message, "belongs to the number"))
  should.be_true(contains(message, "`a - 1`"))
}

pub fn subtraction_without_spaces_needs_spacing_test() {
  let message = single_message("fn f(a: I8) -> I8 {\n    a-1\n}\n")
  should.be_true(contains(message, "belongs to the number"))
}

pub fn spaced_subtraction_is_fine_test() {
  should.equal(messages("fn f(a: I8) -> I8 {\n    a - 1\n}\n"), [])
}

pub fn wildcard_arm_is_rejected_in_favour_of_else_test() {
  let message =
    single_message(
      "fn f(v: T) -> I8 {\n    case v {\n        is _ -> 1\n    }\n}\n",
    )
  should.be_true(contains(message, "`is _` is not valid"))
  should.be_true(contains(message, "`else`"))
}

// --- Recovery -------------------------------------------------------------

pub fn every_broken_line_is_reported_test() {
  let source =
    "fn f() -> I8 {\n"
    <> "    let y: I8 @own(0)\n"
    <> "    let z: I8 @own(0)\n"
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
    "let",
    "let =",
    "X()",
    "-",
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
  let source = "fn f() -> I8 {\n    let y: I8 @own(0)\n}\n"
  let #(_, diagnostics) = tacolang.parse(source)

  let rendered = diagnostic.render(source, "test.taco", diagnostics)

  should.be_true(contains(rendered, "error: Expected `=` after the binding"))
  should.be_true(contains(rendered, "--> test.taco:2:15"))
  should.be_true(contains(rendered, "2 |     let y: I8 @own(0)"))
  should.be_true(contains(rendered, "  |" <> string.repeat(" ", 15) <> "^"))
}

pub fn rendered_diagnostics_are_separated_test() {
  let source = "fn f() -> I8 {\n    let a: I8 @x\n    let b: I8 @y\n}\n"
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
