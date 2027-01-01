//// The abstract syntax tree produced by the parser.
////
//// Every node that a user could write keeps a `Loc`, so later phases (type
//// checking, code generation) can report errors against the source.

import gleam/option.{type Option}
import tacolang/token.{type Loc}

pub type Program {
  Program(items: List(Item))
}

/// A top-level thing: a type declaration, a function, or a bare statement.
pub type Item {
  TypeItem(declaration: TypeDecl)
  FnItem(declaration: FnDecl)
  StmtItem(statement: Stmt)
}

// --- Declarations ---------------------------------------------------------

pub type TypeDecl {
  /// `type Name(a) { | Variant(field: Type) ... }`
  SumType(loc: Loc, name: String, params: List(String), variants: List(Variant))
  /// `type Array(a) = @defarray(10, a)`
  AliasType(loc: Loc, name: String, params: List(String), value: Expr)
}

pub type Variant {
  Variant(loc: Loc, name: String, fields: List(Field))
}

pub type Field {
  Field(loc: Loc, name: String, annotation: TypeExpr)
}

pub type FnDecl {
  FnDecl(
    loc: Loc,
    name: String,
    params: List(Param),
    /// `-> Type`. Absent when the function omits its return type.
    return: Option(TypeExpr),
    body: Block,
  )
}

pub type Param {
  Param(loc: Loc, name: String, annotation: TypeExpr)
}

// --- Statements -----------------------------------------------------------

/// A sequence of statements between braces. When the last statement is a bare
/// expression it becomes the block's `tail`, whose value is the block's value.
pub type Block {
  Block(loc: Loc, statements: List(Stmt), tail: Option(Expr))
}

pub type Stmt {
  /// `name: Type = value`, and also `name = value` for a binding without an
  /// annotation.
  Binding(loc: Loc, name: String, annotation: Option(TypeExpr), value: Expr)
  /// `target = value` where the target already exists.
  Assignment(loc: Loc, target: Expr, value: Expr)
  ExprStmt(loc: Loc, expression: Expr)
}

// --- Types ----------------------------------------------------------------

pub type TypeExpr {
  /// `I32`, `List(a)`, `Array(I8)`, or a type parameter such as `a`.
  NamedType(loc: Loc, name: String, args: List(TypeExpr))
  /// `@Owned(I8)`, `@MutRef(I32)`.
  MacroType(loc: Loc, name: String, args: List(TypeExpr))
}

// --- Expressions ----------------------------------------------------------

pub type Expr {
  IntValue(loc: Loc, value: Int)
  FloatValue(loc: Loc, value: Float)
  StringValue(loc: Loc, value: String)
  BoolValue(loc: Loc, value: Bool)
  /// The `_` placeholder in a call argument.
  Hole(loc: Loc)
  /// A name: a local, a parameter, or a variant constructor used as a value.
  Var(loc: Loc, name: String)
  FieldAccess(loc: Loc, target: Expr, field: String)
  Call(loc: Loc, callee: Expr, args: List(Arg))
  /// `@own(0)`, `@loop(over: arr, ...)`, `@mutref(result)`.
  MacroCall(loc: Loc, name: String, args: List(Arg))
  BinOp(loc: Loc, operator: BinOp, left: Expr, right: Expr)
  UnaryOp(loc: Loc, operator: UnaryOp, operand: Expr)
  /// `case value { is Variant1 -> ... else -> ... }`
  CaseExpr(loc: Loc, scrutinee: Expr, arms: List(Arm))
  BlockExpr(block: Block)
}

pub type Arg {
  /// `f(a)`
  Positional(value: Expr)
  /// `f(over: a)`
  Labelled(label: String, value: Expr)
}

pub type BinOp {
  Add
  Sub
  Mul
  Div
  Rem
  Equal
  NotEqual
  LessThan
  LessThanOrEqual
  GreaterThan
  GreaterThanOrEqual
  And
  Or
}

pub type UnaryOp {
  Negate
  Not
}

pub type Arm {
  IsArm(loc: Loc, pattern: Pattern, body: Expr)
  ElseArm(loc: Loc, body: Expr)
}

pub type Pattern {
  WildcardPattern(loc: Loc)
  /// Binds the matched value to a new name: `is Some(value)`.
  NamePattern(loc: Loc, name: String)
  BoolPattern(loc: Loc, value: Bool)
  IntPattern(loc: Loc, value: Int)
  FloatPattern(loc: Loc, value: Float)
  /// `Variant1` or `Variant2(a, b)`
  ConstructorPattern(loc: Loc, name: String, args: List(Pattern))
}

// --- Convenience ----------------------------------------------------------

pub fn bin_op_symbol(operator: BinOp) -> String {
  case operator {
    Add -> "+"
    Sub -> "-"
    Mul -> "*"
    Div -> "/"
    Rem -> "%"
    Equal -> "=="
    NotEqual -> "!="
    LessThan -> "<"
    LessThanOrEqual -> "<="
    GreaterThan -> ">"
    GreaterThanOrEqual -> ">="
    And -> "&&"
    Or -> "||"
  }
}

pub fn unary_op_symbol(operator: UnaryOp) -> String {
  case operator {
    Negate -> "-"
    Not -> "!"
  }
}
