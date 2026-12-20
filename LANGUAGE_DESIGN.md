# TacoLang language specification

TacoLang is a small, strictly typed functional language inspired by Gleam and
Rust. It is intended to compile to human readable C99/C11 with no runtime.

This document describes the language as it exists on this branch: the syntax is
the syntax the front end accepts, and the semantics describe what the language
means rather than what the compiler currently enforces. `docs/grammar.md` holds
the formal grammar; this document explains it.

## Status

| Part | State |
| --- | --- |
| Lexer | Implemented, in `src/tacolang/lexer.gleam` |
| Parser, AST | Implemented, in `src/tacolang/parser.gleam`, `src/tacolang/ast.gleam` |
| Name resolution | Not started |
| Type checking | Not started |
| Borrow checking | Not started |
| C code generation | Not started |
| Standard library | Not started |

Everything below the syntax is the intended design, and is what the later
phases are meant to enforce.

## 1. Source files

- Source files use the extension `.taco`.
- Files are UTF-8. Line endings may be `\n`, `\r\n` or `\r`; they all behave
  the same.
- Only single line comments exist, from `//` to the end of the line.
- The language is parsed line by line. A newline ends a statement and a type
  variant. There are no semicolons.
  - A case arm also ends at the end of its line, unless its body is a block: a
    `{ ... }` block carries its own newlines, so an arm whose body is a block
    spans as many lines as that block.
  - A parameter list, argument list, type argument list or variant field list
    must stay on one line. Lifting this is tracked in issue #3.
  - Blank lines are ignored.

## 2. Naming conventions

| Thing | Convention | Example |
| --- | --- | --- |
| Types | PascalCase | `I32`, `Point`, `Option` |
| Type parameters | lowercase | `a` |
| Variants | PascalCase | `Some`, `Empty` |
| Variables and parameters | snake_case | `my_value` |
| Functions and macros | snake_case | `add`, `@own` |
| Modules | file path, forward slashes | `bar/foo` |

The lexer classifies every name by its first character, and the parser relies on
that classification instead of guessing from context:

- a name starting with an upper case letter is a *type name*, which means a type
  or a variant, as in `List` or `Some`;
- any other name is a *variable name*, which means a variable, parameter, field,
  label, function or value macro, as in `sum` or `@own`;
- a name starting with `_` is a hole rather than a name: `_`, `_value` and
  `_Foo` are all holes.

Both types and variants are therefore in one class, and the parser cannot tell
them apart — only the type checker can. `List(a)` in a type position is the type
`List`; `List(x)` in an expression is the variant. Using one where the other
belongs is a type error. Names are consequently not free-form: a lowercase type
name or an uppercase function name is a parse error.

## 3. Values and primitive types

| Type | Description |
| --- | --- |
| `U8` `U16` `U32` `U64` | unsigned integers |
| `I8` `I16` `I32` `I64` | signed integers |
| `F32` `F64` | floating point |
| `Bool` | `True` and `False` |
| `String` | text; literals are written `"like this"` |

Integer and float literals are written in decimal, and a minus sign directly
before a digit belongs to the literal: `-1` is a single integer literal, not the
negation operator applied to `1`. That makes `-128` representable for `I8`,
where negation could not express it because `128` does not fit, and it lets a
pattern match a negative number directly.

The price is that `a -1`, and equally `a-1`, is `a` followed by `-1`, so a
subtraction must be spaced as `a - 1`. The parser reports that with its own
error rather than a generic one.

String literals support the escapes `\n`, `\t`, `\r`, `\0`, `\\` and `\"`.

`True` and `False` are keywords and produce `Bool` values. Whether they should
instead be variants of a `Bool` type declared in a prelude is open; see issue
#5.

## 4. Types

A type is either a name, optionally applied to type arguments, or a macro type:

```
I8                  a primitive
MyType              a declared type
List(a)             a declared type with arguments
@Owned(I8)          the owned pointer type
@MutRef(I32)        the mutable borrow type
```

A type parameter is written as a lowercase name and is therefore a variable name
to the lexer; inside a type it is what a lowercase name means. Telling a type
parameter from a misspelt type name belongs to the type checker.

### 4.1 Sum types

```
type MyType {
    | Variant1
    | Variant2(a: I8, b: U32)
    | Variant3(a: String, c: I64)
}
```

Each variant is introduced by `|` and may carry named fields. Variants may refer
to the type being declared, which is how lists are written:

```
type List(a) {
    | Empty
    | List(value: a, next: Option(@Owned(List(a))))
}
```

A type may only refer to itself through an owning pointer. `next` is a box that
may be empty, so the list is finite and a tail is freed together with the value
that owns it.

### 4.2 Type parameters

A type may declare parameters:

```
type Generic(a) {
    | X
    | Y(value: a)
}
```

### 4.3 Type aliases

`=` introduces an alias, whose right hand side is an expression, so a type may
be given an implementation in terms of an intrinsic:

```
type Array(a) = @defarray(10, a)
```

## 5. Declarations

A file is a sequence of items: type declarations, function declarations and
statements. Top level statements are allowed and run in source order; there is
no `main` function.

### 5.1 Functions

```
fn do_sum(acc: @MutRef(I8), value: I8) -> Bool {
    acc = acc + value
    True
}
```

Parameter types are mandatory. The return type written after `->` is
conventionally present; the parser accepts its absence and leaves the checking
to a later phase. The body is a block, and a block's value is its final
expression.

### 5.2 Bindings and assignment

`let` introduces a name, optionally with its type:

```
let result: @Owned(I8) = @own(0)
let count = 0
```

The annotation may be omitted; the type checker infers it in most cases, and a
name keeps the type it was given for the whole of its scope.

`let` declares a mutable variable. An assignment stores into something that
already exists — a name in scope or a field:

```
acc = acc + value
```

Assigning to a variable of type `@Owned(T)` or `@MutRef(T)` writes through the
pointer and mutates the stored `T`; it never re-seats the pointer. A variable of
type `@Ref(T)` is a read-only view and cannot be assigned to at all. There is no
`const`: a variable is mutable, and immutability comes from borrowing instead.
Shadowing is not allowed, so a name means one thing for its whole scope.

## 6. Expressions

- **Names** refer to a parameter, a binding, or a variant used as a value. An
  upper case name in an expression is a variant; any other name is a variable.
- **Calls** are `callee(arguments)`; variants with fields are called the same
  way, so `Y(a)` constructs `Y`, while a variant with no fields is written `X`
  without parentheses. Arguments may be positional or labelled with
  `name: value`.
- **Macro calls** are `@name` or `@name(arguments)`, and their arguments may be
  labelled: `@loop(over: arr, exec: do_sum(_, @mutref(result)))`. A macro name is
  a variable name, so it is written in snake_case after the `@`.
- **Holes**: `_` stands for a value supplied later, as in
  `do_sum(_, @mutref(result))` inside a macro argument, and `_`-prefixed names
  are holes too. How far a hole may travel is still open; see issue #6.
- **Field access** uses `.`, as in `point.x`.
- **Blocks** `{ ... }` are expressions whose value is their final expression.
- **Case** is the only conditional form; see below.
- **Operators** are infix, listed here from loosest to tightest binding:

  | Operators | Meaning |
  | --- | --- |
  | `\|\|` | logical or |
  | `&&` | logical and |
  | `==` `!=` | equality |
  | `<` `<=` `>` `>=` | ordering |
  | `+` `-` | addition, subtraction |
  | `*` `/` `%` | multiplication, division, remainder |

  They are left associative. `-` and `!` are prefix operators, and a minus sign
  directly before a digit is part of the number instead.

### 6.1 Case expressions

```
case value {
    is Variant1 -> { X }
    is Variant2(a, b) -> { Y(a) }
    else -> { X }
}
```

Arms are tried in order. `is` introduces a pattern; `else` matches anything and
takes no pattern. `->` separates the pattern from the arm's body. Arms are ended
by a newline, unless the body is a block, which carries its own newlines.

## 7. Patterns

```
is Variant1             matches one variant
is Variant2(a, b)       matches fields, binding a and b
is Some(value)          the same, with one field
is 0                    an integer
is -1                   a negative integer
is True                 a boolean
is Variant2(a, _)       ignores a field
```

An upper case name is a variant, any other name binds the matched value, and `_`
ignores whatever it matches. `else` is the catch-all arm and `is _` is rejected
with an error of its own, so a hole only appears inside a constructor pattern,
for a field the arm does not care about.

A variant with no fields is written without parentheses: `X`, not `X()`.

Matching must be exhaustive once the type checker lands, which is why `case`
needs an `else` arm when no set of variants covers every case.

## 8. Memory model

Three types govern ownership and borrowing:

| Type | Freed when it leaves scope | Usable as a field |
| --- | --- | --- |
| `@Owned(T)` | yes | yes |
| `@Ref(T)` | no, it is a borrow | no |
| `@MutRef(T)` | no, it is a borrow | no |

- An `@Owned(T)` value is freed when it goes out of scope, and a type that
  holds one frees it too.
- Multiple `@Ref(T)` may exist at once.
- At most one `@MutRef(T)` may exist at a time, and no `@Ref(T)` may exist
  alongside it.
- Borrows are never freed by the borrower; they are temporary views of memory
  someone else owns.
- `@Ref(T)` and `@MutRef(T)` may not be stored in a type.

### 8.1 Assignment semantics

A variable of an owning or a borrow type is a place with a *store type*: for
`@Owned(T)` and `@MutRef(T)` the store type is `T`, and reading the variable
reads that `T` back. Assignment stores a value of the store type and never the
pointer, which is why a pointer cannot be re-seated.

Three consequences are open:

- assigning to a place whose store type owns memory has to drop the value it
  replaces, which needs destructors in code generation (issue #7);
- because a pointer cannot be re-seated and shadowing is disallowed, no syntax
  moves a value out of an owning place (issue #8);
- nesting a pointer inside a borrow, as in `@MutRef(@Owned(T))`, needs a rule for
  what assignment means (issue #9).

The borrow checker that enforces all of this is a later phase. Nothing in the
current front end checks these rules.

## 9. Intrinsics

Macros beginning with `@` are handled by the compiler rather than by user code.
The ones the example program uses, and their purpose:

| Macro | Purpose |
| --- | --- |
| `@own(value)` | produce an owned value, as in `let result: @Owned(I8) = @own(0)` |
| `@mutref(value)` | take a mutable borrow of a value |
| `@defarray(size, type)` | the type of a fixed size array |
| `@loop(over: array, exec: function)` | run a function over an array |
| `@import(path)` | bring another module's contents into scope |

The set is open, and their exact semantics are defined by the phases that
implement them.

## 10. Modules and compilation model

- Modules are files: `bar/foo.taco` is the module `bar/foo`.
- The compiler is intended to emit one human readable `.c` file per module,
  targeting C99, or C11 if C99 cannot express something.
- The compiler does not invoke a C compiler; it writes C source and stops.

Neither is implemented yet.

## 11. Not yet decided

These are known gaps rather than deliberate omissions:

- the type checking rules, including what may be inferred and where annotations
  are required
- exhaustiveness of `case` arms, and the separate check for arms that can never
  match because an earlier arm already covers them, such as any arm written
  after `else` or a second arm for the same variant
- whether `Bool`, `True` and `False` stay keywords or become a sum type declared
  in a prelude (issue #5)
- whether macros remain part of the language, and how they stay discoverable
  (issue #4)
- pipelines (`|>`) were part of an earlier design and are **not** implemented;
  the parser rejects them
- the standard library, error propagation and I/O
- the ABI of the intrinsics in section 9

## 12. Reading the code

| File | Contents |
| --- | --- |
| `src/tacolang.gleam` | `parse(source)`: lexing plus parsing |
| `src/tacolang/token.gleam` | token kinds and source locations |
| `src/tacolang/lexer.gleam` | source text to tokens |
| `src/tacolang/ast.gleam` | the AST types |
| `src/tacolang/parser.gleam` | recursive descent parser |
| `src/tacolang/diagnostic.gleam` | diagnostics and their rendering |
| `src/tacolang/format.gleam` | AST to indented tree |
| `src/tacolang/cli.gleam` | command line front end |
| `docs/grammar.md` | the formal grammar |
| `examples/test.taco` | a program using every construct above |
