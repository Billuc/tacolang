# Tacolang Grammar

This file contains the complete grammar for the Tacolang language, designed for a recursive descent parser with comprehensive error handling annotations.

---

## Grammar Rules

```bnf
program     → decl* EOF
            -- On error: skip to next decl or EOF

decl        → const_decl
            | let_decl
            | fn_decl
            | type_decl
            -- On error: report, skip to NEWLINE, try next decl

const_decl  → "const" TOKEN_IDENTIFIER (":" type_expr)? "=" expr
            -- If "const" missing: not a const_decl
            -- If TOKEN_IDENTIFIER missing: report error, skip to NEWLINE
            -- If ":" missing: type is inferred (nil)
            -- If "=" missing: report error, skip to NEWLINE
            -- If type_expr missing: default to nil
            -- If expr missing: report error, skip to NEWLINE

let_decl    → "let" TOKEN_IDENTIFIER (":" type_expr)? "=" expr
            -- Same error handling as const_decl

fn_decl     → "fn" TOKEN_IDENTIFIER "(" param_list? ")" ("->" type_expr)? block
            -- If "fn" missing: not a fn_decl
            -- If TOKEN_IDENTIFIER missing: report error, skip to NEWLINE
            -- If "(" missing: report error, skip to NEWLINE
            -- If param_list malformed: recover at ")" or "{"
            -- If ")" missing: report error, skip to "->" or "{"
            -- If "->" missing: return type is nil (inferred)
            -- If type_expr missing: report error, skip to block
            -- If block missing: report error, skip to NEWLINE

type_decl   → "type" TOKEN_IDENTIFIER "=" variant ("+" variant)*
            -- If "type" missing: not a type_decl
            -- If TOKEN_IDENTIFIER missing: report error, skip to NEWLINE
            -- If "=" missing: report error, skip to NEWLINE
            -- If variant missing: report error, skip to NEWLINE
            -- If "+" missing between variants: report error, skip to NEWLINE

variant     → TOKEN_IDENTIFIER ("(" field_list? ")")?
            -- If TOKEN_IDENTIFIER missing: report error, skip to "+" or NEWLINE
            -- If "(" missing: treat as unit variant (no fields)
            -- If field_list malformed: recover at ")"

param_list  → param ("," param)*
            -- If param missing: report error, skip to "," or ")"

param       → TOKEN_IDENTIFIER ":" type_expr
            -- If TOKEN_IDENTIFIER missing: report error, skip to ":" or ","
            -- If ":" missing: report error, skip to type_expr or ","
            -- If type_expr missing: report error, skip to "," or ")"

field_list  → field ("," field)*
            -- Same error handling as param_list

field       → TOKEN_IDENTIFIER ":" type_expr
            -- Same error handling as param

type_expr   → type_expr_simple ("->" type_expr)?
            -- If type_expr_simple missing: report error, skip to "->" or delimiter
            -- If "->" missing: treat as simple type
            -- If right type_expr missing: report error, skip to delimiter

type_expr_simple → TOKEN_IDENTIFIER ("(" type_expr ")")?
            -- If TOKEN_IDENTIFIER missing: report error, skip to delimiter
            -- If "(" missing: treat as primitive type
            -- If type_expr missing: report error, skip to ")"

block       → "{" (decl NEWLINE)* (expr NEWLINE?)? "}"
            -- If "{" missing: report error, skip to next decl
            -- If decl malformed: skip to NEWLINE
            -- If expr malformed: skip to NEWLINE or "}"
            -- If "}" missing: report error, skip to next decl or EOF

expr        → pipe_expr
            -- On error: skip to NEWLINE, "}", or ","

pipe_expr   → left_expr ("|>" call_expr)*
            -- If left_expr missing: report error, skip to "|>" or delimiter
            -- If "|>" missing: continue as left_expr
            -- If call_expr missing: report error, skip to "|>" or delimiter

left_expr   → match_expr | call_expr | primary_expr
            -- Try each alternative, report error if none match

call_expr   → primary_expr ("(" expr_list? ")")? | macro_expr
            -- If primary_expr missing: report error, skip to delimiter
            -- If "(" missing: treat as primary_expr
            -- If expr_list malformed: recover at ")"
            -- If ")" missing: report error, skip to delimiter

match_expr  → "match" expr "{" (match_arm NEWLINE)* "}"
            -- If "match" missing: not a match_expr
            -- If expr missing: report error, skip to "{"
            -- If "{" missing: report error, skip to NEWLINE
            -- If match_arm malformed: skip to NEWLINE or "}"
            -- If "}" missing: report error, skip to next decl

match_arm   → pattern "=>" expr
            -- If pattern missing: report error, skip to "=>"
            -- If "=>" missing: report error, skip to expr or NEWLINE
            -- If expr missing: report error, skip to NEWLINE or "}"

primary_expr → TOKEN_INT_LITERAL
             | TOKEN_FLOAT_LITERAL
             | KEYWORD_TRUE
             | KEYWORD_FALSE
             | TOKEN_IDENTIFIER
             | field_access
            -- If none match: report error, skip to delimiter

field_access → TOKEN_IDENTIFIER ("." TOKEN_IDENTIFIER)*
            -- If TOKEN_IDENTIFIER missing: report error, skip to delimiter
            -- If "." missing: treat as single identifier
            -- If TOKEN_IDENTIFIER missing after ".": report error, skip to delimiter

macro_expr   → "@" TOKEN_IDENTIFIER ("(" expr_list? ")")?
            -- If "@" missing: not a macro_expr
            -- If TOKEN_IDENTIFIER missing: report error, skip to delimiter
            -- If "(" missing: treat as @identifier
            -- If expr_list malformed: recover at ")"

pattern     → TOKEN_IDENTIFIER ("(" pattern_list? ")")?
             | TOKEN_INT_LITERAL
             | TOKEN_FLOAT_LITERAL
             | KEYWORD_TRUE
             | KEYWORD_FALSE
             | "_"
            -- If none match: report error, skip to delimiter

pattern_list → pattern ("," pattern)*
expr_list    → expr ("," expr)*
```
