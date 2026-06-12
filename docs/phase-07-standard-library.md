## Phase 7 — Standard Library

### Files Created

| File | Purpose |
|------|---------|
| `stdlib/result.taco` | `Result` type definition |
| `stdlib/int.taco` | Integer arithmetic and comparison functions |
| `stdlib/bool.taco` | Boolean logic functions |

---

### `stdlib/result.taco`

```taco
// Result type — the standard way to handle fallible operations.
// In future with generics this will be Result(Ok, Err).
type Result = Ok(value: Owned(I32)) + Err(error: I32)

// Unwrap returns the owned value if Ok, otherwise exits.
fn unwrap(result: Result) -> Owned(I32) {
    match result {
        Ok(value) => value,
        Err(error) => panic(error)
    }
}

// IsOk returns true if the result is Ok.
fn is_ok(result: Result) -> Bool {
    match result {
        Ok(_) => true,
        Err(_) => false
    }
}

// IsErr returns true if the result is Err.
fn is_err(result: Result) -> Bool {
    match result {
        Ok(_) => false,
        Err(_) => true
    }
}

// Map applies a function to the Ok value if present.
fn map(result: Result, f: fn(Owned(I32)) -> Owned(I32)) -> Result {
    match result {
        Ok(value) => Ok(f(value)),
        Err(error) => Err(error)
    }
}

// AndThen chains fallible operations.
fn and_then(result: Result, f: fn(Owned(I32)) -> Result) -> Result {
    match result {
        Ok(value) => f(value),
        Err(error) => Err(error)
    }
}
```

---

### `stdlib/int.taco`

All integer types (`U8`..`U64`, `I8`..`I64`) get the same set of functions. Only `I32` is shown for brevity; the rest follow the identical pattern.

```taco
// --- I32 arithmetic ---

fn add_i32(a: I32, b: I32) -> I32 { builtin_add_i32(a, b) }
fn sub_i32(a: I32, b: I32) -> I32 { builtin_sub_i32(a, b) }
fn mul_i32(a: I32, b: I32) -> I32 { builtin_mul_i32(a, b) }
fn div_i32(a: I32, b: I32) -> I32 { builtin_div_i32(a, b) }
fn rem_i32(a: I32, b: I32) -> I32 { builtin_rem_i32(a, b) }
fn neg_i32(a: I32) -> I32         { builtin_neg_i32(a) }

// --- I32 comparison ---

fn eq_i32(a: I32, b: I32) -> Bool   { builtin_eq_i32(a, b) }
fn neq_i32(a: I32, b: I32) -> Bool  { builtin_neq_i32(a, b) }
fn lt_i32(a: I32, b: I32) -> Bool   { builtin_lt_i32(a, b) }
fn gt_i32(a: I32, b: I32) -> Bool   { builtin_gt_i32(a, b) }
fn lte_i32(a: I32, b: I32) -> Bool  { builtin_lte_i32(a, b) }
fn gte_i32(a: I32, b: I32) -> Bool  { builtin_gte_i32(a, b) }

// --- U8..U64, I8..I64 follow the same pattern ---
// add_u8, sub_u8, ... add_u64, ... add_i8, ... etc.
```

Note: `builtin_add_i32` etc. are compiler intrinsics — the code generator knows to emit the corresponding C operator (`+`, `-`, `*`, `/`, `%`, `==`, `!=`, `<`, `>`, `<=`, `>=`, `-` (unary neg)) for these special function names. They are not actual function calls at the C level.

#### Codegen mapping for builtins

| TacoLang intrinsic | C emitted |
|---|---|
| `builtin_add_i32(a, b)` | `(a) + (b)` |
| `builtin_sub_i32(a, b)` | `(a) - (b)` |
| `builtin_mul_i32(a, b)` | `(a) * (b)` |
| `builtin_div_i32(a, b)` | `(a) / (b)` |
| `builtin_rem_i32(a, b)` | `(a) % (b)` |
| `builtin_neg_i32(a)` | `-(a)` |
| `builtin_eq_i32(a, b)` | `(a) == (b)` |
| `builtin_neq_i32(a, b)` | `(a) != (b)` |
| `builtin_lt_i32(a, b)` | `(a) < (b)` |
| `builtin_gt_i32(a, b)` | `(a) > (b)` |
| `builtin_lte_i32(a, b)` | `(a) <= (b)` |
| `builtin_gte_i32(a, b)` | `(a) >= (b)` |

The same intrinsics exist for all `U8`..`U64`, `I8`..`I64`, `F32`, `F64`.

---

### `stdlib/bool.taco`

```taco
fn bool_and(a: Bool, b: Bool) -> Bool { builtin_and(a, b) }
fn bool_or(a: Bool, b: Bool) -> Bool  { builtin_or(a, b) }
fn bool_not(a: Bool) -> Bool          { builtin_not(a) }
```

#### Codegen mapping

| TacoLang intrinsic | C emitted |
|---|---|
| `builtin_and(a, b)` | `(a) && (b)` |
| `builtin_or(a, b)` | `(a) \|\| (b)` |
| `builtin_not(a)` | `!(a)` |

---

### Compiler intrinsics table

The code generator maintains a lookup table of all `builtin_*` functions. When it encounters a call to a `builtin_*` function:

```go
// internal/codegen/intrinsics.go (new file)

var IntrinsicOperators = map[string]string{
    "builtin_add_i32":  "+",
    "builtin_sub_i32":  "-",
    "builtin_mul_i32":  "*",
    "builtin_div_i32":  "/",
    "builtin_rem_i32":  "%",
    "builtin_eq_i32":   "==",
    "builtin_neq_i32":  "!=",
    "builtin_lt_i32":   "<",
    "builtin_gt_i32":   ">",
    "builtin_lte_i32":  "<=",
    "builtin_gte_i32":  ">=",
    "builtin_neg_i32":  "-",       // unary
    "builtin_and":      "&&",
    "builtin_or":       "||",
    "builtin_not":      "!",
    "builtin_deref":    "*",       // dereference an Owned(T) pointer
}

// IsIntrinsic returns true if the function name is a compiler intrinsic.
func IsIntrinsic(name string) bool

// IsUnaryIntrinsic returns true for unary operators (neg, not, deref).
func IsUnaryIntrinsic(name string) bool
```

---

### Compilation of stdlib

The standard library is compiled like any other module. `stdlib/` is treated as a module root. When a program imports from stdlib:

```
@import("std/result")  // resolves to stdlib/result.taco
```

The `module.Resolver` checks the stdlib directory as a fallback search path when a module is not found in the project.

```go
// internal/module/resolver.go addition

type Resolver struct {
    RootDir    string
    StdlibDir  string // path to stdlib directory
}

func NewResolver(rootDir, stdlibDir string) *Resolver
```
