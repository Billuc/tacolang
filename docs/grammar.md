# TacoLang grammar

The syntax the parser in `src/tacolang/` accepts. It follows
`examples/test.taco`; where that example and `LANGUAGE_DESIGN.md` disagree, the
example wins.

```ebnf
program     = { newline } { item { newline } } .
item        = type_decl | fn_decl | statement .

type_decl   = "type" name [ type_params ] ( sum_body | "=" expression ) .
type_params = "(" name { "," name } ")" .
sum_body    = "{" { newline } { variant } "}" .
variant     = "|" name [ "(" field { "," field } ")" ] .
field       = name ":" type .

fn_decl     = "fn" name "(" [ param { "," param } ] ")" [ "->" type ] block .
param       = name ":" type .

block       = "{" { newline } { statement } "}" .
statement   = binding | assignment | expression .
binding     = name ":" type "=" expression .
assignment  = expression "=" expression .
type        = "@" name [ "(" [ type { "," type } ] ")" ]
            | name [ "(" [ type { "," type } ] ")" ] .

expression  = binary .
binary      = unary { binary_op unary } .
unary       = ( "-" | "!" ) unary | postfix .
postfix     = primary { "." name | "(" [ argument { "," argument } ] ")" } .
primary     = int | float | string | "True" | "False" | "_"
            | "(" expression ")" | block | case | call .
argument    = [ name ":" ] expression .
case        = "case" expression "{" { newline } { arm } "}" .
arm         = ( "is" pattern | "else" ) "->" expression .
pattern     = "_" | int | float | "True" | "False"
            | name [ "(" pattern { "," pattern } ")" ] .

binary_op   = "||" | "&&" | "==" | "!=" | "<" | "<=" | ">" | ">="
            | "+" | "-" | "*" | "/" | "%" .
```

## Line orientation

Newlines separate things; there are no semicolons and no commas between
statements, type variants or case arms.

- A statement, a type variant and a case arm end at the end of their line.
- A binding must be entirely on one line, but an expression may span lines:
  a `case` or a `{ ... }` block contains its own newlines.
- Blank lines are ignored between items, statements, variants and arms.
- Parameter lists, argument lists, type argument lists and variant field lists
  must stay on one line, and a trailing comma is not allowed.

## Statements

| Form                     | Meaning                                            |
| ------------------------ | -------------------------------------------------- |
| `name: Type = value`     | declares a binding, shadowing is not considered    |
| `target = value`         | assignment to an existing name or field            |
| `expression`             | evaluated for its value, or for its effect         |

Only a name or a field access may appear on the left of `=`. A binding needs a
type annotation: there is no way to declare a name without one.

The last statement of a block, when it is a bare expression, is the block's
value and is stored as `Block.tail`. A block with no trailing expression has
`tail = None`.

## Expressions

- Calls are `callee(arguments)`; a variant constructor is called the same way,
  so `Y(a)` is a call whose callee is the name `Y`.
- Macro calls are `@name` or `@name(arguments)`. Arguments may be labelled:
  `@loop(over: arr, exec: f)`. Macros are ordinary expression nodes; their
  meaning is up to later phases.
- `_` is a placeholder that may appear as an argument: `do_sum(_, x)`.
- Operators bind as `||` < `&&` < `==` `!=` < `<` `<=` `>` `>=` < `+` `-` <
  `*` `/` `%`, are left associative, and `-` and `!` are prefix.
- `case` is the only conditional form. Arms are tried in order and `else`
  matches anything, so `case` has no wildcard syntax of its own.

## Patterns

`is Variant1`, `is Variant2(a, b)`, `is Some(value)`, plus literal and `_`
patterns.

A pattern name that starts with an uppercase letter is a variant constructor
(`ConstructorPattern`); any other name binds the matched value
(`NamePattern`). This mirrors the naming convention of the language.

## Types

Types are a name, optionally applied to type arguments, or a macro type:

```
I8              NamedType("I8", [])
Generic(I8)     NamedType("Generic", [NamedType("I8", [])])
List(a)         NamedType("List", [NamedType("a", [])])
@Owned(I8)      MacroType("Owned", [NamedType("I8", [])])
```

A lowercase name is how a type parameter is written; it is a `NamedType` with
no arguments, exactly like `I8`. Distinguishing them is left to the type
checker. Type declarations record their parameters: `type List(a) { ... }` has
`params = ["a"]`.

Comparison, logical and arithmetic operators do not appear in
`LANGUAGE_DESIGN.md`, which states that all operations are function calls. The
example file uses `acc + value`, so the parser accepts the operator set above.

## Comments

`//` to the end of the line. Nothing else.

## File endings

`\n`, `\r\n` and `\r` all produce a single newline token, so files written on
any platform parse identically.

## Errors

The lexer reports bad characters, unknown escapes and unterminated strings, and
carries on. The parser reports an unexpected token with the location of that
token, then skips to the end of the line, skipping any brace group opened on it,
so that later items still parse. A declaration that never closes is dropped and
reported; the rest of the file is unaffected.
