## Phase 2 — Type System

### Files Created

| File | Purpose |
|------|---------|
| `internal/types/types.go` | Type representations |
| `internal/types/context.go` | Type inference context & unification |
| `internal/types/checker.go` | Type checker |

---

### `internal/types/types.go`

```go
package types

// Type is implemented by every internal type representation.
type Type interface {
    String() string
}

type TypeKind int

const (
    KIND_PRIMITIVE TypeKind = iota
    KIND_PRODUCT
    KIND_SUM
    KIND_FUNCTION
    KIND_OWNED
    KIND_REF
    KIND_MUT_REF
    KIND_UNRESOLVED
    KIND_TYPE_VARIABLE // for inference
)

// --- Primitives ---

type PrimitiveType struct {
    Kind TypeKind
    Name string // "U8".."U64", "I8".."I64", "F32", "F64", "Bool"
}

func (p *PrimitiveType) String() string

// --- Product types (named tuples) ---

type FieldType struct {
    Name string
    Type Type
}

type VariantType struct {
    Name   string
    Fields []FieldType
}

type ProductType struct {
    Name     string
    Variants []VariantType // exactly one variant
}

func (p *ProductType) String() string

// --- Sum types ---

type SumType struct {
    Name     string
    Variants []VariantType
}

func (s *SumType) String() string

// --- Function types ---

type FunctionType struct {
    ParamTypes []Type
    ReturnType Type
}

func (f *FunctionType) String() string

// --- Pointer-like types ---

type OwnedType struct {
    Inner Type
}

type RefType struct {
    Inner Type
}

type MutRefType struct {
    Inner Type
}

// --- Placeholders ---

type UnresolvedType struct {
    Name string
}

func (u *UnresolvedType) String() string

type TypeVariable struct {
    Id   int
    Instance Type // set when unified with a concrete type
}

func (t *TypeVariable) String() string
```

#### Helper functions

```go
// IsPrimitive returns true if t is one of the built-in primitive types.
func IsPrimitive(name string) bool

// IsPointerLike returns true if t is Owned, Ref, or MutRef.
func IsPointerLike(t Type) bool

// IsReference returns true if t is Ref or MutRef.
func IsReference(t Type) bool
```

---

### `internal/types/context.go`

```go
package types

import "tacolang/internal/ast"

type Context struct {
    // env maps variable/function names to their types.
    env map[string]Type

    // types maps type declaration names to their resolved Type.
    types map[string]Type

    // typeVars maps AST type expressions to inferred type variables.
    typeVars map[ast.TypeExpr]*TypeVariable

    // currentId is the next free type variable ID.
    currentId int

    // errors accumulated during type checking.
    errors []TypeError
}

type TypeError struct {
    Token   ast.Node
    Message string
}

func NewContext() *Context

// --- Environment management ---

func (c *Context) Bind(name string, t Type)
func (c *Context) Lookup(name string) (Type, bool)
func (c *Context) BindType(name string, t Type)
func (c *Context) LookupType(name string) (Type, bool)

// --- Type variable management ---

func (c *Context) FreshTypeVar() *TypeVariable

// --- Unification ---

// Unify attempts to unify two types. It returns an error if unification fails.
func (c *Context) Unify(a, b Type) error

// Resolve follows type variable chains to find the concrete type.
func (c *Context) Resolve(t Type) Type

// --- Type expression resolution ---

// ResolveTypeExpr resolves an ast.TypeExpr to a Type.
func (c *Context) ResolveTypeExpr(expr ast.TypeExpr) Type
```

#### Unification algorithm

```
Unify(a, b):
    a = Resolve(a)
    b = Resolve(b)

    if a == b: return OK
    if a is TypeVariable: a.Instance = b; return OK
    if b is TypeVariable: b.Instance = a; return OK

    if both are PrimitiveType:
        if a.Name == b.Name: return OK
        else: error("type mismatch: expected %s, got %s", b.Name, a.Name)

    if both are FunctionType:
        if len(a.ParamTypes) != len(b.ParamTypes): error
        Unify(a.ReturnType, b.ReturnType)
        for each param: Unify

    if both are OwnedType: Unify(a.Inner, b.Inner)
    if both are RefType: Unify(a.Inner, b.Inner)
    if both are MutRefType: Unify(a.Inner, b.Inner)

    if both are ProductType: ... (compare name or structural equality)
    if both are SumType: ... (compare name or structural equality)

    else: error("cannot unify %s with %s", a, b)
```

---

### `internal/types/checker.go`

```go
package types

import "tacolang/internal/ast"

type Checker struct {
    ctx *Context
}

func NewChecker(ctx *Context) *Checker

// CheckProgram type-checks an entire program.
// It returns any errors found.
func (ch *Checker) CheckProgram(prog *ast.Program) []TypeError
```

#### Checker passes

**Pass 1 — Collect declarations** (`checkDeclarationsPass`)

Walk the program and register:
- All `TypeDecl` → resolved and stored in `ctx.types`
- All `FnDecl` → function name → function type stored in `ctx.env`
- All top-level `ConstDecl` / `LetDecl` → variable bound in `ctx.env`

This pass processes type declarations and function signatures *without* checking bodies.

**Pass 2 — Check bodies** (`checkExpr`, `checkDecl`)

For each declaration, type-check the body:

```go
func (ch *Checker) checkDecl(decl ast.Decl) Type
func (ch *Checker) checkExpr(expr ast.Expr) Type
```

#### `checkExpr` behaviour per node

| Node | Behaviour |
|------|-----------|
| `IntLiteral` | Returns `PrimitiveType{Name: inferred}` — deferred until the literal is used in context |
| `FloatLiteral` | Same as IntLiteral |
| `BoolLiteral` | Returns `PrimitiveType{Name: "Bool"}` |
| `Identifier` | Looks up the name in context, returns its type |
| `Call` | Resolves callee type, checks arg count, unifies param types with arg types, returns return type |
| `Block` | Checks all decls, checks terminal expr, returns terminal expr's type |
| `Match` | Checks scrutinee type. For each arm: checks pattern compatibility, checks body. All arm bodies must unify to the same type |
| `FieldAccess` | Resolves object type to product/sum, looks up field name |
| `Assignment` | Checks target is mutable (`let`), unifies value type with target type |
| `Pipeline` | Chains calls: result of each step is fed as first arg to the next |
| `Macro` (`@alloc`) | Returns `SumType{Result(Owned(T), Error)}` — special handling |
| `Macro` (`@import`) | Returns `Module` type (opaque, no checked operations) |

#### Match exhaustiveness validation

```go
func (ch *Checker) checkMatchExhaustive(scrutineeType Type, arms []ast.MatchArm) error
```

- For sum types with finite variants, check that every variant appears exactly once.
- If wildcard `_` is present, any missing variants are covered.
- For primitives, only wildcard or literal patterns are accepted.
- For product types (single variant), only the variant pattern is accepted.

#### Field constraint for Ref/MutRef

```go
func (ch *Checker) validateFieldTypes(variants []ast.Variant) error
```

- If any field's type is `Ref(T)` or `MutRef(T)`, emit an error: "reference types cannot be used as struct fields".

#### Type annotation inference

For `const`/`let` without a type annotation:
- Create a fresh type variable.
- Bind the name to the type variable.
- Check the value expression.
- Unify the resulting type with the type variable.

For function return type:
- Check the block body expression.
- Unify its type with the declared return type.
