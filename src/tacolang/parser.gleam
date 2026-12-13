//// A recursive descent parser for TacoLang.
////
//// The grammar is line oriented: statements, type variants and case arms are
//// ended by a newline rather than a semicolon or a comma.
////
//// Parsing never panics. Every failure records a `Diagnostic`, moves the parser
//// to the next line, and lets the surrounding loop carry on, so one run reports
//// as many problems as possible.

import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/string
import tacolang/ast
import tacolang/diagnostic.{type Diagnostic, error}
import tacolang/token.{
  type Loc, type Token, type TokenKind, AmpAmp, Arrow, At, Bang, BangEqual,
  BoolLiteral, CaseKeyword, Colon, Comma, Dot, ElseKeyword, Eof, EqualEqual,
  Equals, FloatLiteral, FnKeyword, Greater, GreaterEqual, Hole, Identifier,
  IntLiteral, IsKeyword, LeftBrace, LeftParen, Less, LessEqual, Loc, Minus,
  Newline, Percent, Pipe, PipePipe, Plus, RightBrace, RightParen, Slash, Star,
  StringLiteral, TypeKeyword, eof_token,
}

pub type Parser {
  /// Remaining tokens, and the diagnostics found so far in reverse order.
  Parser(tokens: List(Token), diagnostics: List(Diagnostic))
}

/// The result of one grammar rule: the value, the parser positioned after it,
/// or the parser positioned at the point where parsing can resume.
pub type Step(a) =
  Result(#(a, Parser), Parser)

/// Parses a whole token stream into a program, collecting every problem found.
pub fn parse(tokens: List(Token)) -> #(ast.Program, List(Diagnostic)) {
  let parser = Parser(tokens: tokens, diagnostics: [])
  let #(items, parser) = parse_items(parser, [])

  #(ast.Program(items), list.reverse(parser.diagnostics))
}

// --- Top level ------------------------------------------------------------

fn parse_items(
  parser: Parser,
  acc: List(ast.Item),
) -> #(List(ast.Item), Parser) {
  let parser = skip_newlines(parser)

  case peek(parser).kind {
    Eof -> #(list.reverse(acc), parser)
    _ ->
      case parse_item(parser) {
        Ok(#(item, parser)) -> parse_items(parser, [item, ..acc])
        // The diagnostic is already recorded and the parser has recovered.
        Error(parser) -> parse_items(parser, acc)
      }
  }
}

fn parse_item(parser: Parser) -> Step(ast.Item) {
  case peek(parser).kind {
    TypeKeyword -> map_step(parse_type_decl(parser), ast.TypeItem)
    FnKeyword -> map_step(parse_fn_decl(parser), ast.FnItem)
    _ -> map_step(parse_stmt(parser), ast.StmtItem)
  }
}

// --- Type declarations ----------------------------------------------------

fn parse_type_decl(parser: Parser) -> Step(ast.TypeDecl) {
  use #(keyword, parser) <- result.try(expect(parser, TypeKeyword, "`type`"))
  use #(name, parser) <- result.try(expect_ident(parser, "a type name"))
  use #(params, parser) <- result.try(parse_type_params(parser))

  let token = peek(parser)

  case token.kind {
    LeftBrace -> {
      let #(_, parser) = advance(parser)
      use #(variants, parser) <- result.try(parse_variants(parser, []))
      use #(_, parser) <- result.try(expect(
        parser,
        RightBrace,
        "`}` after the type's variants",
      ))
      Ok(#(ast.SumType(keyword.loc, name.lexeme, params, variants), parser))
    }
    Equals -> {
      let #(_, parser) = advance(parser)
      use #(value, parser) <- result.try(parse_expr(parser))
      use #(_, parser) <- result.try(expect_line_end(
        parser,
        "after the type alias",
      ))
      Ok(#(ast.AliasType(keyword.loc, name.lexeme, params, value), parser))
    }
    _ -> unexpected(parser, token, "`{` or `=` after the type name")
  }
}

fn parse_type_params(parser: Parser) -> Step(List(String)) {
  case peek(parser).kind {
    LeftParen -> {
      let #(_, parser) = advance(parser)
      use #(params, parser) <- result.try(parse_comma_separated(
        parser,
        parse_type_parameter,
      ))
      use #(_, parser) <- result.try(expect(
        parser,
        RightParen,
        "`)` after the type parameters",
      ))
      Ok(#(params, parser))
    }
    _ -> Ok(#([], parser))
  }
}

fn parse_type_parameter(parser: Parser) -> Step(String) {
  use #(token, parser) <- result.try(expect_ident(
    parser,
    "a type parameter name",
  ))
  Ok(#(token.lexeme, parser))
}

fn parse_variants(
  parser: Parser,
  acc: List(ast.Variant),
) -> Step(List(ast.Variant)) {
  let parser = skip_newlines(parser)
  let token = peek(parser)

  case token.kind {
    RightBrace | Eof -> Ok(#(list.reverse(acc), parser))
    Pipe -> {
      let #(_, parser) = advance(parser)

      case parse_variant(parser) {
        Ok(#(variant, parser)) -> parse_variants(parser, [variant, ..acc])
        Error(parser) -> parse_variants(parser, acc)
      }
    }
    _ ->
      parse_variants(fail(parser, token, "`|` or `}` in the type's body"), acc)
  }
}

fn parse_variant(parser: Parser) -> Step(ast.Variant) {
  use #(name, parser) <- result.try(expect_ident(parser, "a variant name"))

  case peek(parser).kind {
    LeftParen -> {
      let #(_, parser) = advance(parser)
      use #(fields, parser) <- result.try(parse_comma_separated(
        parser,
        parse_field,
      ))
      use #(_, parser) <- result.try(expect(
        parser,
        RightParen,
        "`)` after the variant's fields",
      ))
      Ok(#(ast.Variant(name.loc, name.lexeme, fields), parser))
    }
    _ -> Ok(#(ast.Variant(name.loc, name.lexeme, []), parser))
  }
}

fn parse_field(parser: Parser) -> Step(ast.Field) {
  use #(name, parser) <- result.try(expect_ident(parser, "a field name"))
  use #(_, parser) <- result.try(expect(
    parser,
    Colon,
    "`:` after the field name",
  ))
  use #(annotation, parser) <- result.try(parse_type_expr(parser))
  Ok(#(ast.Field(name.loc, name.lexeme, annotation), parser))
}

// --- Functions ------------------------------------------------------------

fn parse_fn_decl(parser: Parser) -> Step(ast.FnDecl) {
  use #(keyword, parser) <- result.try(expect(parser, FnKeyword, "`fn`"))
  use #(name, parser) <- result.try(expect_ident(parser, "a function name"))
  use #(_, parser) <- result.try(expect(
    parser,
    LeftParen,
    "`(` after the function name",
  ))
  use #(params, parser) <- result.try(case peek(parser).kind {
    RightParen -> Ok(#([], parser))
    _ -> parse_comma_separated(parser, parse_param)
  })
  use #(_, parser) <- result.try(expect(
    parser,
    RightParen,
    "`)` after the parameters",
  ))
  use #(return, parser) <- result.try(parse_return_type(parser))
  use #(body, parser) <- result.try(parse_block(parser))

  Ok(#(ast.FnDecl(keyword.loc, name.lexeme, params, return, body), parser))
}

fn parse_param(parser: Parser) -> Step(ast.Param) {
  use #(name, parser) <- result.try(expect_ident(parser, "a parameter name"))
  use #(_, parser) <- result.try(expect(
    parser,
    Colon,
    "`:` after the parameter name",
  ))
  use #(annotation, parser) <- result.try(parse_type_expr(parser))
  Ok(#(ast.Param(name.loc, name.lexeme, annotation), parser))
}

fn parse_return_type(parser: Parser) -> Step(Option(ast.TypeExpr)) {
  case peek(parser).kind {
    Arrow -> {
      let #(_, parser) = advance(parser)
      use #(annotation, parser) <- result.try(parse_type_expr(parser))
      Ok(#(Some(annotation), parser))
    }
    _ -> Ok(#(None, parser))
  }
}

// --- Types ----------------------------------------------------------------

fn parse_type_expr(parser: Parser) -> Step(ast.TypeExpr) {
  let token = peek(parser)

  case token.kind {
    At -> {
      let #(_, parser) = advance(parser)
      use #(name, parser) <- result.try(expect_ident(
        parser,
        "a type macro name",
      ))
      use #(args, parser) <- result.try(parse_type_args(parser))
      Ok(#(ast.MacroType(name.loc, name.lexeme, args), parser))
    }
    Identifier(_) -> {
      let #(name, parser) = advance(parser)
      use #(args, parser) <- result.try(parse_type_args(parser))
      Ok(#(ast.NamedType(name.loc, name.lexeme, args), parser))
    }
    _ -> unexpected(parser, token, "a type")
  }
}

fn parse_type_args(parser: Parser) -> Step(List(ast.TypeExpr)) {
  case peek(parser).kind {
    LeftParen -> {
      let #(_, parser) = advance(parser)
      use #(args, parser) <- result.try(parse_comma_separated(
        parser,
        parse_type_expr,
      ))
      use #(_, parser) <- result.try(expect(
        parser,
        RightParen,
        "`)` after the type arguments",
      ))
      Ok(#(args, parser))
    }
    _ -> Ok(#([], parser))
  }
}

// --- Blocks and statements ------------------------------------------------

fn parse_block(parser: Parser) -> Step(ast.Block) {
  use #(brace, parser) <- result.try(expect(parser, LeftBrace, "`{`"))
  let #(statements, parser) = parse_statements(parser, [])
  let #(statements, tail) = split_tail(statements)
  use #(_, parser) <- result.try(expect(
    parser,
    RightBrace,
    "`}` to close the block",
  ))

  Ok(#(ast.Block(brace.loc, statements, tail), parser))
}

fn parse_statements(
  parser: Parser,
  acc: List(ast.Stmt),
) -> #(List(ast.Stmt), Parser) {
  let parser = skip_newlines(parser)

  case peek(parser).kind {
    RightBrace | Eof -> #(list.reverse(acc), parser)
    _ ->
      case parse_stmt(parser) {
        Ok(#(stmt, parser)) -> parse_statements(parser, [stmt, ..acc])
        Error(parser) -> parse_statements(parser, acc)
      }
  }
}

/// The final expression of a block is the block's value, so it is lifted out
/// of the statement list.
fn split_tail(
  statements: List(ast.Stmt),
) -> #(List(ast.Stmt), Option(ast.Expr)) {
  case list.reverse(statements) {
    [ast.ExprStmt(_, expression), ..rest] -> #(
      list.reverse(rest),
      Some(expression),
    )
    _ -> #(statements, None)
  }
}

fn parse_stmt(parser: Parser) -> Step(ast.Stmt) {
  let token = peek(parser)

  case token.kind {
    Identifier(_) ->
      case peek_ahead(parser, 1).kind {
        Colon -> parse_typed_binding(parser)
        _ -> parse_expr_statement(parser)
      }
    _ -> parse_expr_statement(parser)
  }
}

fn parse_typed_binding(parser: Parser) -> Step(ast.Stmt) {
  use #(name, parser) <- result.try(expect_ident(parser, "a name"))
  use #(_, parser) <- result.try(expect(parser, Colon, "`:` after the name"))
  use #(annotation, parser) <- result.try(parse_type_expr(parser))
  use #(_, parser) <- result.try(expect(
    parser,
    Equals,
    "`=` after the binding's type",
  ))
  use #(value, parser) <- result.try(parse_expr(parser))
  use #(_, parser) <- result.try(expect_line_end(parser, "after the binding"))

  Ok(#(ast.Binding(name.loc, name.lexeme, Some(annotation), value), parser))
}

fn parse_expr_statement(parser: Parser) -> Step(ast.Stmt) {
  let start = peek(parser).loc

  use #(expression, parser) <- result.try(parse_expr(parser))

  let token = peek(parser)

  case token.kind {
    Equals ->
      case is_assignable(expression) {
        True -> {
          let #(_, parser) = advance(parser)
          use #(value, parser) <- result.try(parse_expr(parser))
          use #(_, parser) <- result.try(expect_line_end(
            parser,
            "after the assignment",
          ))
          Ok(#(ast.Assignment(start, expression, value), parser))
        }
        False ->
          unexpected(parser, token, "a name or field access on the left of `=`")
      }
    _ -> {
      use #(_, parser) <- result.try(expect_line_end(
        parser,
        "after the expression",
      ))
      Ok(#(ast.ExprStmt(start, expression), parser))
    }
  }
}

fn is_assignable(expression: ast.Expr) -> Bool {
  case expression {
    ast.Var(_, _) | ast.FieldAccess(_, _, _) -> True
    _ -> False
  }
}

// --- Expressions ----------------------------------------------------------

fn parse_expr(parser: Parser) -> Step(ast.Expr) {
  parse_binary(parser, 0)
}

fn parse_binary(parser: Parser, min_precedence: Int) -> Step(ast.Expr) {
  use #(left, parser) <- result.try(parse_unary(parser))
  binary_loop(parser, left, min_precedence)
}

fn binary_loop(
  parser: Parser,
  left: ast.Expr,
  min_precedence: Int,
) -> Step(ast.Expr) {
  let token = peek(parser)

  case bin_op(token.kind) {
    None -> Ok(#(left, parser))
    Some(#(operator, precedence)) ->
      case precedence < min_precedence {
        True -> Ok(#(left, parser))
        False -> {
          let #(_, parser) = advance(parser)
          use #(right, parser) <- result.try(parse_binary(
            parser,
            precedence + 1,
          ))
          binary_loop(
            parser,
            ast.BinOp(token.loc, operator, left, right),
            min_precedence,
          )
        }
      }
  }
}

fn bin_op(kind: TokenKind) -> Option(#(ast.BinOp, Int)) {
  case kind {
    PipePipe -> Some(#(ast.Or, 1))
    AmpAmp -> Some(#(ast.And, 2))
    EqualEqual -> Some(#(ast.Equal, 3))
    BangEqual -> Some(#(ast.NotEqual, 3))
    Less -> Some(#(ast.LessThan, 4))
    LessEqual -> Some(#(ast.LessThanOrEqual, 4))
    Greater -> Some(#(ast.GreaterThan, 4))
    GreaterEqual -> Some(#(ast.GreaterThanOrEqual, 4))
    Plus -> Some(#(ast.Add, 5))
    Minus -> Some(#(ast.Sub, 5))
    Star -> Some(#(ast.Mul, 6))
    Slash -> Some(#(ast.Div, 6))
    Percent -> Some(#(ast.Rem, 6))
    _ -> None
  }
}

fn parse_unary(parser: Parser) -> Step(ast.Expr) {
  let token = peek(parser)

  case token.kind {
    Minus -> {
      let #(_, parser) = advance(parser)
      use #(operand, parser) <- result.try(parse_unary(parser))
      Ok(#(ast.UnaryOp(token.loc, ast.Negate, operand), parser))
    }
    Bang -> {
      let #(_, parser) = advance(parser)
      use #(operand, parser) <- result.try(parse_unary(parser))
      Ok(#(ast.UnaryOp(token.loc, ast.Not, operand), parser))
    }
    _ -> parse_postfix(parser)
  }
}

fn parse_postfix(parser: Parser) -> Step(ast.Expr) {
  use #(target, parser) <- result.try(parse_primary(parser))
  postfix_loop(parser, target)
}

fn postfix_loop(parser: Parser, target: ast.Expr) -> Step(ast.Expr) {
  let token = peek(parser)

  case token.kind {
    Dot -> {
      let #(_, parser) = advance(parser)
      use #(field, parser) <- result.try(expect_ident(parser, "a field name"))
      postfix_loop(parser, ast.FieldAccess(token.loc, target, field.lexeme))
    }
    LeftParen -> {
      let #(_, parser) = advance(parser)
      use #(args, parser) <- result.try(parse_args(parser))
      use #(_, parser) <- result.try(expect(
        parser,
        RightParen,
        "`)` after the arguments",
      ))
      postfix_loop(parser, ast.Call(token.loc, target, args))
    }
    _ -> Ok(#(target, parser))
  }
}

fn parse_primary(parser: Parser) -> Step(ast.Expr) {
  let token = peek(parser)

  case token.kind {
    IntLiteral(value) -> {
      let #(_, parser) = advance(parser)
      Ok(#(ast.IntValue(token.loc, value), parser))
    }
    FloatLiteral(value) -> {
      let #(_, parser) = advance(parser)
      Ok(#(ast.FloatValue(token.loc, value), parser))
    }
    StringLiteral(value) -> {
      let #(_, parser) = advance(parser)
      Ok(#(ast.StringValue(token.loc, value), parser))
    }
    BoolLiteral(value) -> {
      let #(_, parser) = advance(parser)
      Ok(#(ast.BoolValue(token.loc, value), parser))
    }
    Hole -> {
      let #(_, parser) = advance(parser)
      Ok(#(ast.Hole(token.loc), parser))
    }
    Identifier(name) -> {
      let #(_, parser) = advance(parser)
      Ok(#(ast.Var(token.loc, name), parser))
    }
    LeftParen -> {
      let #(_, parser) = advance(parser)
      use #(expression, parser) <- result.try(parse_expr(parser))
      use #(_, parser) <- result.try(expect(
        parser,
        RightParen,
        "`)` after the expression",
      ))
      Ok(#(expression, parser))
    }
    LeftBrace -> {
      use #(block, parser) <- result.try(parse_block(parser))
      Ok(#(ast.BlockExpr(block), parser))
    }
    At -> {
      let #(_, parser) = advance(parser)
      use #(name, parser) <- result.try(expect_ident(parser, "a macro name"))

      case peek(parser).kind {
        LeftParen -> {
          let #(_, parser) = advance(parser)
          use #(args, parser) <- result.try(parse_args(parser))
          use #(_, parser) <- result.try(expect(
            parser,
            RightParen,
            "`)` after the macro's arguments",
          ))
          Ok(#(ast.MacroCall(name.loc, name.lexeme, args), parser))
        }
        _ -> Ok(#(ast.MacroCall(name.loc, name.lexeme, []), parser))
      }
    }
    CaseKeyword -> parse_case(parser)
    _ -> unexpected(parser, token, "an expression")
  }
}

fn parse_args(parser: Parser) -> Step(List(ast.Arg)) {
  case peek(parser).kind {
    RightParen -> Ok(#([], parser))
    _ -> parse_comma_separated(parser, parse_arg)
  }
}

fn parse_arg(parser: Parser) -> Step(ast.Arg) {
  case peek(parser).kind {
    Identifier(label) ->
      case peek_ahead(parser, 1).kind {
        Colon -> {
          let #(_, parser) = advance(parser)
          let #(_, parser) = advance(parser)
          use #(value, parser) <- result.try(parse_expr(parser))
          Ok(#(ast.Labelled(label, value), parser))
        }
        _ -> {
          use #(value, parser) <- result.try(parse_expr(parser))
          Ok(#(ast.Positional(value), parser))
        }
      }
    _ -> {
      use #(value, parser) <- result.try(parse_expr(parser))
      Ok(#(ast.Positional(value), parser))
    }
  }
}

// --- Case expressions -----------------------------------------------------

fn parse_case(parser: Parser) -> Step(ast.Expr) {
  use #(keyword, parser) <- result.try(expect(parser, CaseKeyword, "`case`"))
  use #(scrutinee, parser) <- result.try(parse_expr(parser))
  use #(_, parser) <- result.try(expect(
    parser,
    LeftBrace,
    "`{` after the value being matched on",
  ))
  use #(arms, parser) <- result.try(parse_arms(parser, []))
  use #(_, parser) <- result.try(expect(
    parser,
    RightBrace,
    "`}` after the case arms",
  ))

  Ok(#(ast.CaseExpr(keyword.loc, scrutinee, arms), parser))
}

fn parse_arms(parser: Parser, acc: List(ast.Arm)) -> Step(List(ast.Arm)) {
  let parser = skip_newlines(parser)
  let token = peek(parser)

  case token.kind {
    RightBrace | Eof -> Ok(#(list.reverse(acc), parser))
    IsKeyword -> {
      let #(_, parser) = advance(parser)

      case parse_is_arm(parser) {
        Ok(#(arm, parser)) -> parse_arms(parser, [arm, ..acc])
        Error(parser) -> parse_arms(parser, acc)
      }
    }
    ElseKeyword -> {
      let #(keyword, parser) = advance(parser)

      case parse_else_arm(parser, keyword) {
        Ok(#(arm, parser)) -> parse_arms(parser, [arm, ..acc])
        Error(parser) -> parse_arms(parser, acc)
      }
    }
    _ -> parse_arms(fail(parser, token, "`is` or `else` in a case arm"), acc)
  }
}

fn parse_is_arm(parser: Parser) -> Step(ast.Arm) {
  use #(pattern, parser) <- result.try(parse_pattern(parser))
  use #(arrow, parser) <- result.try(expect(
    parser,
    Arrow,
    "`->` after the pattern",
  ))
  use #(body, parser) <- result.try(parse_expr(parser))
  use #(_, parser) <- result.try(expect_line_end(parser, "after the case arm"))

  Ok(#(ast.IsArm(arrow.loc, pattern, body), parser))
}

fn parse_else_arm(parser: Parser, keyword: Token) -> Step(ast.Arm) {
  use #(_, parser) <- result.try(expect(parser, Arrow, "`->` after `else`"))
  use #(body, parser) <- result.try(parse_expr(parser))
  use #(_, parser) <- result.try(expect_line_end(parser, "after the case arm"))

  Ok(#(ast.ElseArm(keyword.loc, body), parser))
}

fn parse_pattern(parser: Parser) -> Step(ast.Pattern) {
  let token = peek(parser)

  case token.kind {
    Hole -> {
      let #(_, parser) = advance(parser)
      Ok(#(ast.WildcardPattern(token.loc), parser))
    }
    BoolLiteral(value) -> {
      let #(_, parser) = advance(parser)
      Ok(#(ast.BoolPattern(token.loc, value), parser))
    }
    IntLiteral(value) -> {
      let #(_, parser) = advance(parser)
      Ok(#(ast.IntPattern(token.loc, value), parser))
    }
    FloatLiteral(value) -> {
      let #(_, parser) = advance(parser)
      Ok(#(ast.FloatPattern(token.loc, value), parser))
    }
    Identifier(name) -> {
      let #(_, parser) = advance(parser)

      case peek(parser).kind {
        LeftParen -> {
          let #(_, parser) = advance(parser)
          use #(args, parser) <- result.try(parse_comma_separated(
            parser,
            parse_pattern,
          ))
          use #(_, parser) <- result.try(expect(
            parser,
            RightParen,
            "`)` after the pattern's arguments",
          ))
          Ok(#(ast.ConstructorPattern(token.loc, name, args), parser))
        }
        _ ->
          case starts_uppercase(name) {
            // `Variant` names a variant, `value` binds a new name.
            True -> Ok(#(ast.ConstructorPattern(token.loc, name, []), parser))
            False -> Ok(#(ast.NamePattern(token.loc, name), parser))
          }
      }
    }
    _ -> unexpected(parser, token, "a pattern")
  }
}

fn starts_uppercase(name: String) -> Bool {
  case string.first(name) {
    Ok(first) -> string.lowercase(first) != first
    Error(_) -> False
  }
}

// --- Comma separated lists ------------------------------------------------

fn parse_comma_separated(
  parser: Parser,
  parse_element: fn(Parser) -> Step(a),
) -> Step(List(a)) {
  case parse_comma_separated_loop(parser, parse_element, []) {
    Ok(#(elements, parser)) -> Ok(#(list.reverse(elements), parser))
    Error(parser) -> Error(parser)
  }
}

fn parse_comma_separated_loop(
  parser: Parser,
  parse_element: fn(Parser) -> Step(a),
  acc: List(a),
) -> Step(List(a)) {
  use #(element, parser) <- result.try(parse_element(parser))

  case peek(parser).kind {
    Comma -> {
      let #(_, parser) = advance(parser)
      parse_comma_separated_loop(parser, parse_element, [element, ..acc])
    }
    _ -> Ok(#([element, ..acc], parser))
  }
}

// --- Parser primitives ----------------------------------------------------

fn peek(parser: Parser) -> Token {
  case parser.tokens {
    [token, ..] -> token
    [] -> eof_token(current_loc(parser))
  }
}

fn peek_ahead(parser: Parser, offset: Int) -> Token {
  case list.drop(parser.tokens, offset) {
    [token, ..] -> token
    [] -> eof_token(current_loc(parser))
  }
}

fn current_loc(parser: Parser) -> Loc {
  case parser.tokens {
    [token, ..] -> token.loc
    [] -> Loc(1, 1)
  }
}

fn advance(parser: Parser) -> #(Token, Parser) {
  case parser.tokens {
    [token, ..rest] -> #(token, Parser(..parser, tokens: rest))
    [] -> #(eof_token(current_loc(parser)), parser)
  }
}

/// Consumes newline tokens, which are only meaningful as separators.
fn skip_newlines(parser: Parser) -> Parser {
  case peek(parser).kind {
    Newline -> {
      let #(_, parser) = advance(parser)
      skip_newlines(parser)
    }
    _ -> parser
  }
}

fn expect(parser: Parser, kind: TokenKind, expected: String) -> Step(Token) {
  let token = peek(parser)

  case token.kind == kind {
    True -> Ok(advance(parser))
    False -> unexpected(parser, token, expected)
  }
}

fn expect_ident(parser: Parser, expected: String) -> Step(Token) {
  let token = peek(parser)

  case token.kind {
    Identifier(_) -> Ok(advance(parser))
    _ -> unexpected(parser, token, expected)
  }
}

/// Statements, variants and case arms are separated by newlines, so a
/// construct must end where its line ends. A closing brace is left in place
/// for the surrounding construct to consume.
fn expect_line_end(parser: Parser, context: String) -> Step(Nil) {
  let token = peek(parser)

  case token.kind {
    Newline -> {
      let #(_, parser) = advance(parser)
      Ok(#(Nil, parser))
    }
    Eof | RightBrace -> Ok(#(Nil, parser))
    _ -> unexpected(parser, token, "the end of the line " <> context)
  }
}

fn map_step(step: Step(a), transform: fn(a) -> b) -> Step(b) {
  case step {
    Ok(#(value, parser)) -> Ok(#(transform(value), parser))
    Error(parser) -> Error(parser)
  }
}

// --- Diagnostics and recovery ---------------------------------------------

fn unexpected(parser: Parser, found: Token, expected: String) -> Step(a) {
  Error(fail(parser, found, expected))
}

fn fail(parser: Parser, found: Token, expected: String) -> Parser {
  let diagnostic =
    error(
      "Expected " <> expected <> ", found " <> token.found(found),
      found.loc,
      string.length(found.lexeme),
    )

  recover(record(parser, diagnostic))
}

fn record(parser: Parser, diagnostic: Diagnostic) -> Parser {
  Parser(..parser, diagnostics: [diagnostic, ..parser.diagnostics])
}

/// Skips to the start of the next line so the next item can be parsed on its
/// own. Braces opened on the skipped line are skipped with it, so recovery
/// never strands a `}` and never turns one mistake into a cascade of them. A
/// closing brace at the start of the skipped text and the end of the file are
/// never consumed, and progress is guaranteed so a caller cannot loop forever.
fn recover(parser: Parser) -> Parser {
  let recovered = recover_line(parser, 0)

  case list.length(recovered.tokens) == list.length(parser.tokens) {
    True -> force_progress(parser)
    False -> recovered
  }
}

fn recover_line(parser: Parser, depth: Int) -> Parser {
  case parser.tokens {
    [] -> parser
    [token, ..rest] ->
      case token.kind {
        Eof -> parser
        Newline if depth == 0 -> Parser(..parser, tokens: rest)
        LeftBrace -> recover_line(Parser(..parser, tokens: rest), depth + 1)
        RightBrace if depth == 0 -> parser
        RightBrace -> recover_line(Parser(..parser, tokens: rest), depth - 1)
        _ -> recover_line(Parser(..parser, tokens: rest), depth)
      }
  }
}

fn force_progress(parser: Parser) -> Parser {
  case peek(parser).kind {
    Eof -> parser
    _ -> {
      let #(_, parser) = advance(parser)
      parser
    }
  }
}
