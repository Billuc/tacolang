package lexer

import (
	"errors"
	"strings"
)

const (
	SPACE      = ' '
	TAB        = '\t'
	CR         = '\r'
	NEWLINE    = '\n'
	UNDERSCORE = '_'
	DOT        = '.'
)

type Lexer struct {
	source []rune
	pos    int
	line   int
	col    int
	file   string
}

func New(source string, file string) *Lexer {
	return &Lexer{
		source: []rune(source),
		pos:    -1,
		line:   1,
		col:    0,
		file:   file,
	}
}

func (l *Lexer) Tokenize() ([]Token, error) {
	tokens := make([]Token, 0, 100)

	for {
		l.skipWhitespace()
		r, err := l.advance()

		if err != nil {
			tokens = append(tokens, Token{
				Kind:   TOKEN_EOF,
				Lexeme: "",
				Line:   l.line,
				Col:    l.col,
				File:   l.file,
			})
			return tokens, nil
		}

		kind, err := mapSymbol(r)

		if err == nil {
			tokens = append(tokens, Token{
				Kind:   kind,
				Lexeme: string(r),
				Line:   l.line,
				Col:    l.col,
				File:   l.file,
			})
			continue
		}

		if r == '=' {
			r, _ := l.peek()
			if r == '>' {
				tokens = append(tokens, Token{
					Kind:   SYMBOL_FATARR,
					Lexeme: "=>",
					Line:   l.line,
					Col:    l.col,
					File:   l.file,
				})
				l.advance()
			} else {
				tokens = append(tokens, Token{
					Kind:   SYMBOL_EQUALS,
					Lexeme: "=",
					Line:   l.line,
					Col:    l.col,
					File:   l.file,
				})
			}
		} else if r == '-' {
			r, _ := l.peek()
			switch {
			case r == '>':
				tokens = append(tokens, Token{
					Kind:   SYMBOL_THINARR,
					Lexeme: "->",
					Line:   l.line,
					Col:    l.col,
					File:   l.file,
				})
				l.advance()
			case isDigit(r):
				line := l.line
				col := l.col
				literal, isFloat := l.readNumber()
				kind := TOKEN_INT_LITERAL
				if isFloat {
					kind = TOKEN_FLOAT_LITERAL
				}

				tokens = append(tokens, Token{
					Kind:   kind,
					Lexeme: "-" + literal,
					Line:   line,
					Col:    col,
					File:   l.file,
				})
			default:
				tokens = append(tokens, Token{
					Kind:   TOKEN_ERROR,
					Lexeme: "Unexpected '" + string(r) + "' after '-'",
					Line:   l.line,
					Col:    l.col,
					File:   l.file,
				})
			}
		} else if r == '|' {
			r, _ := l.peek()
			if r == '>' {
				tokens = append(tokens, Token{
					Kind:   SYMBOL_PIPELN,
					Lexeme: "|>",
					Line:   l.line,
					Col:    l.col,
					File:   l.file,
				})
				l.advance()
			} else {
				tokens = append(tokens, Token{
					Kind:   TOKEN_ERROR,
					Lexeme: "Unexpected '" + string(r) + "' after '|'",
					Line:   l.line,
					Col:    l.col,
					File:   l.file,
				})
			}
		} else if isDigit(r) {
			line := l.line
			col := l.col
			literal, isFloat := l.readNumber()
			kind := TOKEN_INT_LITERAL
			if isFloat {
				kind = TOKEN_FLOAT_LITERAL
			}

			tokens = append(tokens, Token{
				Kind:   kind,
				Lexeme: string(r) + literal,
				Line:   line,
				Col:    col,
				File:   l.file,
			})
		} else if isCharacter(r) {
			line := l.line
			col := l.col
			identifier := string(r) + l.readIdentifier()
			kind, err := mapKeywords(identifier)
			if err != nil {
				kind = TOKEN_IDENTIFIER
			}

			tokens = append(tokens, Token{
				Kind:   kind,
				Lexeme: identifier,
				Line:   line,
				Col:    col,
				File:   l.file,
			})
		} else if r == '#' {
			l.skipComment()
		} else {
			tokens = append(tokens, Token{
				Kind:   TOKEN_ERROR,
				Lexeme: "Unexpected character: '" + string(r) + "'",
				Line:   l.line,
				Col:    l.col,
				File:   l.file,
			})
		}
	}
}

func mapSymbol(r rune) (TokenKind, error) {
	switch r {
	case '(':
		return SYMBOL_LPAREN, nil
	case ')':
		return SYMBOL_RPAREN, nil
	case '{':
		return SYMBOL_LBRACK, nil
	case '}':
		return SYMBOL_RBRACK, nil
	case '[':
		return SYMBOL_LSQBRA, nil
	case ']':
		return SYMBOL_RSQBRA, nil
	case ':':
		return SYMBOL_COLON, nil
	case '+':
		return SYMBOL_PLUS, nil
	case DOT:
		return SYMBOL_DOT, nil
	case '@':
		return SYMBOL_AT, nil
	case NEWLINE:
		return TOKEN_NEWLINE, nil
	case ',':
		return SYMBOL_COMMA, nil
	case '*':
		return SYMBOL_WILDCARD, nil
	default:
		return 0, errors.New("Not a simple symbol")
	}
}

func mapKeywords(identifier string) (TokenKind, error) {
	switch identifier {
	case "let":
		return KEYWORD_LET, nil
	case "const":
		return KEYWORD_CONST, nil
	case "fn":
		return KEYWORD_FN, nil
	case "type":
		return KEYWORD_TYPE, nil
	case "match":
		return KEYWORD_MATCH, nil
	case "true":
		return KEYWORD_TRUE, nil
	case "false":
		return KEYWORD_FALSE, nil
	default:
		return 0, errors.New("Not a keyword")
	}
}

func (l *Lexer) peek() (rune, bool) {
	if len(l.source) <= l.pos+1 {
		return 0, true
	}
	return l.source[l.pos+1], false
}

func (l *Lexer) advance() (rune, error) {
	if l.pos >= 0 && l.pos < len(l.source) {
		if l.source[l.pos] == NEWLINE {
			l.line++
			l.col = 0
		}
	}
	l.pos++
	l.col++
	if len(l.source) <= l.pos {
		return 0, errors.New("EOF reached")
	}
	return l.source[l.pos], nil
}

func (l *Lexer) skipWhitespace() {
	for {
		r, end := l.peek()
		if end || (r != SPACE && r != TAB && r != CR) {
			return
		}

		l.advance()
	}
}

func (l *Lexer) skipComment() {
	for {
		r, end := l.peek()
		if end || r == NEWLINE {
			return
		}

		l.advance()
	}
}

func (l *Lexer) readIdentifier() string {
	var identifier strings.Builder

	for {
		r, end := l.peek()
		if end || (r != UNDERSCORE && !isCharacter(r) && !isDigit(r)) {
			break
		}
		r, _ = l.advance()
		identifier.WriteRune(r)
	}

	return identifier.String()
}

func (l *Lexer) readNumber() (string, bool) {
	// returns (lexeme, isFloat)
	var lexeme strings.Builder
	isFloat := false

	for {
		r, end := l.peek()
		if end {
			break
		}
		if r == DOT && isFloat {
			break
		}
		if r != DOT && !isDigit(r) {
			break
		}
		r, _ = l.advance()
		if r == DOT {
			isFloat = true
		}
		lexeme.WriteRune(r)
	}

	return lexeme.String(), isFloat
}

func isCharacter(r rune) bool {
	if r >= 'a' && r <= 'z' {
		return true
	}
	if r >= 'A' && r <= 'Z' {
		return true
	}
	return false
}

func isDigit(r rune) bool {
	return r >= '0' && r <= '9'
}
