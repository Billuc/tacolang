## Phase 4 — Borrow Checker

### Files Created

| File | Purpose |
|------|---------|
| `internal/borrow/checker.go` | Borrow checker implementation |

---

### `internal/borrow/checker.go`

```go
package borrow

import (
    "tacolang/internal/ast"
    "tacolang/internal/types"
)

// Checker validates ownership and borrowing rules on a typed AST.
type Checker struct {
    ctx   *types.Context
    state *BorrowState
}

// BorrowError represents a borrow checking violation.
type BorrowError struct {
    Node    ast.Node
    Message string
}

func (e BorrowError) Error() string

// NewChecker creates a borrow checker for a given type context.
func NewChecker(ctx *types.Context) *Checker

// CheckProgram runs borrow checking on the entire program.
func (ch *Checker) CheckProgram(prog *ast.Program) []BorrowError
```

---

### Borrow state tracking

```go
// Ownership represents the current ownership status of a variable.
type Ownership int

const (
    OWNED    Ownership = iota // variable owns the value
    BORROWED                  // currently immutably borrowed
    MUT_BORROWED              // currently mutably borrowed
    MOVED                     // value has been moved elsewhere
    UNINITIALIZED             // declared but not yet assigned
)

// VariableState tracks the state of a single variable.
type VariableState struct {
    Ownership Ownership
    Type      types.Type
    // borrows tracks outstanding borrows for error reporting.
    Borrows   []BorrowRecord
}

type BorrowRecord struct {
    VarName   string
    Location  ast.Node
    IsMutable bool
}

// BorrowState tracks all variables in the current scope.
type BorrowState struct {
    vars      map[string]*VariableState
    stack     []map[string]*VariableState // for nested scopes
}

func (s *BorrowState) EnterScope()
func (s *BorrowState) ExitScope() []BorrowError // returns unfreed owned vars

func (s *BorrowState) Declare(name string, t types.Type)
func (s *BorrowState) Lookup(name string) (*VariableState, bool)

// Borrow attempts to create an immutable reference to a variable.
func (s *BorrowState) Borrow(name string, loc ast.Node) BorrowError

// BorrowMut attempts to create a mutable reference to a variable.
func (s *BorrowState) BorrowMut(name string, loc ast.Node) BorrowError

// Move marks a variable as moved.
func (s *BorrowState) Move(name string, loc ast.Node) BorrowError

// ReleaseBorrow ends a borrow (at end of borrow's scope).
func (s *BorrowState) ReleaseBorrow(name string)
```

---

### Checker methods

The checker walks the AST recursively, mirroring the structure of the type checker but only tracking ownership:

```go
func (ch *Checker) checkDecl(decl ast.Decl) []BorrowError
func (ch *Checker) checkExpr(expr ast.Expr) []BorrowError
func (ch *Checker) checkBlock(block *ast.Block) []BorrowError
func (ch *Checker) checkMatch(m *ast.Match) []BorrowError
func (ch *Checker) checkArm(arm ast.MatchArm, scrutineeType types.Type) []BorrowError
func (ch *Checker) checkAssignment(assign *ast.Assignment) []BorrowError
func (ch *Checker) checkPipeline(p *ast.Pipeline) []BorrowError
```

---

### Rules enforced

#### R1 — Use after move

After a variable of type `Owned(T)` is passed to a function or assigned to another variable, the original is moved. Any subsequent use is an error.

```
let x: Owned(I32) = ...;
let y = x;      // x is moved into y
let z = x;      // ERROR: use of moved value 'x'
```

#### R2 — Immutable borrows

Multiple immutable borrows may coexist.

```
let x: Owned(I32) = ...;
let r1: Ref(I32) = some_func(x);  // borrows x
let r2: Ref(I32) = another(x);    // also borrows x — OK
// both borrows released when r1 and r2 go out of scope
```

#### R3 — Mutable borrows

A mutable borrow is exclusive. No other borrow (mutable or immutable) may exist.

```
let x: Owned(I32) = ...;
let r1: MutRef(I32) = mut_func(x);  // mutable borrow
let r2: Ref(I32) = another(x);      // ERROR: cannot borrow x as immutable
                                     // because it is already borrowed as mutable
```

#### R4 — Borrows released at end of scope

When a borrow (Ref or MutRef) goes out of scope (end of block), its effect on the original variable is released.

```
let x: Owned(I32) = ...;
{
    let r: Ref(I32) = borrow(x);
} // r dropped → x no longer borrowed
let r2: Ref(I32) = borrow(x); // OK
```

#### R5 — Owned fields in structs

When a struct with `Owned(T)` fields goes out of scope, all owned fields are dropped (freed). The code generator emits `free()` calls (Phase 5). The borrow checker verifies that these owned fields are not moved out of the struct individually.

#### R6 — Ref/MutRef cannot be struct fields

Already checked in the type checker (Phase 2). The borrow checker does not re-check this.

#### R7 — Owned values freed at scope exit

When an `Owned` variable or struct with `Owned` fields goes out of scope, the checker must verify that the variable is still valid (not moved). The codegen later emits the `free()`.

---

### Liveness analysis approach

The borrow checker uses a simplified liveness analysis:

1. Walk the AST in expression order.
2. For each identifier reference:
   - If it appears as a function call argument and its type is `Owned(T)`, mark the variable as `MOVED` after the call (ownership is transferred to the function).
   - If it appears as a function call argument and its type is `Ref(T)`, increment borrow count.
   - If it appears as a function call argument and its type is `MutRef(T)`, mark as `MUT_BORROWED`.
3. At scope exit (`checkBlock`), verify all owned variables are either `MOVED` or still `OWNED` (in which case they will be freed by codegen). Borrows that are still outstanding are flagged.
4. For match arms, each arm is checked independently. Variables borrowed in one arm but not another are allowed (they are released at the end of the match).

#### Conservative subset

For the initial implementation, the borrow checker is conservative:
- No conditional borrows (borrow in one branch of match but not another).
- No borrows that span across match arms — each arm gets a fresh borrow state derived from the pre-match state.
- All function parameters are treated as if they take ownership of `Owned(T)` arguments (no partial borrows through function calls).

```go
func (ch *Checker) checkExpr(expr ast.Expr) []BorrowError {
    switch e := expr.(type) {
    case *ast.Identifier:
        return ch.checkIdentifier(e)
    case *ast.Call:
        return ch.checkCall(e)
    case *ast.Assignment:
        return ch.checkAssignment(e)
    case *ast.Block:
        return ch.checkBlock(e)
    case *ast.Match:
        return ch.checkMatch(e)
    case *ast.Pipeline:
        return ch.checkPipeline(e)
    case *ast.FieldAccess:
        // Field access on a struct borrows the field
        return ch.checkFieldAccess(e)
    case *ast.IntLiteral, *ast.FloatLiteral, *ast.BoolLiteral:
        // Literals are always copyable, no ownership issues
        return nil
    case *ast.Macro:
        return ch.checkMacro(e)
    default:
        return nil
    }
}
```

#### Scope management for blocks

```go
func (ch *Checker) checkBlock(block *ast.Block) []BorrowError {
    var errs []BorrowError
    ch.state.EnterScope()
    defer func() {
        // On scope exit, verify owned vars are properly handled
        scopeErrs := ch.state.ExitScope()
        errs = append(errs, scopeErrs...)
    }()

    for _, decl := range block.Stmts {
        errs = append(errs, ch.checkDecl(decl)...)
    }
    if block.Terminal != nil {
        errs = append(errs, ch.checkExpr(block.Terminal)...)
    }

    return errs
}
```
