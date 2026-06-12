## Phase 5 — Code Generation

### Files Created

| File | Purpose |
|------|---------|
| `internal/codegen/codegen.go` | C code emitter |
| `internal/codegen/c_types.go` | TacoLang → C type mapping |

---

### `internal/codegen/c_types.go`

```go
package codegen

// CType maps a TacoLang type name to its C representation.
type CType struct {
    CName    string   // e.g. "int32_t", "Point"
    Header   string   // required C header, e.g. "<stdint.h>", "<stdbool.h>"
    IsStruct bool     // true for struct types
}

// TypeMap defines the mapping from TacoLang primitive type names to C types.
var TypeMap = map[string]CType{
    "U8":   {CName: "uint8_t",   Header: "<stdint.h>"},
    "U16":  {CName: "uint16_t",  Header: "<stdint.h>"},
    "U32":  {CName: "uint32_t",  Header: "<stdint.h>"},
    "U64":  {CName: "uint64_t",  Header: "<stdint.h>"},
    "I8":   {CName: "int8_t",    Header: "<stdint.h>"},
    "I16":  {CName: "int16_t",   Header: "<stdint.h>"},
    "I32":  {CName: "int32_t",   Header: "<stdint.h>"},
    "I64":  {CName: "int64_t",   Header: "<stdint.h>"},
    "F32":  {CName: "float",     Header: ""},
    "F64":  {CName: "double",    Header: ""},
    "Bool": {CName: "bool",      Header: "<stdbool.h>"},
}
```

#### Helper functions

```go
// ResolveCType maps a types.Type to a CType string and required headers.
func ResolveCType(t types.Type) (string, []string)

// MangledName creates a unique C identifier for a TacoLang name.
// Pattern: module__name (double underscore separator).
func MangledName(module, name string) string

// MangledVariant creates a unique C identifier for a variant tag.
// Pattern: MODULE__VARIANT (uppercase, double underscore).
func MangledVariant(module, variant string) string

// RequiredHeaders returns the set of all C headers needed for a module.
func RequiredHeaders(module *module.Module) []string
```

---

### `internal/codegen/codegen.go`

```go
package codegen

import (
    "bytes"
    "tacolang/internal/ast"
    "tacolang/internal/module"
    "tacolang/internal/types"
)

type Generator struct {
    module     *module.Module
    ctx        *types.Context
    out        bytes.Buffer
    indent     int
    headers    map[string]bool // set of required headers
}

func NewGenerator(mod *module.Module, ctx *types.Context) *Generator

// Generate produces C source code for a module and stores it in mod.CSource.
func (g *Generator) Generate() error
```

#### Internal methods

```go
// --- Output helpers ---

func (g *Generator) linef(format string, args ...interface{})
func (g *Generator) indentf(format string, args ...interface{})
func (g *Generator) emit(s string)
func (g *Generator) pushIndent()
func (g *Generator) popIndent()

// --- Top-level ---

func (g *Generator) emitPreamble()     // #include headers, #define tags
func (g *Generator) emitTypeDecl(td *ast.TypeDecl)
func (g *Generator) emitConstDecl(cd *ast.ConstDecl)
func (g *Generator) emitLetDecl(ld *ast.LetDecl)
func (g *Generator) emitFnDecl(fd *ast.FnDecl)

// --- Types in C ---

func (g *Generator) emitSumType(name string, variants []ast.Variant)
func (g *Generator) emitProductType(name string, variants []ast.Variant)
func (g *Generator) emitTagEnum(name string, variants []ast.Variant)
func (g *Generator) emitVariantStructs(name string, variants []ast.Variant)
func (g *Generator) emitSumTypeStruct(name string, variants []ast.Variant)
func (g *Generator) emitDestructor(name string, variants []ast.Variant)

// --- Expressions ---

func (g *Generator) emitExpr(expr ast.Expr)
func (g *Generator) emitBlock(block *ast.Block)
func (g *Generator) emitMatch(m *ast.Match)
func (g *Generator) emitCall(call *ast.Call)
func (g *Generator) emitIdentifier(ident *ast.Identifier)
func (g *Generator) emitIntLiteral(lit *ast.IntLiteral)
func (g *Generator) emitFloatLiteral(lit *ast.FloatLiteral)
func (g *Generator) emitBoolLiteral(lit *ast.BoolLiteral)
func (g *Generator) emitFieldAccess(fa *ast.FieldAccess)
func (g *Generator) emitAssignment(assign *ast.Assignment)
func (g *Generator) emitPipeline(p *ast.Pipeline)
func (g *Generator) emitMacro(m *ast.Macro)

// --- Patterns ---

func (g *Generator) emitMatchPreamble(scrutinee ast.Expr)
func (g *Generator) emitSwitchCase(arm ast.MatchArm, tagValues map[string]int)
```

---

### C type representation

#### Sum type: `type Option = Some(value: I32) + None`

```c
#include <stdint.h>
#include <stdbool.h>

typedef enum {
    OPTION_SOME,
    OPTION_NONE,
} OptionTag;

typedef struct {
    int32_t value;
} OptionSome;

typedef struct {
    OptionTag tag;
    union {
        OptionSome some;
    } data;
} Option;

void option_destructor(Option* val) {
    // No owned fields, so nothing to free
}
```

#### Product type: `type Point = Point(x: I32, y: I32)`

```c
typedef struct {
    int32_t x;
    int32_t y;
} Point;
```

*(No tag needed — product types have exactly one variant.)*

#### Owned types

```c
// Owned(I32) → int32_t*
// @alloc(42) →
typedef struct {
    int32_t tag; // OK = 0, ERROR = 1
    union {
        int32_t* ok;
        int32_t error;   // dummy — Result(Owned(I32), I32)
    } data;
} Result;

Result result = {
    .tag = 0,
    .data.ok = malloc(sizeof(int32_t))
};
*result.data.ok = 42;
```

#### Function: `fn add(x: I32, y: I32) -> I32`

```c
int32_t add(int32_t x, int32_t y) {
    return add_int(x, y);
}
```

---

### Pipeline codegen

`transform(input) |> process |> finalize` generates:

```c
finalize(process(transform(input)));
```

The result of each call is threaded as the **first argument** of the next call.

---

### Pattern matching codegen

```c
// match option { Some(v) => body_some(v), None => body_none() }
switch (option.tag) {
    case OPTION_SOME: {
        int32_t v = option.data.some.value;
        // body_some(v)
        break;
    }
    case OPTION_NONE: {
        // body_none()
        break;
    }
}
```

---

### Ownership in C

#### Allocation

`@alloc(x)` expands to:

```c
{
    // malloc + initialization
    T* ptr = malloc(sizeof(T));
    *ptr = x;
    // Wrapped in Result(Owned(T))
    Result result;
    result.tag = 0;  // OK
    result.data.ok = ptr;
}
```

#### Free on scope exit

When an `Owned(T)` variable goes out of scope:

```c
// Before exiting block:
free(ptr);
ptr = NULL;
```

#### Move semantics

```c
let y = x;  // x is Owned(I32)
// Generates:
int32_t* y = x;
x = NULL;  // invalidate source after move
```

#### Struct destructor

Generated for each sum/product type containing `Owned` fields:

```c
void type_name_destructor(TypeName* val) {
    switch (val->tag) {
        case VARIANT_WITH_OWNED:
            free(val->data.variant.owned_field);
            break;
        // ...
    }
}
```

---

### Output file structure

Each `.c` file has this structure:

```c
// Generated by TacoLang compiler from module path
#include <stdint.h>
#include <stdbool.h>
#include <stdlib.h>

// Forward declarations
int32_t add(int32_t x, int32_t y);
// ...

// Tag enums
typedef enum { ... } OptionTag;

// Struct definitions
typedef struct { ... } OptionSome;
typedef struct { ... } Option;

// Destructors
void option_destructor(Option* val);

// Function implementations
int32_t add(int32_t x, int32_t y) {
    return add_int(x, y);
}
```

---

### Naming convention

| TacoLang | C |
|----------|---|
| module `bar/foo` | `bar__foo` in comments only |
| function `add` | `add` |
| type `Option` | `Option` |
| variant `Some` | `OptionSome` struct, `OPTION_SOME` enum tag |
| field `value` | `value` |
| destructor for `Option` | `option_destructor` |
| function `foo` in module `bar/baz` | `bar__baz__foo` (when disambiguation needed) |
