import gleam/list
import gleam/option.{None, Some}
import gleam/string
import gleeunit/should
import support
import tacolang
import tacolang/ast
import tacolang/format

/// Joins lines, so expected dumps stay readable.
fn lines(items: List(String)) -> String {
  string.join(items, "\n")
}

fn dump(source: String) -> String {
  format.program(parse(source))
}

fn parse(source: String) -> ast.Program {
  let #(program, diagnostics) = tacolang.parse(source)
  should.equal(diagnostics, [])
  program
}

fn parse_fn(source: String) -> ast.FnDecl {
  case parse(source).items {
    [ast.FnItem(declaration)] -> declaration
    _ -> panic as "expected exactly one function declaration"
  }
}

fn block_tail(block: ast.Block) -> ast.Expr {
  case block.tail {
    Some(expression) -> expression
    None -> panic as "expected the block to end with an expression"
  }
}

// --- Whole files ----------------------------------------------------------

pub fn example_file_test() {
  let source = support.read_file_or_panic("examples/test.taco")
  let #(program, diagnostics) = tacolang.parse(source)

  should.equal(diagnostics, [])
  should.equal(list.length(program.items), 7)

  case program.items {
    [ast.TypeItem(ast.SumType(_, name, _, variants)), ..] -> {
      should.equal(name, "MyType")
      should.equal(list.length(variants), 3)
    }
    _ -> panic as "expected the first item to be the MyType sum type"
  }
}

pub fn empty_file_test() {
  should.equal(dump(""), lines(["Program"]))
  should.equal(dump("\n\n\n"), lines(["Program"]))
}

// --- Type declarations ----------------------------------------------------

pub fn sum_type_test() {
  should.equal(
    dump("type Option(a) {\n    | Some(value: a)\n    | None\n}\n"),
    lines([
      "Program",
      "  SumType Option(a)",
      "    Variant Some",
      "      Field value: a",
      "    Variant None",
    ]),
  )
}

pub fn sum_type_without_type_parameters_test() {
  should.equal(
    dump("type MyType {\n    | Variant1\n    | Variant2(a: I8, b: U32)\n}\n"),
    lines([
      "Program",
      "  SumType MyType",
      "    Variant Variant1",
      "    Variant Variant2",
      "      Field a: I8",
      "      Field b: U32",
    ]),
  )
}

pub fn empty_sum_type_test() {
  should.equal(
    dump("type Nothing {}\n"),
    lines(["Program", "  SumType Nothing"]),
  )
}

pub fn alias_with_macro_test() {
  should.equal(
    dump("type Array(a) = @defarray(10, a)\n"),
    lines([
      "Program",
      "  AliasType Array(a)",
      "    MacroCall @defarray",
      "      Arg",
      "        Int 10",
      "      Arg",
      "        Var a",
    ]),
  )
}

// --- Functions ------------------------------------------------------------

pub fn function_signature_test() {
  should.equal(
    dump("fn add(x: I32, y: I32) -> I32 {\n    x\n}\n"),
    lines([
      "Program",
      "  Fn add",
      "    Param x: I32",
      "    Param y: I32",
      "    Returns I32",
      "    Block",
      "      Tail",
      "        Var x",
    ]),
  )
}

pub fn function_without_return_type_test() {
  should.equal(
    dump("fn nop() {\n}\n"),
    lines([
      "Program",
      "  Fn nop",
      "    Block",
    ]),
  )
}

pub fn type_macro_annotation_test() {
  should.equal(
    dump("fn f(acc: @MutRef(I8), a: Array(I8)) -> I8 {\n    1\n}\n"),
    lines([
      "Program",
      "  Fn f",
      "    Param acc: @MutRef(I8)",
      "    Param a: Array(I8)",
      "    Returns I8",
      "    Block",
      "      Tail",
      "        Int 1",
    ]),
  )
}

// --- Blocks and statements ------------------------------------------------

pub fn binding_and_assignment_test() {
  should.equal(
    dump("fn sum() -> I8 {\n    r: @Owned(I8) = @own(0)\n    r = 1\n    r\n}\n"),
    lines([
      "Program",
      "  Fn sum",
      "    Returns I8",
      "    Block",
      "      Binding r: @Owned(I8)",
      "        MacroCall @own",
      "          Arg",
      "            Int 0",
      "      Assignment",
      "        Var r",
      "        Int 1",
      "      Tail",
      "        Var r",
    ]),
  )
}

pub fn block_without_tail_test() {
  let declaration = parse_fn("fn f() {\n    r: I8 = 1\n}\n")
  should.equal(declaration.body.tail, None)
  should.equal(list.length(declaration.body.statements), 1)
}

pub fn block_expression_test() {
  should.equal(
    dump("fn f() -> I8 {\n    { 1 }\n}\n"),
    lines([
      "Program",
      "  Fn f",
      "    Returns I8",
      "    Block",
      "      Tail",
      "        BlockExpr",
      "          Tail",
      "            Int 1",
    ]),
  )
}

pub fn nested_blocks_test() {
  let declaration = parse_fn("fn f() -> I8 {\n    {\n        { 1 }\n    }\n}\n")

  case block_tail(declaration.body) {
    ast.BlockExpr(outer) ->
      case block_tail(outer) {
        ast.BlockExpr(inner) ->
          case block_tail(inner) {
            ast.IntValue(_, 1) -> Nil
            _ -> panic as "expected the innermost block to end with 1"
          }
        _ -> panic as "expected a nested block expression"
      }
    _ -> panic as "expected a block expression"
  }
}

// --- Case expressions -----------------------------------------------------

pub fn case_expression_test() {
  should.equal(
    dump(
      "fn my_func(value: MyType) -> Generic(I8) {\n"
      <> "    case value {\n"
      <> "        is Variant1 -> { X }\n"
      <> "        is Variant2(a, b) -> { Y(a) }\n"
      <> "        else -> { X }\n"
      <> "    }\n"
      <> "}\n",
    ),
    lines([
      "Program",
      "  Fn my_func",
      "    Param value: MyType",
      "    Returns Generic(I8)",
      "    Block",
      "      Tail",
      "        Case",
      "          Var value",
      "          Arm Variant1",
      "            BlockExpr",
      "              Tail",
      "                Var X",
      "          Arm Variant2(a, b)",
      "            BlockExpr",
      "              Tail",
      "                Call",
      "                  Var Y",
      "                  Arg",
      "                    Var a",
      "          Arm else",
      "            BlockExpr",
      "              Tail",
      "                Var X",
    ]),
  )
}

pub fn case_arm_pattern_kinds_test() {
  let declaration =
    parse_fn(
      "fn f(v: MyType) -> I8 {\n"
      <> "    case v {\n"
      <> "        is Variant2(a, 1) -> { 1 }\n"
      <> "        else -> { 2 }\n"
      <> "    }\n"
      <> "}\n",
    )

  case block_tail(declaration.body) {
    ast.CaseExpr(_, _, [ast.IsArm(_, pattern, _), ast.ElseArm(_, _)]) ->
      case pattern {
        ast.ConstructorPattern(_, name, args) -> {
          should.equal(name, "Variant2")
          case args {
            [ast.NamePattern(_, bound), ast.IntPattern(_, 1)] ->
              should.equal(bound, "a")
            _ -> panic as "expected a name pattern followed by an int pattern"
          }
        }
        _ -> panic as "expected a constructor pattern"
      }
    _ -> panic as "expected a case with an is arm and an else arm"
  }
}

// --- Expressions ----------------------------------------------------------

pub fn operator_precedence_test() {
  should.equal(
    dump("fn f() -> I8 {\n    1 + 2 * 3\n}\n"),
    lines([
      "Program",
      "  Fn f",
      "    Returns I8",
      "    Block",
      "      Tail",
      "        BinOp +",
      "          Int 1",
      "          BinOp *",
      "            Int 2",
      "            Int 3",
    ]),
  )
}

pub fn parentheses_override_precedence_test() {
  should.equal(
    dump("fn f() -> I8 {\n    (1 + 2) * 3\n}\n"),
    lines([
      "Program",
      "  Fn f",
      "    Returns I8",
      "    Block",
      "      Tail",
      "        BinOp *",
      "          BinOp +",
      "            Int 1",
      "            Int 2",
      "          Int 3",
    ]),
  )
}

pub fn unary_operators_test() {
  should.equal(
    dump("fn f() -> I8 {\n    -1\n}\n"),
    lines([
      "Program",
      "  Fn f",
      "    Returns I8",
      "    Block",
      "      Tail",
      "        UnaryOp -",
      "          Int 1",
    ]),
  )

  should.equal(
    dump("fn f() -> Bool {\n    !True\n}\n"),
    lines([
      "Program",
      "  Fn f",
      "    Returns Bool",
      "    Block",
      "      Tail",
      "        UnaryOp !",
      "          Bool True",
    ]),
  )
}

pub fn labelled_macro_arguments_test() {
  should.equal(
    dump(
      "fn sum(arr: Array(I8)) -> I8 {\n"
      <> "    @loop(over: arr, exec: do_sum(_, @mutref(result)))\n"
      <> "}\n",
    ),
    lines([
      "Program",
      "  Fn sum",
      "    Param arr: Array(I8)",
      "    Returns I8",
      "    Block",
      "      Tail",
      "        MacroCall @loop",
      "          Arg over:",
      "            Var arr",
      "          Arg exec:",
      "            Call",
      "              Var do_sum",
      "              Arg",
      "                Hole",
      "              Arg",
      "                MacroCall @mutref",
      "                  Arg",
      "                    Var result",
    ]),
  )
}

pub fn field_access_chain_test() {
  should.equal(
    dump("fn f() -> I8 {\n    a.b.c\n}\n"),
    lines([
      "Program",
      "  Fn f",
      "    Returns I8",
      "    Block",
      "      Tail",
      "        FieldAccess .c",
      "          FieldAccess .b",
      "            Var a",
    ]),
  )
}

pub fn bare_macro_test() {
  should.equal(
    dump("fn f() -> I8 {\n    @import\n}\n"),
    lines([
      "Program",
      "  Fn f",
      "    Returns I8",
      "    Block",
      "      Tail",
      "        MacroCall @import",
    ]),
  )
}

pub fn string_literal_test() {
  should.equal(
    dump("fn f() -> I8 {\n    \"hi\"\n}\n"),
    lines([
      "Program",
      "  Fn f",
      "    Returns I8",
      "    Block",
      "      Tail",
      "        String \"hi\"",
    ]),
  )
}

// --- Top level statements -------------------------------------------------

pub fn top_level_binding_test() {
  should.equal(
    dump("answer: I8 = 42\n"),
    lines([
      "Program",
      "  Binding answer: I8",
      "    Int 42",
    ]),
  )
}

pub fn multiple_top_level_items_test() {
  let program =
    parse("type A {\n    | X\n}\n\nfn f() -> I8 {\n    1\n}\n\nanswer = 42\n")

  should.equal(list.length(program.items), 3)
}

pub fn blank_lines_between_items_test() {
  let program =
    parse("\n\ntype A {\n    | X\n}\n\n\n\ntype B {\n    | Y\n}\n\n")

  should.equal(list.length(program.items), 2)
}

// --- One-line layouts -----------------------------------------------------

pub fn everything_on_one_line_test() {
  should.equal(
    dump("fn one() -> I8 { 1 }\n"),
    lines([
      "Program",
      "  Fn one",
      "    Returns I8",
      "    Block",
      "      Tail",
      "        Int 1",
    ]),
  )

  should.equal(
    dump("type A { | X }\n"),
    lines([
      "Program",
      "  SumType A",
      "    Variant X",
    ]),
  )
}

pub fn single_line_case_arm_test() {
  should.equal(
    dump("fn f(x: T) -> I8 {\n    case x { is A -> 1 }\n}\n"),
    lines([
      "Program",
      "  Fn f",
      "    Param x: T",
      "    Returns I8",
      "    Block",
      "      Tail",
      "        Case",
      "          Var x",
      "          Arm A",
      "            Int 1",
    ]),
  )
}

pub fn empty_case_test() {
  should.equal(
    dump("fn f(x: T) -> I8 {\n    case x {\n    }\n}\n"),
    lines([
      "Program",
      "  Fn f",
      "    Param x: T",
      "    Returns I8",
      "    Block",
      "      Tail",
      "        Case",
      "          Var x",
    ]),
  )
}

pub fn field_assignment_test() {
  should.equal(
    dump("fn f() -> I8 {\n    p.field = 1\n    -1\n}\n"),
    lines([
      "Program",
      "  Fn f",
      "    Returns I8",
      "    Block",
      "      Assignment",
      "        FieldAccess .field",
      "          Var p",
      "        Int 1",
      "      Tail",
      "        UnaryOp -",
      "          Int 1",
    ]),
  )
}

pub fn untyped_binding_is_an_assignment_test() {
  // `x = 1` mutates an existing name; only `x: T = 1` declares one.
  let declaration = parse_fn("fn f() -> I8 {\n    x = 1\n    x\n}\n")

  case declaration.body.statements {
    [ast.Assignment(_, ast.Var(_, "x"), _)] -> Nil
    _ -> panic as "expected an assignment to x"
  }
}
