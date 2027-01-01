# TacoLang grammar

The syntax the parser in `src/tacolang/` accepts. It follows
`examples/test.taco`; where that example and `LANGUAGE_DESIGN.md` disagree, the
example wins.

```ebnf
program     = { newline } { item { newline } } .
item        = type_decl | fn_decl | statement .

type_decl   = "type" tname [ type_params ] ( sum_body | "=" expression ) .
type_params = "(" vname { "," vname } ")" .
sum_body    = "{" { newline } { variant } "}" .
variant     = "|" tname [ "(" field { "," field } ")" ] .
field       = vname ":" type .

fn_decl     = "fn" vname "(" [ param { "," param } ] ")" [ "->" type ] block .
param       = vname ":" type .

block       = "{" { newline } { statement } "}" .
statement   = binding | assignment | expression .
binding     = "let" vname [ ":" type ] "=" expression .
assignment  = expression "=" expression .
type        = "@" tname [ "(" [ type { "," type } ] ")" ]
            | ( tname | vname ) [ "(" [ type { "," type } ] ")" ] .

expression  = binary .
binary      = unary { binary_op unary } .
unary       = ( "-" | "!" ) unary | postfix .
postfix     = primary { "." vname | "(" [ argument { "," argument } ] ")" } .
primary     = int | float | string | "True" | "False" | hole
            | vname | tname | "@" vname [ "(" [ argument { "," argument } ] ")" ]
            | "(" expression ")" | block | case .
argument    = [ vname ":" ] expression .
case        = "case" expression "{" { newline } { arm } "}" .
arm         = ( "is" pattern | "else" ) "->" expression .
pattern     = hole | int | float | "True" | "False"
            | tname [ "(" pattern { "," pattern } ")" ]
            | vname .

binary_op   = "||" | "&&" | "==" | "!=" | "<" | "<=" | ">" | ">="
            | "+" | "-" | "*" | "/" | "%" .
```

`vname` is a name starting with a lowercase letter, or with any character other
than an upper case letter: variables, parameters, fields, labels, functions and
value macros. `tname` is a name starting with an upper case letter: types and
variants. The lexer decides which, so the two are distinct tokens rather than a
single "name" the parser has to guess about.

`hole` is `_` or any name starting with `_`: `_`, `_value` and `_Type` are all
holes. An identifier can therefore not begin with an underscore.

`int` and `float` may be preceded by a minus sign when it is written directly
against the digits, as in `-1` or `-2.5`.

## Line orientation

Newlines separate things; there are no semicolons and no commas between
statements, type variants or case arms.

- A statement and a type variant end at the end of their line.
- A case arm ends at the end of its line, unless its body is a block: `{ ... }`
  carries its own newlines, so such an arm spans as many lines as its block.
- A binding must be entirely on one line, but an expression may span lines: a
  `case` or a `{ ... }` block contains its own newlines.
- Blank lines are ignored between items, statements, variants and arms.
- Parameter lists, argument lists, type argument lists and variant field lists
  must stay on one line, and a trailing comma is not allowed. Lifting this is
  issue #3.

## Statements

| Form                     | Meaning                                            |
| ------------------------ | -------------------------------------------------- |
| `let name[: Type] = value` | declares a mutable variable, shadowing is not considered |
| `target = value`         | assignment to an existing name or field            |
| `expression`             | evaluated for its value, or for its effect         |

Only a name or a field access may appear on the left of `=`. The type annotation
on a `let` may be omitted: the type checker infers it, and a variable keeps the
type it was given for the whole of its scope.

The last statement of a block, when it is a bare expression, is the block's
value and is stored as `Block.tail`. A block with no trailing expression has
`tail = None`.

## Expressions

- Calls are `callee(arguments)`. A variant with fields is called the same way,
  so `Y(a)` is a call whose callee is the name `Y`. A variant with no fields is
  written without parentheses, as `X`; writing `X()` is an error.
- Macro calls are `@name` or `@name(arguments)`. Arguments may be labelled:
  `@loop(over: arr, exec: f)`. Macros are ordinary expression nodes; their
  meaning is up to later phases.
- `_` is a placeholder that may appear as an argument: `do_sum(_, x)`. A name
  starting with `_` means the same thing. Where a hole may appear is still open;
  see issue #6.
- Operators bind as `||` < `&&` < `==` `!=` < `<` `<=` `>` `>=` < `+` `-` <
  `*` `/` `%`, are left associative, and `-` and `!` are prefix.
- A minus sign directly before a digit is part of the number, not the prefix
  operator, so subtraction must be spaced: `a - 1`, never `a -1` or `a-1`. The
  parser reports the spaced form with its own error.
- `case` is the only conditional form. Arms are tried in order and `else`
  matches anything, so `case` has no wildcard syntax of its own.

## Patterns

`is Variant1`, `is Variant2(a, b)`, `is Some(value)`, plus literal, negative
literal and `_` patterns.

An upper case name is a variant (`ConstructorPattern`); any other name binds the
matched value (`NamePattern`); a hole ignores what it matches
(`WildcardPattern`). Since `else` is the catch-all arm, a hole is only allowed
inside a constructor pattern, as in `is Variant2(a, _)`; an arm written `is _`
is rejected in favour of `else`.

## Types

Types are a name, optionally applied to type arguments, or a macro type:

```
I8              NamedType("I8", [])
Generic(I8)     NamedType("Generic", [NamedType("I8", [])])
List(a)         NamedType("List", [NamedType("a", [])])
@Owned(I8)      MacroType("Owned", [NamedType("I8", [])])
```

Inside a type, a lowercase name is how a type parameter is written; it is a
`NamedType` with no arguments, exactly like `I8`. Both cases are legal in a type
argument position, so the parser does not distinguish a type parameter from a
type name: the type checker does. Type declarations record their parameters:
`type List(a) { ... }` has `params = ["a"]`.

Types and variants share the upper case class, so `List(a)` in a type position
is the type and `List(x)` in an expression is the variant. Using one where the
other belongs is a type error, not a parse error.

Operators are accepted for now, matching the example program's `acc + value`.
Whether they are eventually replaced by macros is open; see issue #4.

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

Two mistakes get a message of their own rather than a generic one: a minus sign
written against a digit after an expression (`a -1`, which reads as `a` followed
by `-1`), and a variant written with empty parentheses (`X`, not `X()`).
