//// Renders an AST as an indented tree. This is what `tacolang <file>` prints,
//// and it is what the parser tests assert against.

import gleam/float
import gleam/int
import gleam/list
import gleam/option.{None, Some}
import gleam/string
import tacolang/ast

pub fn program(program: ast.Program) -> String {
  let lines = list.flat_map(program.items, fn(item) { item_lines(item, 1) })

  string.join(["Program", ..lines], "\n")
}

fn line(depth: Int, text: String) -> String {
  string.repeat("  ", depth) <> text
}

fn item_lines(item: ast.Item, depth: Int) -> List(String) {
  case item {
    ast.TypeItem(declaration) -> type_decl_lines(declaration, depth)
    ast.FnItem(declaration) -> fn_decl_lines(declaration, depth)
    ast.StmtItem(statement) -> stmt_lines(statement, depth)
  }
}

// --- Declarations ---------------------------------------------------------

fn type_decl_lines(declaration: ast.TypeDecl, depth: Int) -> List(String) {
  case declaration {
    ast.SumType(_, name, params, variants) -> [
      line(depth, "SumType " <> name <> params_suffix(params)),
      ..list.flat_map(variants, fn(variant) {
        variant_lines(variant, depth + 1)
      })
    ]
    ast.AliasType(_, name, params, value) -> [
      line(depth, "AliasType " <> name <> params_suffix(params)),
      ..expr_lines(value, depth + 1)
    ]
  }
}

fn variant_lines(variant: ast.Variant, depth: Int) -> List(String) {
  let ast.Variant(_, name, fields) = variant

  [
    line(depth, "Variant " <> name),
    ..list.map(fields, fn(field) {
      let ast.Field(_, field_name, annotation) = field
      line(depth + 1, "Field " <> field_name <> ": " <> type_str(annotation))
    })
  ]
}

fn fn_decl_lines(declaration: ast.FnDecl, depth: Int) -> List(String) {
  let ast.FnDecl(_, name, params, return, body) = declaration

  let param_lines =
    list.map(params, fn(param) {
      let ast.Param(_, param_name, annotation) = param
      line(depth + 1, "Param " <> param_name <> ": " <> type_str(annotation))
    })

  let return_lines = case return {
    None -> []
    Some(annotation) -> [line(depth + 1, "Returns " <> type_str(annotation))]
  }

  let body_lines = [
    line(depth + 1, "Block"),
    ..block_body_lines(body, depth + 2)
  ]

  list.flatten([
    [line(depth, "Fn " <> name)],
    param_lines,
    return_lines,
    body_lines,
  ])
}

fn params_suffix(params: List(String)) -> String {
  case params {
    [] -> ""
    _ -> "(" <> string.join(params, ", ") <> ")"
  }
}

// --- Statements -----------------------------------------------------------

fn block_body_lines(block: ast.Block, depth: Int) -> List(String) {
  let ast.Block(_, statements, tail) = block

  let statement_lines =
    list.flat_map(statements, fn(statement) { stmt_lines(statement, depth) })

  case tail {
    None -> statement_lines
    Some(expression) ->
      list.append(statement_lines, [
        line(depth, "Tail"),
        ..expr_lines(expression, depth + 1)
      ])
  }
}

fn stmt_lines(statement: ast.Stmt, depth: Int) -> List(String) {
  case statement {
    ast.Binding(_, name, annotation, value) -> {
      let annotation_str = case annotation {
        None -> ""
        Some(annotation) -> ": " <> type_str(annotation)
      }
      [
        line(depth, "Binding " <> name <> annotation_str),
        ..expr_lines(value, depth + 1)
      ]
    }
    ast.Assignment(_, target, value) ->
      list.flatten([
        [line(depth, "Assignment")],
        expr_lines(target, depth + 1),
        expr_lines(value, depth + 1),
      ])
    ast.ExprStmt(_, expression) -> [
      line(depth, "Expr"),
      ..expr_lines(expression, depth + 1)
    ]
  }
}

// --- Expressions ----------------------------------------------------------

fn expr_lines(expression: ast.Expr, depth: Int) -> List(String) {
  case expression {
    ast.IntValue(_, value) -> [line(depth, "Int " <> int.to_string(value))]
    ast.FloatValue(_, value) -> [
      line(depth, "Float " <> float.to_string(value)),
    ]
    ast.StringValue(_, value) -> [
      line(depth, "String " <> string.inspect(value)),
    ]
    ast.BoolValue(_, value) -> [line(depth, "Bool " <> bool_str(value))]
    ast.Hole(_) -> [line(depth, "Hole")]
    ast.Var(_, name) -> [line(depth, "Var " <> name)]
    ast.FieldAccess(_, target, field) -> [
      line(depth, "FieldAccess ." <> field),
      ..expr_lines(target, depth + 1)
    ]
    ast.Call(_, callee, args) ->
      list.flatten([
        [line(depth, "Call")],
        expr_lines(callee, depth + 1),
        arg_lines(args, depth + 1),
      ])
    ast.MacroCall(_, name, args) -> [
      line(depth, "MacroCall @" <> name),
      ..arg_lines(args, depth + 1)
    ]
    ast.BinOp(_, operator, left, right) ->
      list.flatten([
        [line(depth, "BinOp " <> ast.bin_op_symbol(operator))],
        expr_lines(left, depth + 1),
        expr_lines(right, depth + 1),
      ])
    ast.UnaryOp(_, operator, operand) -> [
      line(depth, "UnaryOp " <> ast.unary_op_symbol(operator)),
      ..expr_lines(operand, depth + 1)
    ]
    ast.CaseExpr(_, scrutinee, arms) ->
      list.flatten([
        [line(depth, "Case")],
        expr_lines(scrutinee, depth + 1),
        list.flat_map(arms, fn(arm) { arm_lines(arm, depth + 1) }),
      ])
    ast.BlockExpr(block) -> [
      line(depth, "BlockExpr"),
      ..block_body_lines(block, depth + 1)
    ]
  }
}

fn arg_lines(args: List(ast.Arg), depth: Int) -> List(String) {
  list.flat_map(args, fn(arg) {
    case arg {
      ast.Positional(value) -> [
        line(depth, "Arg"),
        ..expr_lines(value, depth + 1)
      ]
      ast.Labelled(label, value) -> [
        line(depth, "Arg " <> label <> ":"),
        ..expr_lines(value, depth + 1)
      ]
    }
  })
}

fn arm_lines(arm: ast.Arm, depth: Int) -> List(String) {
  case arm {
    ast.IsArm(_, pattern, body) -> [
      line(depth, "Arm " <> pattern_str(pattern)),
      ..expr_lines(body, depth + 1)
    ]
    ast.ElseArm(_, body) -> [
      line(depth, "Arm else"),
      ..expr_lines(body, depth + 1)
    ]
  }
}

// --- Inline forms ---------------------------------------------------------

fn type_str(type_expr: ast.TypeExpr) -> String {
  case type_expr {
    ast.NamedType(_, name, args) -> name <> type_args_str(args)
    ast.MacroType(_, name, args) -> "@" <> name <> type_args_str(args)
  }
}

fn type_args_str(args: List(ast.TypeExpr)) -> String {
  case args {
    [] -> ""
    _ -> "(" <> string.join(list.map(args, type_str), ", ") <> ")"
  }
}

fn pattern_str(pattern: ast.Pattern) -> String {
  case pattern {
    ast.WildcardPattern(_) -> "_"
    ast.NamePattern(_, name) -> name
    ast.BoolPattern(_, value) -> bool_str(value)
    ast.IntPattern(_, value) -> int.to_string(value)
    ast.FloatPattern(_, value) -> float.to_string(value)
    ast.ConstructorPattern(_, name, args) ->
      case args {
        [] -> name
        _ ->
          name <> "(" <> string.join(list.map(args, pattern_str), ", ") <> ")"
      }
  }
}

fn bool_str(value: Bool) -> String {
  case value {
    True -> "True"
    False -> "False"
  }
}
