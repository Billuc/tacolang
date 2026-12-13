> **Superseded.** The lexer and parser described here were written in Go.
> They have been replaced by the Gleam implementation in `src/tacolang/`;
> see `docs/grammar.md` for the syntax it accepts.

## Phase 1 — Lexer & Parser

### Files Created

| File                        | Purpose                  |
| --------------------------- | ------------------------ |
| `internal/lexer/token.go`   | Token type definitions   |
| `internal/lexer/lexer.go`   | Lexer implementation     |
| `internal/ast/ast.go`       | AST node definitions     |
| `internal/parser/parser.go` | Recursive descent parser |
| `cmd/tacolang/main.go`      | CLI entry point          |

---

### `internal/lexer/token.go`

```go
package lexer

import "fmt"

type TokenKind int

const (
    // Special
    TOKEN_EOF TokenKind = iota
    TOKEN_ERROR
    TOKEN_NEWLINE

    // Keywords
    KEYWORD_CONST
    KEYWORD_LET
    KEYWORD_FN
    KEYWORD_TYPE
    KEYWORD_MATCH
    KEYWORD_TRUE
    KEYWORD_FALSE

    // Symbols
    SYMBOL_LPAREN      // (
    SYMBOL_RPAREN      // )
    SYMBOL_LBRACE      // {
    SYMBOL_RBRACE      // }
    SYMBOL_EQUALS      // =
    SYMBOL_COMMA       // ,
    SYMBOL_COLON       // :
    SYMBOL_FAT_ARROW   // =>
    SYMBOL_PIPE        // |
    SYMBOL_UNDERSCORE  // _
    SYMBOL_PLUS        // + (variant separator in type decls)
    SYMBOL_AT          // @ (macro prefix)
    SYMBOL_ARROW       // -> (return type)
    SYMBOL_DOT         // . (field access)
    SYMBOL_PIPE_GT     // |> (pipeline)

    // Literals and identifiers
    TOKEN_IDENTIFIER
    TOKEN_INT_LITERAL
    TOKEN_FLOAT_LITERAL
)

type Token struct {
    Kind   TokenKind
    Lexeme string
    Line   int
    Col    int
    File   string
}

func (t Token) String() string {
    return fmt.Sprintf("%s:%d:%d: %s (%q)", t.File, t.Line, t.Col, t.Kind, t.Lexeme)
}
```

**`TokenKind`**: Enumeration of every possible token category. Organised into three groups: special tokens (EOF, error, newline — used for stream control), keywords (language-reserved words), and symbols (punctuation and multi-character operators). Used by the parser to decide which grammar rule applies.

**`Token`**: A single lexical unit from the source text. Carries the token kind, the exact text matched (`Lexeme`), and source position (`Line`, `Col`, `File`) for error reporting. Produced by the lexer and consumed by the parser.

**`Token.String()`**: Formats a token for debugging and error output. Called implicitly by `fmt.Println(tok)` and by the error reporter to show where a problem occurred.

---

### `internal/lexer/lexer.go`

```go
package lexer

type Lexer struct {
    source []rune
    pos    int
    line   int
    col    int
    file   string
}

func New(source string, file string) *Lexer
func (l *Lexer) Tokenize() ([]Token, error)
```

#### Internal methods

```go
func (l *Lexer) peek() (rune, bool)
func (l *Lexer) advance() rune
func (l *Lexer) skipWhitespace()
func (l *Lexer) skipComment()
func (l *Lexer) readIdentifier() string
func (l *Lexer) readNumber() (string, bool) // returns (lexeme, isFloat)
```

**`Lexer`**: Stateful scanner holding the source text as runes and tracking position, line, and column. Created by `New()` per file and used only inside `Tokenize()`.

**`New(source, file)`**: Constructor. Takes raw source text and a filename (for error reporting). Returns a `*Lexer` positioned before the first character (callers must `advance()` once to start).

**`Tokenize()`**: Main entry point. Reads through the entire source text and produces a flat `[]Token`. Called once per file by the CLI or the module resolver. On invalid characters, emits `TOKEN_ERROR` tokens and continues rather than halting.

**`peek()`**: Returns the next rune without consuming it. The boolean indicates whether there is a next character. Used in lookahead decisions like distinguishing `->` from `-` (though `-` is not a token; this is illustrative) or detecting `.` after digits for float literals.

**`advance()`**: Consumes and returns the rune at the current `pos` and increments the position. The core traversal primitive that all other read/skip methods are built on.

**`skipWhitespace()`**: Consumes spaces (` `), tabs (`\t`), and carriage returns (`\r`). Newlines (`\n`) are deliberately left alone — they are significant tokens. Called at the top of `Tokenize()`'s main loop before checking the next character.

**`skipComment()`**: Consumes from `//` to end of line (not including the newline itself). Called when the main loop encounters `/` followed by `/`. After returning, the loop sees the newline and emits `TOKEN_NEWLINE`.

**`readIdentifier()`**: Reads a sequence starting with a letter or `_`, continuing with letters, digits, or `_`. After reading, checks against a keyword lookup table: if the lexeme matches a keyword, that keyword token is returned; otherwise `TOKEN_IDENTIFIER` is returned.

**`readNumber()`**: Reads a sequence of digits, optionally followed by `.` and more digits. Returns the lexeme and a boolean `isFloat` flag so the caller can emit `TOKEN_INT_LITERAL` or `TOKEN_FLOAT_LITERAL` accordingly. Called when the main loop sees a digit.

#### Behaviour

- `Tokenize()` returns a flat slice of tokens. Newlines are significant — they separate statements.
- Whitespace (spaces, tabs, carriage returns) is skipped, but `\n` becomes `TOKEN_NEWLINE`.
- `//` comments: from `//` to end of line, entire content is skipped (the newline after is still emitted).
- Identifiers start with a letter or `_`, continue with letters, digits, or `_`.
- Numbers: if a `.` is found after digits, it's a `TOKEN_FLOAT_LITERAL`; otherwise `TOKEN_INT_LITERAL`.
- Keywords (`const`, `let`, `fn`, `type`, `match`, `true`, `false`) are matched before identifiers.
- `=>` and `|>` and `->` are multi-character symbols (peek after reading first char).
- On invalid characters, emit `TOKEN_ERROR` and continue (don't halt).
- Track `line` and `col` for every token.

---

### `internal/ast/ast.go`

```go
package ast

import "tacolang/internal/lexer"

// Node is implemented by every AST node.
type Node interface {
    Token() lexer.Token // the primary token for error reporting
}

// --- Top-level declarations ---

type Program struct {
    Decls []Decl
}

type Decl interface {
    Node
    declNode()
}

type ConstDecl struct {
    Token   lexer.Token // the `const` keyword
    Name    string
    TypeAnn *TypeExpr   // nil if inferred
    Value   Expr
}

type LetDecl struct {
    Token   lexer.Token // the `let` keyword
    Name    string
    TypeAnn *TypeExpr   // nil if inferred
    Value   Expr
}

type FnDecl struct {
    Token      lexer.Token   // the `fn` keyword
    Name       string
    Params     []Param
    ReturnType *TypeExpr
    Body       *Block
}

type TypeDecl struct {
    Token    lexer.Token // the `type` keyword
    Name     string
    Variants []Variant
}

// --- Parts of declarations ---

type Param struct {
    Token lexer.Token // the identifier
    Name  string
    Type  TypeExpr
}

type Variant struct {
    Token  lexer.Token // the variant name
    Name   string
    Fields []Field
}

type Field struct {
    Token lexer.Token // the field name
    Name  string
    Type  TypeExpr
}

// --- Type expressions ---

type TypeExpr interface {
    Node
    typeExprNode()
}

type PrimitiveTypeExpr struct {
    Token lexer.Token
    Name  string // "I32", "Bool", "Owned", "Ref", "MutRef"
}

type AppliedTypeExpr struct {
    Token   lexer.Token // the containing identifier
    Name    string
    Arg     TypeExpr // for e.g. Owned(I32)
}

type FunctionTypeExpr struct {
    Token  lexer.Token // the ->
    Params []TypeExpr
    Return TypeExpr
}

// --- Expressions ---

type Expr interface {
    Node
    exprNode()
}

type Block struct {
    Token    lexer.Token // the {
    Stmts    []Decl      // declarations inside the block
    Terminal Expr        // nil if block ends with a decl
}

type Match struct {
    Token      lexer.Token // the `match` keyword
    Scrutinee  Expr
    Arms       []MatchArm
}

type MatchArm struct {
    Token   lexer.Token // the =>
    Pattern Pattern
    Body    Expr
}

type Pattern interface {
    Node
    patternNode()
}

type LiteralPattern struct {
    Token   lexer.Token
    Literal Expr // IntLiteral, FloatLiteral, or BoolLiteral
}

type VariantPattern struct {
    Token       lexer.Token // the variant name
    Name        string
    Subpatterns []Pattern
}

type WildcardPattern struct {
    Token lexer.Token // the _
}

type Call struct {
    Token  lexer.Token // the callee identifier
    Callee Expr
    Args   []Expr
}

type Identifier struct {
    Token lexer.Token
    Name  string
}

type IntLiteral struct {
    Token lexer.Token
    Value int64
}

type FloatLiteral struct {
    Token lexer.Token
    Value float64
}

type BoolLiteral struct {
    Token lexer.Token
    Value bool
}

type Macro struct {
    Token lexer.Token // the @
    Name  string      // e.g. "alloc", "import"
    Args  []Expr
}

type FieldAccess struct {
    Token lexer.Token // the .
    Obj   Expr
    Field string
}

type Assignment struct {
    Token lexer.Token // the =
    Target Expr       // must be Identifier or FieldAccess
    Value  Expr
}

type Pipeline struct {
    Token lexer.Token // the |>
    Expr  Expr
    Calls []Expr // each element is an identifier or a Call
}
```

**`Node`**: Interface implemented by all AST nodes. Provides `Token()` to return the primary token associated with the node for error reporting. Every node type in the AST implements this.

**`Program`**: Root node of the parse tree. Contains an ordered slice of top-level declarations. Returned by `Parser.Parse()` and passed to subsequent compiler phases (type checking, code generation).

**`Decl`**: Interface for all top-level declarations. Implemented by `ConstDecl`, `LetDecl`, `FnDecl`, and `TypeDecl`. The parser's `parseDecl()` dispatches to the specific handler based on the leading keyword.

**`ConstDecl`**: A compile-time constant binding, e.g., `const name: I32 = 5`. The `TypeAnn` is optional — when `nil` the type checker infers the type from `Value`. `Value` must be a compile-time evaluable expression (for now, just a literal).

**`LetDecl`**: A runtime variable binding, e.g., `let x: I32 = add(1, 2)`. Like `ConstDecl`, the type annotation is optional. Unlike `ConstDecl`, the value is computed at runtime and may involve function calls, match expressions, etc.

**`FnDecl`**: A function declaration, e.g., `fn add(x: I32, y: I32) -> I32 { ... }`. `ReturnType` is optional — when `nil` the return type is inferred from the body. `Body` is always a `Block`.

**`TypeDecl`**: A type declaration, e.g., `type Option = Some(value: I32) + None`. Defines a sum type (multiple variants separated by `+`) or a product type (single variant with fields). Variants are the constructors of the type.

**`Param`**: A function parameter, consisting of a name and a type expression. Used in `FnDecl.Params`.

**`Variant`**: One constructor of a sum or product type. For a product type there is exactly one variant; for a sum type there are one or more. `Fields` may be empty for unit variants like `None`.

**`Field`**: A named field inside a variant or product type. Has a name and a type expression. Used in struct-like data definitions.

**`TypeExpr`**: Interface for type-level expressions. Implemented by `PrimitiveTypeExpr`, `AppliedTypeExpr`, and `FunctionTypeExpr`. Used in type annotations and signatures.

**`PrimitiveTypeExpr`**: A named type reference like `I32`, `Bool`, `Owned`, `Ref`, `MutRef`. The parser reads an identifier and, if it matches a known primitive type name, creates this node. `AppliedTypeExpr` handles the case where a primitive is applied to an argument, e.g. `Owned(I32)`.

**`AppliedTypeExpr`**: A parameterised type expression, e.g., `Owned(I32)`, `Ref(String)`. The `Name` is the outer type and `Arg` is the inner type. Produced when the parser sees an identifier followed by a parenthesised type.

**`FunctionTypeExpr`**: A function type, e.g., `(I32, I32) -> I32`. Contains parameter types and a return type. Used in function declarations and higher-order type annotations.

**`Expr`**: Interface for all expression nodes. Implemented by literal, structural value, and variable reference expressions.

**`Block`**: A `{ }`-delimited sequence of declarations optionally ending with a terminal expression. If `Terminal` is nil, the block's value is the unit type (when used as a function body that falls off the end). Used as function bodies and in match arm bodies.

**`Match`**: A pattern-matching expression, e.g., `match x { Some(v) => ..., None => ... }`. The `Scrutinee` is the value being matched, and `Arms` are the branches. Match is the primary control flow construct — there are no `if` expressions in TacoLang.

**`MatchArm`**: One branch of a `Match` expression. Consists of a `Pattern` and a `Body` expression. The pattern is tested against the scrutinee; if it matches, the body is evaluated.

**`Pattern`**: Interface for pattern nodes in match arms. Implemented by `LiteralPattern`, `VariantPattern`, and `WildcardPattern`.

**`LiteralPattern`**: Matches a literal value (integer, float, or boolean). E.g., `0 => "zero"` in a match arm.

**`VariantPattern`**: Matches a variant constructor, optionally with subpatterns for its fields. E.g., `Some(v) => ...` or `None => ...`.

**`WildcardPattern`**: Matches any value (the `_` pattern). Always succeeds and binds nothing.

**`Call`**: A function call expression, e.g., `add(x, y)`. The `Callee` is typically an `Identifier` but can be any expression that evaluates to a function. `Args` are evaluated in order.

**`Identifier`**: A variable or function name reference. The simplest expression node — just a name string. Used for both reading variables and as the callee in a `Call`.

**`IntLiteral`**: An integer literal, e.g., `42`. The parser converts the token lexeme from string to `int64` during construction. Negative numbers are represented as a `Call` to a `neg` function (no unary minus syntax).

**`FloatLiteral`**: A floating-point literal, e.g., `3.14`. Parsed as `float64`. Like integers, negation is a function call.

**`BoolLiteral`**: A boolean literal — either `true` or `false`. The parser converts the keyword token into the Go `bool` value.

**`Macro`**: A compiler macro invocation, e.g., `@alloc(x)` or `@import("bar/foo")`. Identified by the `@` prefix. Macros are handled specially by later compiler phases (module resolution for `@import`, code generation for `@alloc`).

**`FieldAccess`**: A field access expression, e.g., `point.x`. `Obj` is the parent expression (typically an `Identifier`) and `Field` is the field name string. Used to access fields on product/sum type values.

**`Assignment`**: A mutable assignment expression, e.g., `x = new_val`. `Target` must be an `Identifier` or `FieldAccess` (validated by the type checker). Assignment is an expression and returns the assigned value.

**`Pipeline`**: The pipeline operator, e.g., `a |> b |> c`. Parsed as a flat structure: `Expr` is the initial value, `Calls` is the list of functions to thread it through. Each call in `Calls` is either an `Identifier` (which becomes a call with the pipeline value as first arg at codegen time) or a `Call` (which gets the pipeline value prepended to its args).

---

### `internal/parser/parser.go`

```go
package parser

import (
    "tacolang/internal/ast"
    "tacolang/internal/lexer"
)

type Parser struct {
    tokens []lexer.Token
    pos    int
    file   string
    errors []ParseError
}

type ParseError struct {
    Token   lexer.Token
    Message string
}

func New(tokens []lexer.Token, file string) *Parser
func (p *Parser) Parse() (*ast.Program, error)
```

#### Grammar (informal)

```
program       → decl (NEWLINE decl)* NEWLINE? EOF
decl          → const_decl | let_decl | fn_decl | type_decl
const_decl    → "const" IDENT (":" type_expr)? "=" expr
let_decl      → "let" IDENT (":" type_expr)? "=" expr
fn_decl       → "fn" IDENT "(" param_list ")" ("->" type_expr)? block
type_decl     → "type" IDENT "=" variant ("+" variant)*
variant       → IDENT ("(" field_list ")")?
param_list    → (param ("," param)*)?
param         → IDENT ":" type_expr
field_list    → (field ("," field)*)?
field         → IDENT ":" type_expr
type_expr     → IDENT ("(" type_expr ")")?    -- primitives, user types, Owned(T), etc.
              | "(" type_expr ")"             -- grouped type
              | "(" type_expr ("," type_expr)* ")" "->" type_expr  -- function type
block         → "{" (decl NEWLINE)* expr? "}"
expr          → pipe_expr
pipe_expr     → left_expr ("|>" call_expr)*
left_expr     → match_expr | call_expr | primary_expr
match_expr    → "match" expr "{" (match_arm NEWLINE?)* "}"
call_expr     → primary_expr ("(" expr_list ")")? | macro_expr
primary_expr  → field_access | "(" expr ")"
field_access  → IDENT ("." IDENT)*
macro_expr    → "@" IDENT ("(" expr_list ")")?
match_arm     → pattern "=>" expr
pattern       → IDENT ("(" pattern_list ")")?    -- variant or literal
              | INT | FLOAT | "true" | "false"
              | "_"
pattern_list  → (pattern ("," pattern)*)?
expr_list     → (expr ("," expr)*)?
```

#### Parser methods

```go
func (p *Parser) Parse() (*ast.Program, error)
func (p *Parser) parseDecl() ast.Decl
func (p *Parser) parseConstDecl() *ast.ConstDecl
func (p *Parser) parseLetDecl() *ast.LetDecl
func (p *Parser) parseFnDecl() *ast.FnDecl
func (p *Parser) parseTypeDecl() *ast.TypeDecl
func (p *Parser) parseParam() ast.Param
func (p *Parser) parseVariant() ast.Variant
func (p *Parser) parseField() ast.Field
func (p *Parser) parseTypeExpr() ast.TypeExpr
func (p *Parser) parseBlock() *ast.Block
func (p *Parser) parseExpr() ast.Expr
func (p *Parser) parsePipeExpr() ast.Expr
func (p *Parser) parseAssignExpr() ast.Expr
func (p *Parser) parseMatchExpr() ast.Expr
func (p *Parser) parseCallExpr() ast.Expr
func (p *Parser) parsePrimaryExpr() ast.Expr
func (p *Parser) parseMacroExpr() ast.Expr
func (p *Parser) parseMatchArm() ast.MatchArm
func (p *Parser) parsePattern() ast.Pattern

// Helper methods
func (p *Parser) peek() lexer.Token
func (p *Parser) advance() lexer.Token
func (p *Parser) expect(kind lexer.TokenKind) (lexer.Token, error)
func (p *Parser) accept(kind lexer.TokenKind) bool    // consume if matches, return true
func (p *Parser) expectNewline()
func (p *Parser) skipNewlines()
func (p *Parser) errorf(tok lexer.Token, format string, args ...interface{})
```

**`Parser`**: Recursive descent parser state. Holds the token stream, current position, filename (for error reporting), and accumulated parse errors. Created by `New()` per file.

**`ParseError`**: One parse error, associating a token with a human-readable message. Collected into `Parser.errors` during parsing. If any errors occur, `Parse()` returns an error wrapping all of them.

**`New(tokens, file)`**: Constructor. Takes the token slice (produced by `lexer.Tokenize()`) and the source filename. Returns a `*Parser` ready to parse.

**`Parse()`**: Entry point. Parses the full token stream into an `ast.Program` by repeatedly calling `parseDecl()` and consuming `NEWLINE` delimiters. Returns the program and an error if any parse errors were collected.

**`parseDecl()`**: Dispatches to the specific declaration parser based on the current token's kind (`KEYWORD_CONST`, `KEYWORD_LET`, `KEYWORD_FN`, `KEYWORD_TYPE`). Called by `Parse()` for each top-level declaration.

**`parseConstDecl()`**: Parses `const name [: type] = expr`. Consumes the `const` keyword, the identifier, optional type annotation, `=`, and the value expression.

**`parseLetDecl()`**: Parses `let name [: type] = expr`. Consumes the `let` keyword, the identifier, optional type annotation, `=`, and the value expression.

**`parseFnDecl()`**: Parses `fn name(params) [-> return_type] block`. Consumes the `fn` keyword, identifier, parenthesised parameter list, optional return type, and the function body block.

**`parseTypeDecl()`**: Parses `type name = variant [+ variant]*`. Consumes the `type` keyword, identifier, `=`, and one or more variants separated by `+`.

**`parseParam()`**: Parses a single function parameter: `name: type_expr`. Consumes the identifier, `:`, and the type expression.

**`parseVariant()`**: Parses a single variant: `Name [(fields)]`. Consumes the variant name, optional parenthesised field list.

**`parseField()`**: Parses a single variant/product field: `name: type_expr`. Consumes the identifier, `:`, and the type expression.

**`parseTypeExpr()`**: Parses a type expression. Handles three cases: (1) a bare identifier (`I32`, `Bool`), (2) an identifier followed by `(type)` for parameterised types like `Owned(I32)`, (3) `(types) -> type` for function types.

**`parseBlock()`**: Parses a `{ }` block. Consumes `{`, then parses zero or more newline-separated declarations, optionally followed by a terminal expression, then `}`.

**`parseExpr()`**: Entry point for expression parsing. Delegates to `parsePipeExpr()`. Called wherever an expression is expected (declaration values, match arms, call arguments, etc.).

**`parsePipeExpr()`**: Parses the pipeline operator: `expr |> call |> call`. Calls `parseAssignExpr()` for the left side, then loops on `|>` to collect pipe targets.

**`parseAssignExpr()`**: Parses assignment: `target = expr`. Calls `parseMatchExpr()` for the left side; if followed by `=`, produces an `Assignment` node.

**`parseMatchExpr()`**: Parses `match scrutinee { arms }`. Consumes the `match` keyword, the scrutinee expression, `{`, zero or more match arms, and `}`. If the current token is not `match`, falls through to `parseOrExpr()` (which for now just returns `parseCallExpr()` since there are no binary operators).

**`parseCallExpr()`**: Parses function calls: `callee(args)`. Calls `parsePrimaryExpr()`; if followed by `(`, consumes the argument list and produces a `Call` node.

**`parsePrimaryExpr()`**: Parses the lowest-level expressions: identifiers, integer/float/bool literals, parenthesised expressions, macro expressions, and field access.

**`parseMacroExpr()`**: Parses `@name(args)`. Consumes `@`, the macro name, and optional parenthesised argument list. Produces a `Macro` node.

**`parseMatchArm()`**: Parses one match arm: `pattern => body`. Consumes a pattern, `=>`, and the body expression.

**`parsePattern()`**: Parses patterns for match arms. Handles `_` (wildcard), literal values (int, float, bool), and variant patterns like `Some(subpattern)`.

**`peek()`**: Returns the current token without consuming it. Used for lookahead decisions.

**`advance()`**: Consumes and returns the current token, advancing to the next position in the token stream. The core traversal primitive for all parser methods.

**`expect(kind)`**: If the current token matches `kind`, consumes and returns it. Otherwise, records a parse error via `errorf()` and returns a sentinel error token. Used where a specific token is required by the grammar.

**`accept(kind)`**: If the current token matches `kind`, consumes it and returns `true`. Otherwise returns `false` without consuming. Used for optional tokens.

**`expectNewline()`**: Requires at least one `NEWLINE` token. Consumes all consecutive newlines. Used between top-level declarations where newlines are mandatory separators.

**`skipNewlines()`**: Consumes zero or more `NEWLINE` tokens. Used inside blocks where trailing newlines are optional.

**`errorf(tok, format, args...)`**: Records a parse error at the given token with a formatted message. Callers use this when the input doesn't match the expected grammar. Errors are accumulated in `Parser.errors` and reported after parsing completes.

#### Parsing rules

- **Newlines**: `expectNewline()` requires one or more newlines. `skipNewlines()` consumes zero or more. Inside `{ }` blocks, newlines are handled flexibly.
- **Error recovery**: on parse error, record the error, then synchronise by skipping tokens until the next `NEWLINE` or `}` or EOF.
- **Pipeline**: `a |> b |> c` parses as `Pipeline{Expr: a, Calls: [b, c]}` where `b` and `c` are identifiers or calls. If a pipe target is an identifier, it becomes a call with the previous result as first argument at codegen time.

---

### `cmd/tacolang/main.go`

```go
package main

import (
    "flag"
    "fmt"
    "os"

    "tacolang/internal/ast"
    "tacolang/internal/lexer"
    "tacolang/internal/parser"
)

func main() {
    flag.Usage = func() {
        fmt.Fprintf(os.Stderr, "Usage: tacolang build <file.taco>\n")
        flag.PrintDefaults()
    }
    flag.Parse()

    if flag.NArg() < 2 || flag.Arg(0) != "build" {
        flag.Usage()
        os.Exit(1)
    }

    filePath := flag.Arg(1)
    source, err := os.ReadFile(filePath)
    if err != nil {
        fmt.Fprintf(os.Stderr, "error: %v\n", err)
        os.Exit(1)
    }

    l := lexer.New(string(source), filePath)
    tokens, err := l.Tokenize()
    if err != nil {
        fmt.Fprintf(os.Stderr, "lex error: %v\n", err)
        os.Exit(1)
    }

    p := parser.New(tokens, filePath)
    prog, err := p.Parse()
    if err != nil {
        fmt.Fprintf(os.Stderr, "parse error: %v\n", err)
        os.Exit(1)
    }

    ast.Print(prog)   // debug print
}
```

**`main()`**: CLI entry point. Uses the `flag` package to parse the command line. Expects `tacolang build <file.taco>`. Reads the source file, creates a lexer, tokenizes, creates a parser, parses, and prints the resulting AST for debugging. In Phase 1 this is a diagnostic tool — later phases will replace `ast.Print()` with type checking and code generation.

---
