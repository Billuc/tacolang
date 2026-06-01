# TacoLang Language Design

TacoLang is a functional programming language inspired by Gleam and Rust. It compiles to human-readable C99/C11 and has no runtime. The compiler is written in Go.

---

## 1. Naming Conventions

| Thing | Convention | Example |
|---|---|---|
| Types | PascalCase | `I32`, `Point`, `Option` |
| Variables | snake_case | `my_variable` |
| Functions | snake_case | `add`, `map` |
| Modules | File-based, forward-slash path | `bar/foo` |
| Source files | `.taco` extension | `foo.taco` |

---

## 2. Primitive Types

| Type | Description |
|---|---|
| `U8` | Unsigned 8-bit integer |
| `U16` | Unsigned 16-bit integer |
| `U32` | Unsigned 32-bit integer |
| `U64` | Unsigned 64-bit integer |
| `I8` | Signed 8-bit integer |
| `I16` | Signed 16-bit integer |
| `I32` | Signed 32-bit integer |
| `I64` | Signed 64-bit integer |
| `F32` | 32-bit floating point |
| `F64` | 64-bit floating point |
| `Bool` | Boolean (`true`, `false`) |

There is no string type.

---

## 3. Type System

- Strictly typed with type inference.
- No generics.
- No recursive types.
- Type annotations are not required on `const` and `let` declarations; if absent, the type is inferred.
- Function parameter types and return types are **mandatory** and checked against the function body.

### 3.1 Product Types (Named Tuples)

```
type Point = Point(x: I32, y: I32)
```

- Positional fields with labels.
- Accessed by field name, not position.

### 3.2 Sum Types (Tagged Unions)

```
type Option = Some(value: I32) + None
```

- Variants are separated by `+`.
- Each variant can hold zero or more named fields.

---

## 4. Variables and Mutability

```
const x: I32 = 42  // immutable, type annotation optional
const y = 42        // immutable, inferred type

let z: I32 = 10     // mutable, type annotation optional
let w = 10          // mutable, inferred type
```

- `const` declares an immutable binding.
- `let` declares a mutable binding.
- Shadowing is **not** allowed. A name may not be re-bound in the same scope.
- `let` is used for mutation via assignment (`x = new_value`).

---

## 5. Functions

```
fn add(x: I32, y: I32) -> I32 {
    add_int(x, y)
}
```

- Parameter types and return type are mandatory.
- The body is a block expression; the last expression is the return value.
- There are no statements — blocks return values (like Rust).
- There are no built-in operators. All operations are performed via function calls:

```
let sum = add(x, y)       // not x + y
let eq = equal(a, b)      // not a == b
let and = bool_and(p, q)  // not p && q
```

---

## 6. Memory Model

Three pointer/reference types govern ownership and borrowing:

| Type | Freed on scope exit | Usable as struct field |
|---|---|---|
| `Owned(T)` | Yes | Yes |
| `Ref(T)` | No (borrow) | No |
| `MutRef(T)` | No (mutable borrow) | No |

### 6.1 Ownership Rules

- `Owned(T)` values are freed (dropped) when they go out of scope.
- If a struct contains an `Owned(T)` field, the struct owns that value and frees it when the struct goes out of scope.
- `Owned(T)` can be used as a field in a product or sum type.

### 6.2 Borrowing Rules

- Multiple `Ref(T)` to the same value may exist simultaneously.
- Exactly one `MutRef(T)` may exist at a time, and no other `Ref(T)` may exist concurrently.
- `Ref(T)` and `MutRef(T)` are **never** freed by the borrower. They are temporary views into memory owned by someone else.
- `Ref(T)` and `MutRef(T)` cannot be used as struct fields.

### 6.3 Allocation

Heap allocation is performed via the built-in `@alloc` macro:

```
let result = @alloc(42)    // returns Result(Owned(I32))
```

`@alloc` is a compiler intrinsic.

---

## 7. Pattern Matching

Pattern matching is the primary control flow construct. There is no `if` expression.

```
match value {
    0 => result_zero(),
    1 => result_one(),
    _ => other()
}
```

```
match option {
    Some(value) => handle_some(value),
    None => handle_none()
}
```

- Matches must be **exhaustive** — all possible values must be covered.
- A wildcard pattern `_` matches anything.
- Patterns can match on literals and on sum type variants.
- Arrows use `=>` (fat arrow, not thin arrow).
- Pattern matching is an expression and returns a value.

---

## 8. Modules

### 8.1 Module Identity

Modules are file-based. A file located at `bar/foo.taco` is identified as module `bar/foo`.

### 8.2 Imports

Imports use the `@import` macro:

```
let foo = @import("bar/foo");
```

`@import` is a compiler intrinsic.

### 8.3 Compilation Model

- The compiler emits one `.c` file per module.
- The compiler does **not** invoke GCC/Clang; it produces C source files and stops.
- Generated C code targets C99 or C11 if C99 is impossible.
- Generated C code must be human-readable.

---

## 9. Execution Model

- There is no `main` function.
- Top-level statements in a file are executed in order when the program runs.

---

## 10. Semantics

### 10.1 Expressions and Statements

- A block `{ ... }` is an expression. Its value is the value of the last expression inside it.
- Newlines delimit statements. Semicolons are **not** used as statement terminators.

### 10.2 Comments

Only single-line comments are supported:

```
// this is a comment
```

### 10.3 Shadowing

Variable shadowing is **not** allowed. A name may not be re-declared in the same scope.

### 10.4 Function Pipelines

Function pipelines are supported via the `|>` operator (or equivalent syntax), enabling chained calls:

```
result = transform(input) |> process |> finalize
```

---

## 11. Standard Library

- The standard library is written in TacoLang itself.
- Types like `Result(Ok, Err)` are defined in the standard library, not built into the language.
- There is no special operator for error propagation (no `?` operator). Utility functions such as `unwrap`, `map`, and `and_then` provide the same functionality.
- I/O and other platform features will be provided by the standard library wrapping C functions at a future date.

---

## 12. Macros (Compiler Intrinsics)

Macros are built-in functions prefixed with `@` that are handled directly by the compiler:

| Macro | Purpose |
|---|---|
| `@alloc(value)` | Heap-allocate a value, returns `Result(Owned(T))` |
| `@import(path)` | Import a module |

Additional macros may be added as the compiler evolves.

---

## 13. Evolution

- Generics are a candidate for future addition.
- Recursive types may be added once indirection through `Owned(T)` is well-supported.
- FFI with C will be tackled later.
- Operators may be added in the future; for now they are functions.
