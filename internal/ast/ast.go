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
	Tok     lexer.Token // the `const` keyword
	Name    string
	TypeAnn *TypeExpr // nil if inferred
	Value   Expr
}

type LetDecl struct {
	Tok     lexer.Token // the `let` keyword
	Name    string
	TypeAnn *TypeExpr // nil if inferred
	Value   Expr
}

type FnDecl struct {
	Tok        lexer.Token // the `fn` keyword
	Name       string
	Params     []Param
	ReturnType *TypeExpr
	Body       *Block
}

type TypeDecl struct {
	Tok      lexer.Token // the `type` keyword
	Name     string
	Variants []Variant
}

// --- Parts of declarations ---

type Param struct {
	Tok  lexer.Token // the identifier
	Name string
	Type TypeExpr
}

type Variant struct {
	Tok    lexer.Token // the variant name
	Name   string
	Fields []Field
}

type Field struct {
	Tok  lexer.Token // the field name
	Name string
	Type TypeExpr
}

// --- Type expressions ---

type TypeExpr interface {
	Node
	typeExprNode()
}

type PrimitiveTypeExpr struct {
	Tok  lexer.Token
	Name string // "I32", "Bool", "Owned", "Ref", "MutRef"
}

type AppliedTypeExpr struct {
	Tok  lexer.Token // the containing identifier
	Name string
	Arg  TypeExpr // for e.g. Owned(I32)
}

type FunctionTypeExpr struct {
	Tok    lexer.Token // the ->
	Params []TypeExpr
	Return TypeExpr
}

// --- Expressions ---

type Expr interface {
	Node
	exprNode()
}

type Block struct {
	Tok      lexer.Token // the {
	Stmts    []Decl      // declarations inside the block
	Terminal Expr        // nil if block ends with a decl
}

type Match struct {
	Tok       lexer.Token // the `match` keyword
	Scrutinee Expr
	Arms      []MatchArm
}

type MatchArm struct {
	Tok     lexer.Token // the =>
	Pattern Pattern
	Body    Expr
}

type Pattern interface {
	Node
	patternNode()
}

type LiteralPattern struct {
	Tok     lexer.Token
	Literal Expr // IntLiteral, FloatLiteral, or BoolLiteral
}

type VariantPattern struct {
	Tok         lexer.Token // the variant name
	Name        string
	Subpatterns []Pattern
}

type WildcardPattern struct {
	Tok lexer.Token // the *
}

type Call struct {
	Tok    lexer.Token // the callee identifier
	Callee Expr
	Args   []Expr
}

type Identifier struct {
	Tok  lexer.Token
	Name string
}

type IntLiteral struct {
	Tok   lexer.Token
	Value int64
}

type FloatLiteral struct {
	Tok   lexer.Token
	Value float64
}

type BoolLiteral struct {
	Tok   lexer.Token
	Value bool
}

type Macro struct {
	Tok  lexer.Token // the @
	Name string      // e.g. "alloc", "import"
	Args []Expr
}

type FieldAccess struct {
	Tok      lexer.Token // the .
	Root     string
	Subfield *FieldAccess
}

type Assignment struct {
	Tok    lexer.Token // the =
	Target Expr        // must be Identifier or FieldAccess
	Value  Expr
}

type Pipeline struct {
	Tok   lexer.Token // the |>
	Expr  Expr
	Calls []Expr // each element is an identifier or a Call
}

// --- Node implementations ---

func (n ConstDecl) Token() lexer.Token         { return n.Tok }
func (n LetDecl) Token() lexer.Token           { return n.Tok }
func (n FnDecl) Token() lexer.Token            { return n.Tok }
func (n TypeDecl) Token() lexer.Token          { return n.Tok }
func (n Param) Token() lexer.Token             { return n.Tok }
func (n Variant) Token() lexer.Token           { return n.Tok }
func (n Field) Token() lexer.Token             { return n.Tok }
func (n PrimitiveTypeExpr) Token() lexer.Token { return n.Tok }
func (n AppliedTypeExpr) Token() lexer.Token   { return n.Tok }
func (n FunctionTypeExpr) Token() lexer.Token  { return n.Tok }
func (n Block) Token() lexer.Token             { return n.Tok }
func (n Match) Token() lexer.Token             { return n.Tok }
func (n MatchArm) Token() lexer.Token          { return n.Tok }
func (n LiteralPattern) Token() lexer.Token    { return n.Tok }
func (n VariantPattern) Token() lexer.Token    { return n.Tok }
func (n WildcardPattern) Token() lexer.Token   { return n.Tok }
func (n Call) Token() lexer.Token              { return n.Tok }
func (n Identifier) Token() lexer.Token        { return n.Tok }
func (n IntLiteral) Token() lexer.Token        { return n.Tok }
func (n FloatLiteral) Token() lexer.Token      { return n.Tok }
func (n BoolLiteral) Token() lexer.Token       { return n.Tok }
func (n Macro) Token() lexer.Token             { return n.Tok }
func (n FieldAccess) Token() lexer.Token       { return n.Tok }
func (n Assignment) Token() lexer.Token        { return n.Tok }
func (n Pipeline) Token() lexer.Token          { return n.Tok }

// --- Marker methods (sealed interfaces) ---

func (ConstDecl) declNode() {}
func (LetDecl) declNode()   {}
func (FnDecl) declNode()    {}
func (TypeDecl) declNode()  {}

func (PrimitiveTypeExpr) typeExprNode() {}
func (AppliedTypeExpr) typeExprNode()   {}
func (FunctionTypeExpr) typeExprNode()  {}

func (Block) exprNode()        {}
func (Match) exprNode()        {}
func (Call) exprNode()         {}
func (Identifier) exprNode()   {}
func (IntLiteral) exprNode()   {}
func (FloatLiteral) exprNode() {}
func (BoolLiteral) exprNode()  {}
func (Macro) exprNode()        {}
func (FieldAccess) exprNode()  {}
func (Assignment) exprNode()   {}
func (Pipeline) exprNode()     {}

func (LiteralPattern) patternNode()  {}
func (VariantPattern) patternNode()  {}
func (WildcardPattern) patternNode() {}
