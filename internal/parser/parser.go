package parser

import (
	"fmt"
	"strconv"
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

func New(tokens []lexer.Token, file string) *Parser {
	return &Parser{
		tokens: tokens,
		pos:    0,
		file:   file,
		errors: make([]ParseError, 0),
	}
}

func (p *Parser) Parse() (*ast.Program, error)

func (p *Parser) parseDecl() ast.Decl {
	tok := p.peek()

	switch tok.Kind {
	case lexer.KEYWORD_CONST:
		return p.parseConstDecl()
	case lexer.KEYWORD_LET:
		return p.parseLetDecl()
	case lexer.KEYWORD_FN:
		return p.parseFnDecl()
	case lexer.KEYWORD_TYPE:
		return p.parseTypeDecl()
	default:
		p.errorf(tok, "Expected a declaration but got a token of type %s", tok.Kind)
		return nil
	}
}

func (p *Parser) parseConstDecl() *ast.ConstDecl {
	const_tok := p.expect(lexer.KEYWORD_CONST)
	identifier_tok := p.expect(lexer.TOKEN_IDENTIFIER)

	var type_ann ast.TypeExpr = nil
	tok := p.peek()
	if tok.Kind == lexer.SYMBOL_COLON {
		p.advance()
		type_ann = p.parseTypeExpr()
	}

	_ = p.expect(lexer.SYMBOL_EQUALS)
	expr := p.parseExpr()

	return &ast.ConstDecl{
		Tok:     const_tok,
		Name:    identifier_tok.Lexeme,
		TypeAnn: &type_ann,
		Value:   expr,
	}
}

func (p *Parser) parseLetDecl() *ast.LetDecl {
	let_tok := p.expect(lexer.KEYWORD_LET)
	identifier_tok := p.expect(lexer.TOKEN_IDENTIFIER)

	var type_ann ast.TypeExpr = nil
	tok := p.peek()
	if tok.Kind == lexer.SYMBOL_COLON {
		p.advance()
		type_ann = p.parseTypeExpr()
	}

	_ = p.expect(lexer.SYMBOL_EQUALS)
	expr := p.parseExpr()

	return &ast.LetDecl{
		Tok:     let_tok,
		Name:    identifier_tok.Lexeme,
		TypeAnn: &type_ann,
		Value:   expr,
	}
}

func (p *Parser) parseFnDecl() *ast.FnDecl {
	fn_tok := p.expect(lexer.KEYWORD_FN)
	identifier_tok := p.expect(lexer.TOKEN_IDENTIFIER)

	_ = p.expect(lexer.SYMBOL_LPAREN)
	params := make([]ast.Param, 0)
	tok := p.peek()
	for tok.Kind != lexer.SYMBOL_RPAREN {
		param := p.parseParam()
		params = append(params, param)
		comma := p.accept(lexer.SYMBOL_COMMA)
		if !comma {
			break
		}
		tok = p.peek()
	}
	_ = p.expect(lexer.SYMBOL_RPAREN)

	var return_type ast.TypeExpr = nil
	tok = p.peek()
	if tok.Kind == lexer.SYMBOL_THINARR {
		_ = p.advance()
		return_type = p.parseTypeExpr()
	}

	body := p.parseBlock()

	return &ast.FnDecl{
		Tok:        fn_tok,
		Name:       identifier_tok.Lexeme,
		Params:     params,
		ReturnType: &return_type,
		Body:       body,
	}
}

func (p *Parser) parseTypeDecl() *ast.TypeDecl {
	type_tok := p.expect(lexer.KEYWORD_TYPE)
	identifier_tok := p.expect(lexer.TOKEN_IDENTIFIER)
	_ = p.expect(lexer.SYMBOL_EQUALS)

	variants := make([]ast.Variant, 1)
	variant := p.parseVariant()
	variants = append(variants, variant)

	tok := p.peek()
	for tok.Kind == lexer.SYMBOL_PLUS {
		p.advance()
		variant = p.parseVariant()
		variants = append(variants, variant)
		tok = p.peek()
	}

	return &ast.TypeDecl{
		Tok:      type_tok,
		Name:     identifier_tok.Lexeme,
		Variants: variants,
	}
}

func (p *Parser) parseParam() ast.Param {
	identifier_tok := p.expect(lexer.TOKEN_IDENTIFIER)
	_ = p.expect(lexer.SYMBOL_COLON)
	type_expr := p.parseTypeExpr()

	return ast.Param{
		Tok:  identifier_tok,
		Name: identifier_tok.Lexeme,
		Type: type_expr,
	}
}

func (p *Parser) parseVariant() ast.Variant {
	identifier_tok := p.expect(lexer.TOKEN_IDENTIFIER)

	fields := make([]ast.Field, 0)
	tok := p.peek()
	if tok.Kind == lexer.SYMBOL_LPAREN {
		p.advance()
		tok := p.peek()
		for tok.Kind != lexer.SYMBOL_RPAREN {
			field := p.parseField()
			fields = append(fields, field)
			comma := p.accept(lexer.SYMBOL_COMMA)
			if !comma {
				break
			}
			tok = p.peek()
		}
	}

	return ast.Variant{
		Tok:    identifier_tok,
		Name:   identifier_tok.Lexeme,
		Fields: fields,
	}
}

func (p *Parser) parseField() ast.Field {
	identifier_tok := p.expect(lexer.TOKEN_IDENTIFIER)
	_ = p.expect(lexer.SYMBOL_COLON)
	type_expr := p.parseTypeExpr()

	return ast.Field{
		Tok:  identifier_tok,
		Name: identifier_tok.Lexeme,
		Type: type_expr,
	}
}

func (p *Parser) parseTypeExpr() ast.TypeExpr

func (p *Parser) parseBlock() *ast.Block {
	lbracket := p.expect(lexer.SYMBOL_LBRACK)

	decls := make([]ast.Decl, 0)
	tok := p.peek()
	for tok.Kind == lexer.KEYWORD_CONST ||
		tok.Kind == lexer.KEYWORD_LET ||
		tok.Kind == lexer.KEYWORD_FN ||
		tok.Kind == lexer.KEYWORD_TYPE {
		decl := p.parseDecl()
		decls = append(decls, decl)
		tok = p.peek()
	}

	var expr ast.Expr = nil
	if tok.Kind != lexer.SYMBOL_RBRACK {
		expr = p.parseExpr()
	}

	p.expect(lexer.SYMBOL_RBRACK)

	return &ast.Block{
		Tok:      lbracket,
		Stmts:    decls,
		Terminal: expr,
	}
}

func (p *Parser) parseExpr() ast.Expr
func (p *Parser) parsePipeExpr() ast.Expr
func (p *Parser) parseAssignExpr() ast.Expr
func (p *Parser) parseMatchExpr() ast.Expr

func (p *Parser) parseCallExpr() ast.Expr {
	tok := p.peek()
	if tok.Kind == lexer.SYMBOL_AT {
		return p.parseMacroExpr()
	}

	primary := p.parsePrimaryExpr()
	tok = p.peek()
	if tok.Kind != lexer.SYMBOL_LPAREN {
		return ast.Call{
			Tok:    primary.Token(),
			Callee: primary,
			Args:   nil,
		}
	}

	p.advance()

	args := make([]ast.Expr, 0)
	tok = p.peek()
	for tok.Kind != lexer.SYMBOL_RPAREN {
		expr := p.parseExpr()
		args = append(args, expr)
		comma := p.accept(lexer.SYMBOL_COMMA)
		if !comma {
			break
		}
		tok = p.peek()
	}
	p.expect(lexer.SYMBOL_RPAREN)

	return ast.Call{
		Tok:    primary.Token(),
		Callee: primary,
		Args:   args,
	}
}

func (p *Parser) parsePrimaryExpr() ast.Expr {
	tok := p.peek()
	if tok.Kind == lexer.SYMBOL_LPAREN {
		p.advance()
		expr := p.parseExpr()
		p.expect(lexer.SYMBOL_RPAREN)
		return expr
	}

	identifier := p.expect(lexer.TOKEN_IDENTIFIER)
	tok = p.peek()
	if tok.Kind != lexer.SYMBOL_DOT {
		return ast.Identifier{
			Tok:  identifier,
			Name: identifier.Lexeme,
		}
	}

	root := ast.FieldAccess{
		Tok:      tok,
		Root:     identifier.Lexeme,
		Subfield: nil,
	}
	current := root

	for tok.Kind == lexer.SYMBOL_DOT {
		dot := p.advance()
		field := p.expect(lexer.TOKEN_IDENTIFIER)
		current.Subfield = &ast.FieldAccess{
			Tok:      dot,
			Root:     field.Lexeme,
			Subfield: nil,
		}
		tok = p.peek()
	}

	return root
}

func (p *Parser) parseMacroExpr() ast.Expr {
	at_tok := p.expect(lexer.SYMBOL_AT)
	identifier_tok := p.expect(lexer.TOKEN_IDENTIFIER)

	args := make([]ast.Expr, 0)
	tok := p.peek()
	if tok.Kind == lexer.SYMBOL_LPAREN {
		p.advance()
		tok := p.peek()
		for tok.Kind != lexer.SYMBOL_RPAREN {
			expr := p.parseExpr()
			args = append(args, expr)
			comma := p.accept(lexer.SYMBOL_COMMA)
			if !comma {
				break
			}
			tok = p.peek()
		}
	}

	return ast.Macro{
		Tok:  at_tok,
		Name: identifier_tok.Lexeme,
		Args: args,
	}
}

func (p *Parser) parseMatchArm() ast.MatchArm {
	pattern := p.parsePattern()
	tok := p.expect(lexer.SYMBOL_FATARR)
	expr := p.parseExpr()

	return ast.MatchArm{
		Tok:     tok,
		Pattern: pattern,
		Body:    expr,
	}
}

func (p *Parser) parsePattern() ast.Pattern {
	tok := p.peek()
	switch tok.Kind {
	case lexer.SYMBOL_WILDCARD:
		p.advance()
		return ast.WildcardPattern{
			Tok: tok,
		}
	case lexer.KEYWORD_TRUE:
		p.advance()
		return ast.LiteralPattern{
			Tok:     tok,
			Literal: ast.BoolLiteral{Tok: tok, Value: true},
		}
	case lexer.KEYWORD_FALSE:
		p.advance()
		return ast.LiteralPattern{
			Tok:     tok,
			Literal: ast.BoolLiteral{Tok: tok, Value: false},
		}
	case lexer.TOKEN_INT_LITERAL:
		p.advance()
		// Lets ignore the error for now since it shouldn't happen
		val, _ := strconv.ParseInt(tok.Lexeme, 10, 64)
		return ast.LiteralPattern{
			Tok:     tok,
			Literal: ast.IntLiteral{Tok: tok, Value: val},
		}
	case lexer.TOKEN_FLOAT_LITERAL:
		p.advance()
		// Lets ignore the error for now since it shouldn't happen
		val, _ := strconv.ParseFloat(tok.Lexeme, 64)
		return ast.LiteralPattern{
			Tok:     tok,
			Literal: ast.FloatLiteral{Tok: tok, Value: val},
		}
	default:
		// variant
		identifier_tok := p.expect(lexer.TOKEN_IDENTIFIER)

		patterns := make([]ast.Pattern, 0)
		tok := p.peek()
		if tok.Kind == lexer.SYMBOL_LPAREN {
			p.advance()
			tok := p.peek()
			for tok.Kind != lexer.SYMBOL_RPAREN {
				pattern := p.parsePattern()
				patterns = append(patterns, pattern)
				comma := p.accept(lexer.SYMBOL_COMMA)
				if !comma {
					break
				}
				tok = p.peek()
			}
		}

		return ast.VariantPattern{
			Tok:         identifier_tok,
			Name:        identifier_tok.Lexeme,
			Subpatterns: patterns,
		}
	}
}

// Helper methods
func (p *Parser) peek() lexer.Token {
	return p.tokens[p.pos]
}

func (p *Parser) advance() lexer.Token {
	result := p.tokens[p.pos]
	p.pos++
	return result
}

func (p *Parser) expect(kind lexer.TokenKind) lexer.Token {
	token := p.tokens[p.pos]
	if token.Kind == kind {
		return p.advance()
	}
	return p.unexpectedToken(token, "Expected a %s but got a %s", kind, token.Kind)
}

func (p *Parser) accept(kind lexer.TokenKind) bool {
	// consume if matches, return true
	token := p.tokens[p.pos]
	if token.Kind == kind {
		p.advance()
		return true
	}
	return false
}

func (p *Parser) expectNewline() {
	token := p.peek()
	if token.Kind != lexer.TOKEN_NEWLINE {
		p.errorf(token, "Expected TOKEN_NEWLINE, got %s", token.Kind)
		return
	}
	p.skipNewlines()
}

func (p *Parser) skipNewlines() {
	token := p.tokens[p.pos]
	for token.Kind == lexer.TOKEN_NEWLINE {
		p.advance()
		token = p.tokens[p.pos]
	}
}

func (p *Parser) unexpectedToken(tok lexer.Token, format string, args ...interface{}) lexer.Token {
	p.errorf(tok, format, args...)
	return lexer.Token{Kind: lexer.TOKEN_ERROR, Line: tok.Line, Col: tok.Col, File: tok.File}

}

func (p *Parser) errorf(tok lexer.Token, format string, args ...interface{}) {
	p.errors = append(p.errors, ParseError{
		Token:   tok,
		Message: fmt.Sprintf(format, args...),
	})
}
