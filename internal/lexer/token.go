package lexer

import "fmt"

//go:generate stringer -type=TokenKind
type TokenKind int

const (
	// Special tokens
	TOKEN_EOF TokenKind = iota
	TOKEN_ERROR
	TOKEN_NEWLINE

	// Keywords
	KEYWORD_LET
	KEYWORD_CONST
	KEYWORD_FN
	KEYWORD_TYPE
	KEYWORD_MATCH
	KEYWORD_TRUE
	KEYWORD_FALSE

	// Symbols
	SYMBOL_LPAREN   // (
	SYMBOL_RPAREN   // )
	SYMBOL_LBRACK   // {
	SYMBOL_RBRACK   // }
	SYMBOL_LSQBRA   // [
	SYMBOL_RSQBRA   // ]
	SYMBOL_EQUALS   // = (assignment)
	SYMBOL_COLON    // : (type declaration)
	SYMBOL_FATARR   // => (match branches)
	SYMBOL_PLUS     // + (sum type separator)
	SYMBOL_THINARR  // -> (return types)
	SYMBOL_DOT      // . (field access)
	SYMBOL_PIPELN   // |> (pipeline)
	SYMBOL_AT       // @ (macro prefix)
	SYMBOL_COMMA    // , (param or field separator)
	SYMBOL_WILDCARD // * (wildcard)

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
