## Phase 1 — Lexer & Parser

### Files Created

| File | Purpose |
|------|---------|
| `internal/lexer/token.go` | Token type definitions |
| `internal/lexer/lexer.go` | Lexer implementation |
| `internal/ast/ast.go` | AST node definitions |
| `internal/parser/parser.go` | Recursive descent parser |
| `cmd/tacolang/main.go` | CLI entry point |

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
pipe_expr     → assign_expr ("|>" call_expr)*
assign_expr   → match_expr ("=" expr)?
match_expr    → "match" expr "{" (match_arm NEWLINE?)* "}" | or_expr
or_expr       → ... (no binary operators for now — just literal/identifier/call)
call_expr     → primary_expr ("(" expr_list ")")?
primary_expr  → IDENT | INT | FLOAT | "true" | "false" | "(" expr ")"
              | macro_expr | field_access
field_access  → primary_expr "." IDENT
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
