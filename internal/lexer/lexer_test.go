package lexer_test

import (
	"tacolang/internal/lexer"
	"testing"
)

func tokenize(t *testing.T, source string) []lexer.Token {
	t.Helper()
	l := lexer.New(source, "test.taco")
	tokens, err := l.Tokenize()
	if err != nil {
		t.Fatalf("Tokenize() returned error: %v", err)
	}
	return tokens
}

func assertKind(t *testing.T, tok lexer.Token, want lexer.TokenKind) {
	t.Helper()
	if tok.Kind != want {
		t.Errorf("Kind = %v, want %v (lexeme=%q)", tok.Kind, want, tok.Lexeme)
	}
}

func assertLexeme(t *testing.T, tok lexer.Token, want string) {
	t.Helper()
	if tok.Lexeme != want {
		t.Errorf("Lexeme = %q, want %q", tok.Lexeme, want)
	}
}

func assertToken(t *testing.T, tok lexer.Token, kind lexer.TokenKind, lexeme string) {
	t.Helper()
	assertKind(t, tok, kind)
	assertLexeme(t, tok, lexeme)
}

func assertPosition(t *testing.T, tok lexer.Token, line, col int) {
	t.Helper()
	if tok.Line != line {
		t.Errorf("Line = %d, want %d", tok.Line, line)
	}
	if tok.Col != col {
		t.Errorf("Col = %d, want %d", tok.Col, col)
	}
}

func assertFile(t *testing.T, tok lexer.Token, want string) {
	t.Helper()
	if tok.File != want {
		t.Errorf("File = %q, want %q", tok.File, want)
	}
}

func assertEOF(t *testing.T, tokens []lexer.Token) {
	t.Helper()
	if len(tokens) < 1 {
		t.Fatal("expected at least one token")
	}
	last := tokens[len(tokens)-1]
	assertKind(t, last, lexer.TOKEN_EOF)
}

func TestNew(t *testing.T) {
	l := lexer.New("hello", "test.taco")
	if l == nil {
		t.Fatal("New() returned nil")
	}
}

func TestTokenizeEmpty(t *testing.T) {
	assertEOF(t, tokenize(t, ""))
}

func TestTokenizeSingleNewline(t *testing.T) {
	tokens := tokenize(t, "\n")
	assertToken(t, tokens[0], lexer.TOKEN_NEWLINE, "\n")
	assertToken(t, tokens[1], lexer.TOKEN_EOF, "")
	assertEOF(t, tokens)
}

func TestTokenizeMultipleNewlines(t *testing.T) {
	tokens := tokenize(t, "\n\n\n")
	for i := range 3 {
		assertToken(t, tokens[i], lexer.TOKEN_NEWLINE, "\n")
	}
	assertToken(t, tokens[3], lexer.TOKEN_EOF, "")
	assertEOF(t, tokens)
}

func TestTokenizeSingleCharSymbols(t *testing.T) {
	tests := []struct {
		name  string
		input string
		kind  lexer.TokenKind
	}{
		{"left paren", "(", lexer.SYMBOL_LPAREN},
		{"right paren", ")", lexer.SYMBOL_RPAREN},
		{"left brace", "{", lexer.SYMBOL_LBRACK},
		{"right brace", "}", lexer.SYMBOL_RBRACK},
		{"left square", "[", lexer.SYMBOL_LSQBRA},
		{"right square", "]", lexer.SYMBOL_RSQBRA},
		{"colon", ":", lexer.SYMBOL_COLON},
		{"plus", "+", lexer.SYMBOL_PLUS},
		{"dot", ".", lexer.SYMBOL_DOT},
		{"at", "@", lexer.SYMBOL_AT},
		{"newline", "\n", lexer.TOKEN_NEWLINE},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			assertToken(t, tokenize(t, tt.input)[0], tt.kind, tt.input)
			assertFile(t, tokenize(t, tt.input)[0], "test.taco")
		})
	}
}

func TestTokenizeEquals(t *testing.T) {
	assertToken(t, tokenize(t, "=")[0], lexer.SYMBOL_EQUALS, "=")
}

func TestTokenizeFatArrow(t *testing.T) {
	assertToken(t, tokenize(t, "=>")[0], lexer.SYMBOL_FATARR, "=>")
}

func TestTokenizeThinArrow(t *testing.T) {
	assertToken(t, tokenize(t, "->")[0], lexer.SYMBOL_THINARR, "->")
}

func TestTokenizePipeline(t *testing.T) {
	assertToken(t, tokenize(t, "|>")[0], lexer.SYMBOL_PIPELN, "|>")
}

func TestTokenizePipeAlone(t *testing.T) {
	assertKind(t, tokenize(t, "|")[0], lexer.TOKEN_ERROR)
}

func TestTokenizeDashAlone(t *testing.T) {
	assertKind(t, tokenize(t, "-")[0], lexer.TOKEN_ERROR)
}

func TestTokenizeDashFollowedByInvalid(t *testing.T) {
	assertKind(t, tokenize(t, "-.")[0], lexer.TOKEN_ERROR)
}

func TestTokenizeInteger(t *testing.T) {
	assertToken(t, tokenize(t, "42")[0], lexer.TOKEN_INT_LITERAL, "42")
}

func TestTokenizeFloat(t *testing.T) {
	assertToken(t, tokenize(t, "3.14")[0], lexer.TOKEN_FLOAT_LITERAL, "3.14")
}

func TestTokenizeNegativeInt(t *testing.T) {
	assertToken(t, tokenize(t, "-42")[0], lexer.TOKEN_INT_LITERAL, "-42")
}

func TestTokenizeNegativeFloat(t *testing.T) {
	assertToken(t, tokenize(t, "-3.14")[0], lexer.TOKEN_FLOAT_LITERAL, "-3.14")
}

func TestTokenizeIdentifier(t *testing.T) {
	tests := []struct {
		name  string
		input string
	}{
		{"simple", "foo"},
		{"with digits", "foo42"},
		{"mixed case", "FooBar"},
		{"with underscore", "foo_bar"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			assertToken(t, tokenize(t, tt.input)[0], lexer.TOKEN_IDENTIFIER, tt.input)
		})
	}
}

func TestTokenizeIdentifierStartingWithUnderscore(t *testing.T) {
	tokens := tokenize(t, "_foo")
	assertKind(t, tokens[0], lexer.TOKEN_ERROR)
	assertToken(t, tokens[1], lexer.TOKEN_IDENTIFIER, "foo")
}

func TestTokenizeIdentifierStartingWithUnderscoreInCode(t *testing.T) {
	source := "let _x = 42\n"
	tokens := tokenize(t, source)
	assertToken(t, tokens[0], lexer.KEYWORD_LET, "let")
	assertKind(t, tokens[1], lexer.TOKEN_ERROR)
	assertToken(t, tokens[2], lexer.TOKEN_IDENTIFIER, "x")
	assertToken(t, tokens[3], lexer.SYMBOL_EQUALS, "=")
	assertToken(t, tokens[4], lexer.TOKEN_INT_LITERAL, "42")
	assertToken(t, tokens[5], lexer.TOKEN_NEWLINE, "\n")
}

func TestTokenizeKeywords(t *testing.T) {
	tests := []struct {
		name  string
		input string
		kind  lexer.TokenKind
	}{
		{"let", "let", lexer.KEYWORD_LET},
		{"const", "const", lexer.KEYWORD_CONST},
		{"fn", "fn", lexer.KEYWORD_FN},
		{"type", "type", lexer.KEYWORD_TYPE},
		{"match", "match", lexer.KEYWORD_MATCH},
		{"true", "true", lexer.KEYWORD_TRUE},
		{"false", "false", lexer.KEYWORD_FALSE},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			assertToken(t, tokenize(t, tt.input)[0], tt.kind, tt.input)
		})
	}
}

func TestTokenizeComment(t *testing.T) {
	tokens := tokenize(t, "# comment\n")
	assertToken(t, tokens[0], lexer.TOKEN_NEWLINE, "\n")
}

func TestTokenizeCommentAfterValue(t *testing.T) {
	tokens := tokenize(t, "42 # comment\n")
	assertToken(t, tokens[0], lexer.TOKEN_INT_LITERAL, "42")
	assertToken(t, tokens[1], lexer.TOKEN_NEWLINE, "\n")
}

func TestTokenizeCommentWithoutNewline(t *testing.T) {
	tokens := tokenize(t, "# comment")
	assertToken(t, tokens[0], lexer.TOKEN_EOF, "")
}

func TestTokenizeWhitespace(t *testing.T) {
	assertToken(t, tokenize(t, "  42")[0], lexer.TOKEN_INT_LITERAL, "42")
}

func TestTokenizeTabAndCR(t *testing.T) {
	assertKind(t, tokenize(t, "\t\r42")[0], lexer.TOKEN_INT_LITERAL)
}

func TestTokenizeCRWhitespace(t *testing.T) {
	assertKind(t, tokenize(t, "\r42")[0], lexer.TOKEN_INT_LITERAL)
}

func TestTokenizeLargeNumber(t *testing.T) {
	assertToken(t, tokenize(t, "1234567890")[0], lexer.TOKEN_INT_LITERAL, "1234567890")
}

func TestTokenizeInvalidCharacter(t *testing.T) {
	tests := []struct {
		name  string
		input string
	}{
		{"question mark", "?"},
		{"semicolon", ";"},
		{"exclamation", "!"},
		{"comma", ","},
		{"underscore", "_"},
		{"backslash", "\\"},
		{"slash", "/"},
		{"percent", "%"},
		{"asterisk", "*"},
		{"tilde", "~"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			assertKind(t, tokenize(t, tt.input)[0], lexer.TOKEN_ERROR)
		})
	}
}

func TestTokenizePositionTracking(t *testing.T) {
	source := "(\n)"
	tokens := tokenize(t, source)
	if len(tokens) < 3 {
		t.Fatal("expected at least 3 tokens")
	}
	assertPosition(t, tokens[0], 1, 1)
	assertPosition(t, tokens[1], 1, 2)
	assertPosition(t, tokens[2], 2, 1)
}

func TestTokenizeIdentifierPosition(t *testing.T) {
	assertPosition(t, tokenize(t, "  foo")[0], 1, 3)
}

func TestTokenizeMultipleTokens(t *testing.T) {
	tokens := tokenize(t, "let x: I32 = 42\n")
	expected := []struct {
		kind   lexer.TokenKind
		lexeme string
	}{
		{lexer.KEYWORD_LET, "let"},
		{lexer.TOKEN_IDENTIFIER, "x"},
		{lexer.SYMBOL_COLON, ":"},
		{lexer.TOKEN_IDENTIFIER, "I32"},
		{lexer.SYMBOL_EQUALS, "="},
		{lexer.TOKEN_INT_LITERAL, "42"},
		{lexer.TOKEN_NEWLINE, "\n"},
	}
	for i, exp := range expected {
		assertToken(t, tokens[i], exp.kind, exp.lexeme)
	}
}

func TestTokenizeFnDecl(t *testing.T) {
	source := "fn add(x: I32 y: I32) -> I32 {}\n"
	tokens := tokenize(t, source)
	expected := []struct {
		kind   lexer.TokenKind
		lexeme string
	}{
		{lexer.KEYWORD_FN, "fn"},
		{lexer.TOKEN_IDENTIFIER, "add"},
		{lexer.SYMBOL_LPAREN, "("},
		{lexer.TOKEN_IDENTIFIER, "x"},
		{lexer.SYMBOL_COLON, ":"},
		{lexer.TOKEN_IDENTIFIER, "I32"},
		{lexer.TOKEN_IDENTIFIER, "y"},
		{lexer.SYMBOL_COLON, ":"},
		{lexer.TOKEN_IDENTIFIER, "I32"},
		{lexer.SYMBOL_RPAREN, ")"},
		{lexer.SYMBOL_THINARR, "->"},
		{lexer.TOKEN_IDENTIFIER, "I32"},
		{lexer.SYMBOL_LBRACK, "{"},
		{lexer.SYMBOL_RBRACK, "}"},
		{lexer.TOKEN_NEWLINE, "\n"},
	}
	for i, exp := range expected {
		assertToken(t, tokens[i], exp.kind, exp.lexeme)
	}
}

func TestTokenizeMatchExpr(t *testing.T) {
	source := "match x {\n  true => 1\n  false => 0\n}\n"
	tokens := tokenize(t, source)
	expected := []struct {
		kind   lexer.TokenKind
		lexeme string
	}{
		{lexer.KEYWORD_MATCH, "match"},
		{lexer.TOKEN_IDENTIFIER, "x"},
		{lexer.SYMBOL_LBRACK, "{"},
		{lexer.TOKEN_NEWLINE, "\n"},
		{lexer.KEYWORD_TRUE, "true"},
		{lexer.SYMBOL_FATARR, "=>"},
		{lexer.TOKEN_INT_LITERAL, "1"},
		{lexer.TOKEN_NEWLINE, "\n"},
		{lexer.KEYWORD_FALSE, "false"},
		{lexer.SYMBOL_FATARR, "=>"},
		{lexer.TOKEN_INT_LITERAL, "0"},
		{lexer.TOKEN_NEWLINE, "\n"},
		{lexer.SYMBOL_RBRACK, "}"},
		{lexer.TOKEN_NEWLINE, "\n"},
	}
	for i, exp := range expected {
		assertToken(t, tokens[i], exp.kind, exp.lexeme)
	}
}

func TestTokenizePipelineExpr(t *testing.T) {
	source := "x |> process |> print\n"
	tokens := tokenize(t, source)
	expected := []struct {
		kind   lexer.TokenKind
		lexeme string
	}{
		{lexer.TOKEN_IDENTIFIER, "x"},
		{lexer.SYMBOL_PIPELN, "|>"},
		{lexer.TOKEN_IDENTIFIER, "process"},
		{lexer.SYMBOL_PIPELN, "|>"},
		{lexer.TOKEN_IDENTIFIER, "print"},
		{lexer.TOKEN_NEWLINE, "\n"},
	}
	for i, exp := range expected {
		assertToken(t, tokens[i], exp.kind, exp.lexeme)
	}
}

func TestTokenizeTypeDecl(t *testing.T) {
	source := "type Option = Some(value: I32) + None\n"
	tokens := tokenize(t, source)
	expected := []struct {
		kind   lexer.TokenKind
		lexeme string
	}{
		{lexer.KEYWORD_TYPE, "type"},
		{lexer.TOKEN_IDENTIFIER, "Option"},
		{lexer.SYMBOL_EQUALS, "="},
		{lexer.TOKEN_IDENTIFIER, "Some"},
		{lexer.SYMBOL_LPAREN, "("},
		{lexer.TOKEN_IDENTIFIER, "value"},
		{lexer.SYMBOL_COLON, ":"},
		{lexer.TOKEN_IDENTIFIER, "I32"},
		{lexer.SYMBOL_RPAREN, ")"},
		{lexer.SYMBOL_PLUS, "+"},
		{lexer.TOKEN_IDENTIFIER, "None"},
		{lexer.TOKEN_NEWLINE, "\n"},
	}
	for i, exp := range expected {
		assertToken(t, tokens[i], exp.kind, exp.lexeme)
	}
}

func TestTokenizeMultipleNewlinesAndIdentifiers(t *testing.T) {
	source := "a\n\n\nb"
	tokens := tokenize(t, source)
	expected := []lexer.TokenKind{
		lexer.TOKEN_IDENTIFIER,
		lexer.TOKEN_NEWLINE,
		lexer.TOKEN_NEWLINE,
		lexer.TOKEN_NEWLINE,
		lexer.TOKEN_IDENTIFIER,
	}
	for i, kind := range expected {
		assertKind(t, tokens[i], kind)
	}
}

func TestTokenizeDotAfterNumber(t *testing.T) {
	tokens := tokenize(t, "5.5.5")
	assertToken(t, tokens[0], lexer.TOKEN_FLOAT_LITERAL, "5.5")
	assertKind(t, tokens[1], lexer.SYMBOL_DOT)
	assertKind(t, tokens[2], lexer.TOKEN_INT_LITERAL)
}

func TestTokenizeRecoversAfterError(t *testing.T) {
	tokens := tokenize(t, "? 42")
	assertKind(t, tokens[0], lexer.TOKEN_ERROR)
	assertKind(t, tokens[1], lexer.TOKEN_INT_LITERAL)
}

func TestTokenizeValidCodeWithSemicolon(t *testing.T) {
	source := "let x = 42; let y = 1\n"
	tokens := tokenize(t, source)
	assertToken(t, tokens[0], lexer.KEYWORD_LET, "let")
	assertToken(t, tokens[1], lexer.TOKEN_IDENTIFIER, "x")
	assertToken(t, tokens[2], lexer.SYMBOL_EQUALS, "=")
	assertToken(t, tokens[3], lexer.TOKEN_INT_LITERAL, "42")
	assertKind(t, tokens[4], lexer.TOKEN_ERROR)
	assertToken(t, tokens[5], lexer.KEYWORD_LET, "let")
	assertToken(t, tokens[6], lexer.TOKEN_IDENTIFIER, "y")
	assertToken(t, tokens[7], lexer.SYMBOL_EQUALS, "=")
	assertToken(t, tokens[8], lexer.TOKEN_INT_LITERAL, "1")
	assertToken(t, tokens[9], lexer.TOKEN_NEWLINE, "\n")
}

func TestTokenizeValidCodeWithQuestionMark(t *testing.T) {
	source := "let x = ? 42\n"
	tokens := tokenize(t, source)
	assertToken(t, tokens[0], lexer.KEYWORD_LET, "let")
	assertToken(t, tokens[1], lexer.TOKEN_IDENTIFIER, "x")
	assertToken(t, tokens[2], lexer.SYMBOL_EQUALS, "=")
	assertKind(t, tokens[3], lexer.TOKEN_ERROR)
	assertToken(t, tokens[4], lexer.TOKEN_INT_LITERAL, "42")
	assertToken(t, tokens[5], lexer.TOKEN_NEWLINE, "\n")
}

func TestTokenizeCommentPreservesPosition(t *testing.T) {
	source := "# comment\nabc"
	tokens := tokenize(t, source)
	assertKind(t, tokens[0], lexer.TOKEN_NEWLINE)
	assertKind(t, tokens[1], lexer.TOKEN_IDENTIFIER)
	assertPosition(t, tokens[1], 2, 1)
}

func TestTokenizeNumberThenIdentifier(t *testing.T) {
	tokens := tokenize(t, "42abc")
	assertToken(t, tokens[0], lexer.TOKEN_INT_LITERAL, "42")
	assertToken(t, tokens[1], lexer.TOKEN_IDENTIFIER, "abc")
}

func TestTokenizeConstDecl(t *testing.T) {
	tokens := tokenize(t, "const MAX: I32 = 100\n")
	expected := []struct {
		kind   lexer.TokenKind
		lexeme string
	}{
		{lexer.KEYWORD_CONST, "const"},
		{lexer.TOKEN_IDENTIFIER, "MAX"},
		{lexer.SYMBOL_COLON, ":"},
		{lexer.TOKEN_IDENTIFIER, "I32"},
		{lexer.SYMBOL_EQUALS, "="},
		{lexer.TOKEN_INT_LITERAL, "100"},
		{lexer.TOKEN_NEWLINE, "\n"},
	}
	for i, exp := range expected {
		assertToken(t, tokens[i], exp.kind, exp.lexeme)
	}
}

func TestTokenizeSingleCharacterIdentifier(t *testing.T) {
	for _, input := range []string{"a", "Z"} {
		t.Run(input, func(t *testing.T) {
			assertToken(t, tokenize(t, input)[0], lexer.TOKEN_IDENTIFIER, input)
		})
	}
}

func TestTokenizeMixedTokens(t *testing.T) {
	source := "fn main() -> I32 { 42 }\n"
	tokens := tokenize(t, source)
	expected := []struct {
		kind   lexer.TokenKind
		lexeme string
	}{
		{lexer.KEYWORD_FN, "fn"},
		{lexer.TOKEN_IDENTIFIER, "main"},
		{lexer.SYMBOL_LPAREN, "("},
		{lexer.SYMBOL_RPAREN, ")"},
		{lexer.SYMBOL_THINARR, "->"},
		{lexer.TOKEN_IDENTIFIER, "I32"},
		{lexer.SYMBOL_LBRACK, "{"},
		{lexer.TOKEN_INT_LITERAL, "42"},
		{lexer.SYMBOL_RBRACK, "}"},
		{lexer.TOKEN_NEWLINE, "\n"},
	}
	for i, exp := range expected {
		assertToken(t, tokens[i], exp.kind, exp.lexeme)
	}
}

func TestTokenizeEmptyBlock(t *testing.T) {
	source := "let x = fn() -> I32 {}\n"
	tokens := tokenize(t, source)
	expected := []struct {
		kind   lexer.TokenKind
		lexeme string
	}{
		{lexer.KEYWORD_LET, "let"},
		{lexer.TOKEN_IDENTIFIER, "x"},
		{lexer.SYMBOL_EQUALS, "="},
		{lexer.KEYWORD_FN, "fn"},
		{lexer.SYMBOL_LPAREN, "("},
		{lexer.SYMBOL_RPAREN, ")"},
		{lexer.SYMBOL_THINARR, "->"},
		{lexer.TOKEN_IDENTIFIER, "I32"},
		{lexer.SYMBOL_LBRACK, "{"},
		{lexer.SYMBOL_RBRACK, "}"},
		{lexer.TOKEN_NEWLINE, "\n"},
	}
	for i, exp := range expected {
		assertToken(t, tokens[i], exp.kind, exp.lexeme)
	}
}

func TestTokenizeOnlyEOF(t *testing.T) {
	l := lexer.New("", "empty.taco")
	tokens, err := l.Tokenize()
	if err != nil {
		t.Fatalf("Tokenize() returned error: %v", err)
	}
	assertEOF(t, tokens)
	assertFile(t, tokens[len(tokens)-1], "empty.taco")
}

func TestTokenizeEOFLineCol(t *testing.T) {
	l := lexer.New("", "test.taco")
	tokens, _ := l.Tokenize()
	assertPosition(t, tokens[len(tokens)-1], 1, 1)
}
