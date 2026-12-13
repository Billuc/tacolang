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
- The language is parsed line by line. A newline ends a statement, a type
  variant and a case arm. There are no semicolons.
  - A parameter list, argument list, type argument list or variant field list
    must stay on one line.
  - A `case` expression and a `{ ... }` block contain their own newlines, so
    they may span lines.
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

Case matters to the parser in one place: a pattern name starting with an
upper case letter is a variant constructor, any other name binds a value.

## 3. Values and primitive types

| Type | Description |
| --- | --- |
| `U8` `U16` `U32` `U64` | unsigned integers |
| `I8` `I16` `I32` `I64` | signed integers |
| `F32` `F64` | floating point |
| `Bool` | `True` and `False` |
| `String` | text; literals are written `"like this"` |

Integer and float literals are written in decimal. A leading `-` is the prefix
negation operator, not part of the literal, so `-1` is an application of `-` to
`1`. String literals support the escapes `\n`, `\t`, `\r`, `\0`, `\\` and `\"`.

`True` and `False` are keywords and produce `Bool` values.

## 4. Types

A type is either a name, optionally applied to type arguments, or a macro type:

```
I8                  a primitive
MyType              a declared type
List(a)             a declared type with arguments
@Owned(I8)          the owned pointer type
@MutRef(I32)        the mutable borrow type
```

A type parameter is written as a lowercase name and looks exactly like a type
name to the parser; telling them apart belongs to the type checker.

### 4.1 Sum types

```
type MyType {
    | Variant1
    | Variant2(a: I8, b: U32)
    | Variant3(a: String, c: I64)
}
```

Each variant is introduced by `|` and may carry named fields. Variants may
refer to the type being declared, which is how lists are written:

```
type List(a) {
    | Empty
    | List(value: a, next: List(a))
}
```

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

A binding names a value and gives its type:

```
result: @Owned(I8) = @own(0)
```

An assignment stores into something that already exists — a name in scope or a
field:

```
acc = acc + value
```

There is no `let` or `const` keyword: the presence of the type annotation is
what distinguishes a new binding from an assignment. A binding always needs its
annotation. Shadowing is not allowed.

## 6. Expressions

- **Names** refer to a parameter, a binding, or a variant used as a value.
- **Calls** are `callee(arguments)`; constructors are called the same way, so
  `Y(a)` constructs `Y`. Arguments may be positional or labelled with
  `name: value`.
- **Macro calls** are `@name` or `@name(arguments)`, and their arguments may be
  labelled: `@loop(over: arr, exec: do_sum(_, @mutref(result)))`.
- **Holes**: `_` may be written as an argument to stand for a value supplied
  later, as in `do_sum(_, result)`.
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

  They are left associative. `-` and `!` are prefix operators.

### 6.1 Case expressions

```
case value {
    is Variant1 -> { X }
    is Variant2(a, b) -> { Y(a) }
    else -> { X }
}
```

Arms are tried in order. `is` introduces a pattern; `else` matches anything and
takes no pattern. `->` separates the pattern from the arm's body. Arms are
ended by a newline, not a comma.

## 7. Patterns

```
is Variant1             matches one variant
is Variant2(a, b)       matches fields, binding a and b
is Some(value)          the same, with one field
is 0                    an integer
is True                 a boolean
is _                    anything, binding nothing
```

A pattern that starts with an upper case letter names a variant; any other name
binds the matched value. Matching must be exhaustive once the type checker
lands, which is why `case` needs an `else` arm when no set of variants covers
every case.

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

The borrow checker that enforces this is a later phase. Nothing in the current
front end checks these rules.

## 9. Intrinsics

Macros beginning with `@` are handled by the compiler rather than by user code.
The ones the example program uses, and their purpose:

| Macro | Purpose |
| --- | --- |
| `@own(value)` | produce an owned value, as in `result: @Owned(I8) = @own(0)` |
| `@mutref(value)` | take a mutable borrow of a value |
| `@defarray(size, type)` | the type of a fixed size array |
| `@loop(over: array, exec: function)` | run a function over an array |
| `@import(path)` | bring another module's contents into scope |
| `@alloc(value)` | heap allocate a value |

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

- the type checking rules, including what may be inferred and where
  annotations are required
- exhaustiveness and reachability of `case` arms
- how `True` and `False` are represented without a built-in `Bool`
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
