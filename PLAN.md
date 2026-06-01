# TacoLang Compiler — Implementation Plan

## Architecture Overview

The compiler is a single Go binary that reads `.taco` source files and produces `.c` files. The pipeline is:

```
Source (.taco) → Lexer → Parser → AST → Module Resolver
    → Type Checker → Borrow Checker → Code Generator → C (.c)
```

Each phase is a distinct pass over the AST. The compiler operates module-by-module but must resolve the full module graph before type-checking (since types in one module reference types in another).

---

## Directory Structure

```
tacolang/
├── cmd/
│   └── tacolang/
│       └── main.go              # CLI entry point
├── internal/
│   ├── ast/
│   │   └── ast.go               # All AST node definitions
│   ├── lexer/
│   │   ├── token.go             # Token type definitions
│   │   └── lexer.go             # Lexer: source → tokens
│   ├── parser/
│   │   └── parser.go            # Parser: tokens → AST
│   ├── module/
│   │   └── resolver.go          # Module resolution & import graph
│   ├── types/
│   │   ├── types.go             # Internal type representations
│   │   ├── context.go           # Type inference context (unification vars)
│   │   └── checker.go           # Type checker & inferencer
│   ├── borrow/
│   │   └── checker.go           # Borrow checker
│   ├── codegen/
│   │   ├── codegen.go           # C code emitter
│   │   └── c_types.go           # TacoLang → C type mapping table
│   └── diagnostic/
│       ├── diagnostic.go        # Diagnostic/error type
│       └── reporter.go          # Error formatting & reporting
├── stdlib/                       # Standard library source files (.taco)
│   └── result.taco
├── testdata/                     # Integration test fixtures
│   └── ...
├── LANGUAGE_DESIGN.md
├── PLAN.md
├── go.mod
└── README.md
```

---

## Phase 1: Foundation — Lexer & Parser

### Goal

The compiler can read a single `.taco` file, tokenize it, parse it into an AST, and print the AST for debugging.

### Deliverables

1. **Token definitions** (`internal/lexer/token.go`)
   - Token types: keywords (`const`, `let`, `fn`, `type`, `match`, `true`, `false`), symbols (`(`, `)`, `{`, `}`, `=`, `,`, `:`, `=>`, `|`, `_`, `+`, `@`), identifiers, numeric literals, float literals, comment skipping, newline-as-delimiter.

2. **Lexer** (`internal/lexer/lexer.go`)
   - Single-file lexer consuming raw source text.
   - Tracks file, line, column for error reporting.
   - Handles newlines as significant tokens (statement delimiters).
   - Skips `//` comments.
   - Returns a slice of tokens or an error.

3. **AST node definitions** (`internal/ast/ast.go`)
   - Nodes:
     - `Program` (top-level list of declarations)
     - `ConstDecl(name, type_ann, value)`
     - `LetDecl(name, type_ann, value)`
     - `FnDecl(name, params, return_type, body)`
     - `TypeDecl(name, variants)` — sum/product
     - `Param(name, type)`
     - `Variant(name, fields)` — for sum type constructors
     - `Field(name, type)` — named field in a variant/product
     - `Block(stmts)` — returns last expression
     - `Match(scrutinee, arms)`
     - `MatchArm(pattern, body)`
     - `Pattern` — `LiteralPattern`, `VariantPattern(name, subpatterns)`, `WildcardPattern`
     - `Call(callee, args)` — function call
     - `Identifier(name)`
     - `IntLiteral(value)`, `FloatLiteral(value)`, `BoolLiteral(value)`
     - `Macro(name, args)` — for `@alloc`, `@import`
     - `FieldAccess(expr, name)` — for `point.x`
     - `Assignment(target, value)` — for `x = new_val`
     - `Pipeline(expr, calls)` — `|>` operator

4. **Parser** (`internal/parser/parser.go`)
   - Recursive descent parser.
   - Newline-aware: a newline terminates most statements; `{` blocks are newline-insensitive internally.
   - Error recovery: report as many parse errors as possible per file.
   - Parses one `.taco` file into an `ast.Program`.

5. **CLI scaffold** (`cmd/tacolang/main.go`)
   - `tacolang build <file.taco>` — lex & parse, print AST for now.
   - `tacolang --help` — basic usage.

### Testing

- Unit tests for lexer: tokenize a variety of inputs, verify token streams.
- Unit tests for parser: parse valid programs, verify AST structure; parse invalid programs, verify expected errors.

---

## Phase 2: Type System

### Goal

The compiler can type-check a single file: resolve concrete types (primitives, products, sums), infer types on `const`/`let` bindings, and validate function signatures against bodies.

### Deliverables

1. **Type representations** (`internal/types/types.go`)
   - `Type` interface
   - `PrimitiveType(kind)`
   - `ProductType(variants)` — actually named tuple; note: a product type has exactly one variant with fields
   - `SumType(variants)` — multiple variants, each with fields
   - `FunctionType(params, return_type)`
   - `OwnedType(inner)`, `RefType(inner)`, `MutRefType(inner)`
   - `UnresolvedType(name)` — placeholder before resolution

2. **Type inference context** (`internal/types/context.go`)
   - Type environment mapping names to types.
   - Constraint generation for inference.
   - Unification algorithm (Hindley-Milner style, but simplified).

3. **Type checker** (`internal/types/checker.go`)
   - First pass: collect all type declarations and function signatures in the file.
   - Second pass: check every expression and declaration against the type environment.
   - For `const`/`let` with no annotation, infer the type from the value expression.
   - Validate that function bodies return the declared return type.
   - Validate match exhaustiveness (for types with finite variants).
   - Validate that `match` arms return compatible types.
   - Validate that `Ref` and `MutRef` are not used as struct fields.

### Notes

- Since there are no generics, type checking is substantially simpler than full HM.
- `Result(Ok, Err)` is just a sum type defined in `stdlib/result.taco` — the compiler doesn't need special handling for it.

---

## Phase 3: Module System

### Goal

The compiler resolves `@import` declarations, constructs a module graph, and type-checks across module boundaries.

### Deliverables

1. **Module resolver** (`internal/module/resolver.go`)
   - `@import("bar/foo")` maps to `bar/foo.taco` on disk.
   - Builds a dependency graph.
   - Detects circular imports (error).
   - Topologically sorts modules for compilation order.
   - Stores a `Module` struct per file: parsed AST, resolved types, generated C code.

2. **Cross-module type resolution**
   - When checking module A that imports module B, types exported by B must be visible to A.
   - All top-level declarations in a module are visible to importers (no visibility modifiers for now).

3. **Compilation pipeline** (`internal/compiler/pipeline.go`)
   - Orchestrate: for each module in topological order: parse → type-check → codegen.
   - Error accumulation: collect errors from all modules before reporting.

---

## Phase 4: Borrow Checker

### Goal

The compiler validates ownership and borrowing rules: `Owned` is freed at end of scope, `Ref`/`MutRef` follow the aliasing rules, and structs own their `Owned` fields.

### Deliverables

1. **Borrow checker** (`internal/borrow/checker.go`)
   - Track the _ownership_ of each variable through the program.
   - Rust-like approach but simpler — no explicit lifetimes.
   - Rules enforced:
     - `Owned(T)` cannot be used after it is moved or after its scope ends.
     - `Ref(T)` copies the reference; no ownership transfer.
     - `MutRef(T)` must be the sole reference to a value.
     - `Owned(T)` can be a struct field; `Ref(T)` and `MutRef(T)` cannot.
     - When a struct goes out of scope, its `Owned` fields are dropped.
   - Borrow checking happens on the typed AST (post-type-checking).

### Approach

- Use a simple liveness analysis: track each variable's state through the control flow graph.
- Variables start as "owned" (if `Owned` type), "borrowed", etc.
- Moves invalidate the source variable.
- For the initial implementation, accept a conservative subset (no conditional borrows, no borrows across match arms).

---

## Phase 5: Code Generation

### Goal

The compiler emits human-readable C99/C11 source code for each module.

### Deliverables

1. **Code generator** (`internal/codegen/codegen.go`)
   - Walks the typed AST and emits C code.
   - Each `Module` produces one `.c` file.
   - No headers for now (unless needed for forward declarations).

2. **Type mapping** (`internal/codegen/c_types.go`)
   - TacoLang types → C types:

     | TacoLang | C |
     |---|---|
     | `U8` | `uint8_t` |
     | `U16` | `uint16_t` |
     | `U32` | `uint32_t` |
     | `U64` | `uint64_t` |
     | `I8` | `int8_t` |
     | `I16` | `int16_t` |
     | `I32` | `int32_t` |
     | `I64` | `int64_t` |
     | `F32` | `float` |
     | `F64` | `double` |
     | `Bool` | `bool` |
     | Product type | `struct` with a tag field + fields |
     | Sum type | `struct` with a tag enum + union of variants |
     | `Owned(T)` | `T*` (heap-allocated pointer) |
     | `Ref(T)` | `const T*` |
     | `MutRef(T)` | `T*` |

3. **Sum type representation in C**

   A sum type like `type Option = Some(value: I32) + None` becomes:

   ```c
   typedef enum {
       OPTION_SOME,
       OPTION_NONE,
   } OptionTag;

   typedef struct {
       I32 value;
   } OptionSome;

   typedef struct {
       OptionTag tag;
       union {
           OptionSome some;
       } data;
   } Option;
   ```

4. **Ownership in C**

   - `Owned(I32)` → `int32_t*` — heap-allocated via `@alloc`.
   - `@alloc(x)` → `malloc` + initialize, returns pointer (wrapped in Result).
   - When an `Owned` variable goes out of scope, the code generator emits a `free()` call.
   - Structs containing `Owned` fields get a generated destructor function that frees those fields.
   - Move semantics: assignment of an `Owned` value sets the source to NULL after move.

5. **Pattern matching codegen**

   ```c
   // match option { Some(v) => ... None => ... }
   switch (option.tag) {
       case OPTION_SOME: {
           I32 v = option.data.some.value;
           // body
           break;
       }
       case OPTION_NONE: {
           // body
           break;
       }
   }
   ```

### Note on readability

- Generated C should use clear names: `module__function__variant` naming convention to avoid collisions.
- Emit comments mapping back to TacoLang source lines.

---

## Phase 6: Integration & Testing

### Goal

End-to-end compilation of valid TacoLang programs. A test harness compiles `.taco` files to `.c` and optionally verifies the output (once a C compiler is involved later).

### Deliverables

1. **Integration test fixtures** in `testdata/`
   - `hello.taco` — basic const/let/function
   - `types.taco` — product and sum types
   - `match.taco` — pattern matching
   - `ownership.taco` — Owned/Ref/MutRef usage
   - `imports/` — multi-module compilation

2. **Test runner** — `go test ./...` drives all tests.

3. **CLI polish**
   - `tacolang build <dir>` — compiles all `.taco` files in a directory.
   - `tacolang build <file>` — compiles a single file.
   - Output directory flag: `--out-dir`.

---

## Phase 7: Standard Library

### Goal

A minimal standard library written in TacoLang providing `Result` and basic arithmetic/comparison functions.

### Deliverables

1. **`stdlib/result.taco`**
   ```
   type Result = Ok(value: Owned(I32)) + Err(error: I32)
   ```
   Eventually extended to `Result(Ok, Err)` style when generics are added.

2. **`stdlib/int.taco`**
   - `add_i32(a: I32, b: I32) -> I32`
   - `sub_i32`, `mul_i32`, `div_i32`, `rem_i32`
   - `eq_i32`, `neq_i32`, `lt_i32`, `gt_i32`, `lte_i32`, `gte_i32`
   - Similarly for each integer and float type.

3. **`stdlib/bool.taco`**
   - `bool_and`, `bool_or`, `bool_not`

---

## Phase 8: Polish & Future Work

### Goals

- Better error messages with source snippets.
- FFI with C (`@extern`).
- Generics.
- Recursive types.
- Standard library wrapping C functions for real I/O.
- Invoke GCC/Clang automatically (`tacolang build --emit-bin`).
- Package manager / module registry.

---

## Implementation Order Summary

| Phase | What | Why first |
|---|---|---|
| 1 | Lexer + Parser | Foundation — everything depends on it |
| 2 | Type system | Must validate program correctness early |
| 3 | Module system | Multi-file programs, stdlib depends on this |
| 4 | Borrow checker | Most novel part of the language |
| 5 | Code generation | Produces output — tangible result |
| 6 | Integration testing | Ensure everything works together |
| 7 | Standard library | Make the language usable |
| 8 | Polish & future | Iterate |
