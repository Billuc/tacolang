package parser_test

import (
	"tacolang/internal/ast"
	"tacolang/internal/lexer"
	"tacolang/internal/parser"
	"testing"
)

func parseSource(t *testing.T, source string) (*ast.Program, error) {
	t.Helper()
	l := lexer.New(source, "test.taco")
	tokens, err := l.Tokenize()
	if err != nil {
		t.Fatalf("tokenize error: %v", err)
	}
	p := parser.New(tokens, "test.taco")
	return p.Parse()
}

// --- Program ---

func TestParseEmpty(t *testing.T) {
	prog, err := parseSource(t, "")
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	if len(prog.Decls) != 0 {
		t.Errorf("expected 0 decls, got %d", len(prog.Decls))
	}
}

func TestParseSingleConstDecl(t *testing.T) {
	prog, err := parseSource(t, "const x = 1\n")
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	if len(prog.Decls) != 1 {
		t.Fatalf("expected 1 decl, got %d", len(prog.Decls))
	}
	d, ok := prog.Decls[0].(*ast.ConstDecl)
	if !ok {
		t.Fatalf("expected *ast.ConstDecl, got %T", prog.Decls[0])
	}
	if d.Name != "x" {
		t.Errorf("expected Name=x, got %q", d.Name)
	}
}

func TestParseMultipleDecls(t *testing.T) {
	source := "const x = 1\nlet y = 2\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	if len(prog.Decls) != 2 {
		t.Fatalf("expected 2 decls, got %d", len(prog.Decls))
	}
}

// --- Const decl ---

func TestParseConstDeclWithoutType(t *testing.T) {
	source := "const name = 42\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.ConstDecl)
	if d.Name != "name" {
		t.Errorf("expected Name=name, got %q", d.Name)
	}
}

func TestParseConstDeclWithType(t *testing.T) {
	source := "const name: I32 = 42\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.ConstDecl)
	if d.Name != "name" {
		t.Errorf("expected Name=name, got %q", d.Name)
	}
}

func TestParseConstDeclIdentifierValue(t *testing.T) {
	source := "const x = y\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.ConstDecl)
	if d.Name != "x" {
		t.Errorf("expected Name=x, got %q", d.Name)
	}
}

// --- Let decl ---

func TestParseLetDeclWithoutType(t *testing.T) {
	source := "let x = 10\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.LetDecl)
	if d.Name != "x" {
		t.Errorf("expected Name=x, got %q", d.Name)
	}
}

func TestParseLetDeclWithType(t *testing.T) {
	source := "let x: Bool = true\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.LetDecl)
	if d.Name != "x" {
		t.Errorf("expected Name=x, got %q", d.Name)
	}
}

// --- Fn decl ---

func TestParseFnDeclNoParamsNoReturn(t *testing.T) {
	source := "fn main() { 42 }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	if d.Name != "main" {
		t.Errorf("expected Name=main, got %q", d.Name)
	}
	if len(d.Params) != 0 {
		t.Errorf("expected 0 params, got %d", len(d.Params))
	}
}

func TestParseFnDeclWithParams(t *testing.T) {
	source := "fn add(x: I32, y: I32) { x + y }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	if d.Name != "add" {
		t.Errorf("expected Name=add, got %q", d.Name)
	}
	if len(d.Params) != 2 {
		t.Fatalf("expected 2 params, got %d", len(d.Params))
	}
	if d.Params[0].Name != "x" {
		t.Errorf("expected param[0] Name=x, got %q", d.Params[0].Name)
	}
	if d.Params[1].Name != "y" {
		t.Errorf("expected param[1] Name=y, got %q", d.Params[1].Name)
	}
}

func TestParseFnDeclWithReturnType(t *testing.T) {
	source := "fn add(x: I32) -> I32 { x }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	if d.Name != "add" {
		t.Errorf("expected Name=add, got %q", d.Name)
	}
}

func TestParseFnDeclEmptyBody(t *testing.T) {
	source := "fn nop() {}\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	if d.Name != "nop" {
		t.Errorf("expected Name=nop, got %q", d.Name)
	}
}

// --- Type decl ---

func TestParseTypeDeclSingleVariant(t *testing.T) {
	source := "type Color = Red\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.TypeDecl)
	if d.Name != "Color" {
		t.Errorf("expected Name=Color, got %q", d.Name)
	}
	if len(d.Variants) != 1 {
		t.Fatalf("expected 1 variant, got %d", len(d.Variants))
	}
	if d.Variants[0].Name != "Red" {
		t.Errorf("expected variant Name=Red, got %q", d.Variants[0].Name)
	}
}

func TestParseTypeDeclMultipleVariants(t *testing.T) {
	source := "type Bool = True + False\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.TypeDecl)
	if d.Name != "Bool" {
		t.Errorf("expected Name=Bool, got %q", d.Name)
	}
	if len(d.Variants) != 2 {
		t.Fatalf("expected 2 variants, got %d", len(d.Variants))
	}
	if d.Variants[0].Name != "True" {
		t.Errorf("expected variant[0] Name=True, got %q", d.Variants[0].Name)
	}
	if d.Variants[1].Name != "False" {
		t.Errorf("expected variant[1] Name=False, got %q", d.Variants[1].Name)
	}
}

func TestParseTypeDeclVariantWithFields(t *testing.T) {
	source := "type Option = Some(value: I32) + None\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.TypeDecl)
	if d.Name != "Option" {
		t.Errorf("expected Name=Option, got %q", d.Name)
	}
	if len(d.Variants) != 2 {
		t.Fatalf("expected 2 variants, got %d", len(d.Variants))
	}
	if d.Variants[0].Name != "Some" {
		t.Errorf("expected variant[0] Name=Some, got %q", d.Variants[0].Name)
	}
	if len(d.Variants[0].Fields) != 1 {
		t.Fatalf("expected 1 field, got %d", len(d.Variants[0].Fields))
	}
	if d.Variants[0].Fields[0].Name != "value" {
		t.Errorf("expected field Name=value, got %q", d.Variants[0].Fields[0].Name)
	}
}

func TestParseTypeDeclVariantWithMultipleFields(t *testing.T) {
	source := "type Point = Pt(x: I32, y: I32)\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.TypeDecl)
	if d.Name != "Point" {
		t.Errorf("expected Name=Point, got %q", d.Name)
	}
	if len(d.Variants) != 1 {
		t.Fatalf("expected 1 variant, got %d", len(d.Variants))
	}
	if d.Variants[0].Name != "Pt" {
		t.Errorf("expected variant Name=Pt, got %q", d.Variants[0].Name)
	}
	if len(d.Variants[0].Fields) != 2 {
		t.Fatalf("expected 2 fields, got %d", len(d.Variants[0].Fields))
	}
	if d.Variants[0].Fields[1].Name != "y" {
		t.Errorf("expected field[1] Name=y, got %q", d.Variants[0].Fields[1].Name)
	}
}

func TestParseTypeDeclProductType(t *testing.T) {
	source := "type Pair = Pair(first: I32, second: I32)\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.TypeDecl)
	if d.Name != "Pair" {
		t.Errorf("expected Name=Pair, got %q", d.Name)
	}
	if len(d.Variants) != 1 {
		t.Fatalf("expected 1 variant, got %d", len(d.Variants))
	}
}

// --- Block ---

func TestParseBlockEmpty(t *testing.T) {
	source := "fn f() {}\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	if d.Body == nil {
		t.Fatal("Body is nil")
	}
	if len(d.Body.Stmts) != 0 {
		t.Errorf("expected 0 stmts, got %d", len(d.Body.Stmts))
	}
}

func TestParseBlockWithTerminalExpr(t *testing.T) {
	source := "fn f() { 42 }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	if d.Body.Terminal == nil {
		t.Fatal("expected terminal expr, got nil")
	}
}

func TestParseBlockWithDecls(t *testing.T) {
	source := "fn f() { let x = 1\n const y = 2\n }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	if len(d.Body.Stmts) != 2 {
		t.Fatalf("expected 2 stmts, got %d", len(d.Body.Stmts))
	}
}

// --- Pattern ---

func TestParsePatternWildcard(t *testing.T) {
	source := "fn f() { match x { * => 1 } }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	m := d.Body.Terminal.(*ast.Match)
	arm := m.Arms[0]
	if _, ok := arm.Pattern.(*ast.WildcardPattern); !ok {
		t.Errorf("expected WildcardPattern, got %T", arm.Pattern)
	}
}

func TestParsePatternIntLiteral(t *testing.T) {
	source := "fn f() { match x { 0 => 1 } }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	m := d.Body.Terminal.(*ast.Match)
	arm := m.Arms[0]
	lp, ok := arm.Pattern.(*ast.LiteralPattern)
	if !ok {
		t.Fatalf("expected LiteralPattern, got %T", arm.Pattern)
	}
	if _, ok := lp.Literal.(*ast.IntLiteral); !ok {
		t.Errorf("expected IntLiteral, got %T", lp.Literal)
	}
}

func TestParsePatternFloatLiteral(t *testing.T) {
	source := "fn f() { match x { 3.14 => 1 } }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	m := d.Body.Terminal.(*ast.Match)
	arm := m.Arms[0]
	lp := arm.Pattern.(*ast.LiteralPattern)
	if _, ok := lp.Literal.(*ast.FloatLiteral); !ok {
		t.Errorf("expected FloatLiteral, got %T", lp.Literal)
	}
}

func TestParsePatternTrue(t *testing.T) {
	source := "fn f() { match x { true => 1 } }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	m := d.Body.Terminal.(*ast.Match)
	arm := m.Arms[0]
	lp := arm.Pattern.(*ast.LiteralPattern)
	b, ok := lp.Literal.(*ast.BoolLiteral)
	if !ok {
		t.Fatalf("expected BoolLiteral, got %T", lp.Literal)
	}
	if b.Value != true {
		t.Errorf("expected true, got %v", b.Value)
	}
}

func TestParsePatternFalse(t *testing.T) {
	source := "fn f() { match x { false => 0 } }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	m := d.Body.Terminal.(*ast.Match)
	arm := m.Arms[0]
	lp := arm.Pattern.(*ast.LiteralPattern)
	b := lp.Literal.(*ast.BoolLiteral)
	if b.Value != false {
		t.Errorf("expected false, got %v", b.Value)
	}
}

func TestParsePatternVariantNoSubpatterns(t *testing.T) {
	source := "fn f() { match x { None => 0 } }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	m := d.Body.Terminal.(*ast.Match)
	arm := m.Arms[0]
	vp, ok := arm.Pattern.(*ast.VariantPattern)
	if !ok {
		t.Fatalf("expected VariantPattern, got %T", arm.Pattern)
	}
	if vp.Name != "None" {
		t.Errorf("expected Name=None, got %q", vp.Name)
	}
	if len(vp.Subpatterns) != 0 {
		t.Errorf("expected 0 subpatterns, got %d", len(vp.Subpatterns))
	}
}

func TestParsePatternVariantWithSubpatterns(t *testing.T) {
	source := "fn f() { match x { Some(v) => v } }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	m := d.Body.Terminal.(*ast.Match)
	arm := m.Arms[0]
	vp := arm.Pattern.(*ast.VariantPattern)
	if vp.Name != "Some" {
		t.Errorf("expected Name=Some, got %q", vp.Name)
	}
	if len(vp.Subpatterns) != 1 {
		t.Errorf("expected 1 subpattern, got %d", len(vp.Subpatterns))
	}
}

func TestParsePatternVariantWithMultipleSubpatterns(t *testing.T) {
	source := "fn f() { match x { Pair(a, b) => a } }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	m := d.Body.Terminal.(*ast.Match)
	arm := m.Arms[0]
	vp := arm.Pattern.(*ast.VariantPattern)
	if vp.Name != "Pair" {
		t.Errorf("expected Name=Pair, got %q", vp.Name)
	}
	if len(vp.Subpatterns) != 2 {
		t.Errorf("expected 2 subpatterns, got %d", len(vp.Subpatterns))
	}
}

// --- Match arm ---

func TestParseMatchArm(t *testing.T) {
	source := "fn f() { match x { * => 42 } }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	m := d.Body.Terminal.(*ast.Match)
	if len(m.Arms) != 1 {
		t.Fatalf("expected 1 arm, got %d", len(m.Arms))
	}
	arm := m.Arms[0]
	if arm.Pattern == nil {
		t.Error("Pattern is nil")
	}
	if arm.Body == nil {
		t.Error("Body is nil")
	}
}

func TestParseMultipleMatchArms(t *testing.T) {
	source := "fn f() { match x { 0 => 1 * => 2 } }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	m := d.Body.Terminal.(*ast.Match)
	if len(m.Arms) != 2 {
		t.Fatalf("expected 2 arms, got %d", len(m.Arms))
	}
}

// --- Macro ---

func TestParseMacroWithoutArgs(t *testing.T) {
	source := "fn f() { @alloc }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	m, ok := d.Body.Terminal.(*ast.Macro)
	if !ok {
		t.Fatalf("expected Macro, got %T", d.Body.Terminal)
	}
	if m.Name != "alloc" {
		t.Errorf("expected Name=alloc, got %q", m.Name)
	}
	if len(m.Args) != 0 {
		t.Errorf("expected 0 args, got %d", len(m.Args))
	}
}

func TestParseMacroWithArgs(t *testing.T) {
	source := `fn f() { @import("bar/foo") }` + "\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	m, ok := d.Body.Terminal.(*ast.Macro)
	if !ok {
		t.Fatalf("expected Macro, got %T", d.Body.Terminal)
	}
	if m.Name != "import" {
		t.Errorf("expected Name=import, got %q", m.Name)
	}
	if len(m.Args) != 1 {
		t.Errorf("expected 1 arg, got %d", len(m.Args))
	}
}

// --- Call ---

func TestParseCallNoArgs(t *testing.T) {
	source := "fn f() { f() }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	c, ok := d.Body.Terminal.(*ast.Call)
	if !ok {
		t.Fatalf("expected Call, got %T", d.Body.Terminal)
	}
	if len(c.Args) != 0 {
		t.Errorf("expected 0 args, got %d", len(c.Args))
	}
}

func TestParseCallWithArgs(t *testing.T) {
	source := "fn f() { add(1, 2) }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	c, ok := d.Body.Terminal.(*ast.Call)
	if !ok {
		t.Fatalf("expected Call, got %T", d.Body.Terminal)
	}
	if len(c.Args) != 2 {
		t.Errorf("expected 2 args, got %d", len(c.Args))
	}
}

// --- Pipeline ---

func TestParsePipeSingle(t *testing.T) {
	source := "fn f() { x |> process }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	p, ok := d.Body.Terminal.(*ast.Pipeline)
	if !ok {
		t.Fatalf("expected Pipeline, got %T", d.Body.Terminal)
	}
	if len(p.Calls) != 1 {
		t.Errorf("expected 1 call, got %d", len(p.Calls))
	}
}

func TestParsePipeMultiple(t *testing.T) {
	source := "fn f() { a |> b |> c }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	p, ok := d.Body.Terminal.(*ast.Pipeline)
	if !ok {
		t.Fatalf("expected Pipeline, got %T", d.Body.Terminal)
	}
	if len(p.Calls) != 2 {
		t.Errorf("expected 2 calls, got %d", len(p.Calls))
	}
}

// --- Assignment ---

func TestParseAssignment(t *testing.T) {
	source := "fn f() { x = 42 }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	a, ok := d.Body.Terminal.(*ast.Assignment)
	if !ok {
		t.Fatalf("expected Assignment, got %T", d.Body.Terminal)
	}
}

// --- Primary expressions ---

func TestParseIdentifier(t *testing.T) {
	source := "fn f() { foo }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	id, ok := d.Body.Terminal.(*ast.Identifier)
	if !ok {
		t.Fatalf("expected Identifier, got %T", d.Body.Terminal)
	}
	if id.Name != "foo" {
		t.Errorf("expected Name=foo, got %q", id.Name)
	}
}

func TestParseIntLiteral(t *testing.T) {
	source := "fn f() { 42 }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	lit, ok := d.Body.Terminal.(*ast.IntLiteral)
	if !ok {
		t.Fatalf("expected IntLiteral, got %T", d.Body.Terminal)
	}
	if lit.Value != 42 {
		t.Errorf("expected 42, got %d", lit.Value)
	}
}

func TestParseFloatLiteral(t *testing.T) {
	source := "fn f() { 3.14 }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	lit, ok := d.Body.Terminal.(*ast.FloatLiteral)
	if !ok {
		t.Fatalf("expected FloatLiteral, got %T", d.Body.Terminal)
	}
	if lit.Value != 3.14 {
		t.Errorf("expected 3.14, got %f", lit.Value)
	}
}

func TestParseBoolLiteralTrue(t *testing.T) {
	source := "fn f() { true }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	b, ok := d.Body.Terminal.(*ast.BoolLiteral)
	if !ok {
		t.Fatalf("expected BoolLiteral, got %T", d.Body.Terminal)
	}
	if b.Value != true {
		t.Errorf("expected true, got %v", b.Value)
	}
}

func TestParseBoolLiteralFalse(t *testing.T) {
	source := "fn f() { false }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	b, ok := d.Body.Terminal.(*ast.BoolLiteral)
	if !ok {
		t.Fatalf("expected BoolLiteral, got %T", d.Body.Terminal)
	}
	if b.Value != false {
		t.Errorf("expected false, got %v", b.Value)
	}
}

func TestParseParenthesizedExpr(t *testing.T) {
	source := "fn f() { (42) }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	lit, ok := d.Body.Terminal.(*ast.IntLiteral)
	if !ok {
		t.Fatalf("expected IntLiteral, got %T", d.Body.Terminal)
	}
	if lit.Value != 42 {
		t.Errorf("expected 42, got %d", lit.Value)
	}
}

// --- Field access ---

func TestParseFieldAccess(t *testing.T) {
	source := "fn f() { point.x }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	fa, ok := d.Body.Terminal.(*ast.FieldAccess)
	if !ok {
		t.Fatalf("expected FieldAccess, got %T", d.Body.Terminal)
	}
	if fa.Field != "x" {
		t.Errorf("expected Field=x, got %q", fa.Field)
	}
}

// --- Type expr ---

func TestParseTypeExprPrimitive(t *testing.T) {
	source := "let x: I32 = 0\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.LetDecl)
	p, ok := d.TypeAnn.(*ast.PrimitiveTypeExpr)
	if !ok {
		t.Fatalf("expected PrimitiveTypeExpr, got %T", d.TypeAnn)
	}
	if p.Name != "I32" {
		t.Errorf("expected Name=I32, got %q", p.Name)
	}
}

func TestParseTypeExprApplied(t *testing.T) {
	source := "let x: Owned(I32) = @alloc\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.LetDecl)
	a, ok := d.TypeAnn.(*ast.AppliedTypeExpr)
	if !ok {
		t.Fatalf("expected AppliedTypeExpr, got %T", d.TypeAnn)
	}
	if a.Name != "Owned" {
		t.Errorf("expected Name=Owned, got %q", a.Name)
	}
}

func TestParseTypeExprFunction(t *testing.T) {
	source := "fn f(x: (I32, I32) -> I32) {}\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	ft, ok := d.Params[0].Type.(*ast.FunctionTypeExpr)
	if !ok {
		t.Fatalf("expected FunctionTypeExpr, got %T", d.Params[0].Type)
	}
	if len(ft.Params) != 2 {
		t.Errorf("expected 2 param types, got %d", len(ft.Params))
	}
}

// --- Match expr ---

func TestParseMatchExpr(t *testing.T) {
	source := "fn f() { match x { * => 1 } }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	m, ok := d.Body.Terminal.(*ast.Match)
	if !ok {
		t.Fatalf("expected Match, got %T", d.Body.Terminal)
	}
	if len(m.Arms) != 1 {
		t.Errorf("expected 1 arm, got %d", len(m.Arms))
	}
}

func TestParseMatchExprMultipleArms(t *testing.T) {
	source := "fn f() { match x { 0 => 1 * => 2 } }\n"
	prog, err := parseSource(t, source)
	if err != nil {
		t.Fatalf("Parse() returned error: %v", err)
	}
	d := prog.Decls[0].(*ast.FnDecl)
	m := d.Body.Terminal.(*ast.Match)
	if len(m.Arms) != 2 {
		t.Fatalf("expected 2 arms, got %d", len(m.Arms))
	}
}

// --- Error recovery ---

func TestParseErrorUnexpectedToken(t *testing.T) {
	source := "const 123 = 1\n"
	l := lexer.New(source, "test.taco")
	tokens, err := l.Tokenize()
	if err != nil {
		t.Fatalf("tokenize error: %v", err)
	}
	p := parser.New(tokens, "test.taco")
	prog, err := p.Parse()
	if err == nil {
		t.Error("expected error, got nil")
	}
	if prog != nil {
		t.Logf("program returned despite error, decls=%d", len(prog.Decls))
	}
}

func TestParseErrorMissingEquals(t *testing.T) {
	source := "const x 1\n"
	l := lexer.New(source, "test.taco")
	tokens, err := l.Tokenize()
	if err != nil {
		t.Fatalf("tokenize error: %v", err)
	}
	p := parser.New(tokens, "test.taco")
	prog, err := p.Parse()
	if err == nil {
		t.Error("expected error, got nil")
	}
	_ = prog
}
