## Phase 6 — Integration & Testing

### Files Created

| File | Purpose |
|------|---------|
| `testdata/hello.taco` | Basic const/let/function test |
| `testdata/types.taco` | Product and sum types test |
| `testdata/match.taco` | Pattern matching test |
| `testdata/ownership.taco` | Ownership/borrowing test |
| `testdata/imports/main.taco` | Multi-module compilation test |
| `testdata/imports/helper.taco` | Imported module |
| `testdata/errors/bad_type.taco` | Type error test case |
| `testdata/errors/unmatched.taco` | Non-exhaustive match error test |
| `testdata/errors/move.taco` | Use-after-move error test |
| `internal/diagnostic/diagnostic.go` | Diagnostic/error type |
| `internal/diagnostic/reporter.go` | Error formatting |

---

### Test fixtures

#### `testdata/hello.taco`

```taco
const greeting: I32 = 42

fn add(x: I32, y: I32) -> I32 {
    add_int(x, y)
}

let result = add(1, 2)
```

#### `testdata/types.taco`

```taco
type Point = Point(x: I32, y: I32)

type Option = Some(value: I32) + None

fn make_point(x: I32, y: I32) -> Point {
    Point(x, y)
}
```

#### `testdata/match.taco`

```taco
type Option = Some(value: I32) + None

fn handle(o: Option) -> I32 {
    match o {
        Some(v) => v,
        None => 0
    }
}
```

#### `testdata/ownership.taco`

```taco
type Result = Ok(value: Owned(I32)) + Err(error: I32)

fn use_owned(x: Owned(I32)) -> I32 {
    deref(x)
}

let val = @alloc(42)
let result = use_owned(val)
```

#### `testdata/imports/main.taco`

```taco
let helper = @import("imports/helper")
let x = helper::add(1, 2)
```

#### `testdata/imports/helper.taco`

```taco
fn add(x: I32, y: I32) -> I32 {
    add_int(x, y)
}
```

#### Error fixtures

`testdata/errors/bad_type.taco` — mismatched types
`testdata/errors/unmatched.taco` — non-exhaustive match
`testdata/errors/move.taco` — use after move

---

### `internal/diagnostic/diagnostic.go`

```go
package diagnostic

import "tacolang/internal/lexer"

type Severity int

const (
    ERROR Severity = iota
    WARNING
    NOTE
)

type Diagnostic struct {
    Severity Severity
    File     string
    Line     int
    Col      int
    Message  string
    // Source line, for display
    Source   string
}

func NewError(file string, line, col int, message string) *Diagnostic
func NewWarning(file string, line, col int, message string) *Diagnostic
func NewNote(file string, line, col int, message string) *Diagnostic
```

### `internal/diagnostic/reporter.go`

```go
package diagnostic

import (
    "fmt"
    "os"
)

type Reporter struct {
    diagnostics []*Diagnostic
}

func NewReporter() *Reporter

func (r *Reporter) Add(d *Diagnostic)
func (r *Reporter) AddError(file string, line, col int, message string)
func (r *Reporter) AddWarning(file string, line, col int, message string)
func (r *Reporter) HasErrors() bool

// Report prints all diagnostics to stderr in a user-friendly format.
//
// Format:
//   error: file.taco:10:5: type mismatch: expected I32, got Bool
//     10 | let x: I32 = true
//        |              ^^^^
func (r *Reporter) Report()

// renderSourceLine prints the relevant source line with a caret underline.
func (r *Reporter) renderSourceLine(d *Diagnostic)
```

---

### Test infrastructure

Tests live in `*_test.go` files alongside the source packages:

#### `internal/lexer/lexer_test.go`

```go
package lexer

func TestTokenizeIdentifiers(t *testing.T)
func TestTokenizeKeywords(t *testing.T)
func TestTokenizeNumbers(t *testing.T)
func TestTokenizeSymbols(t *testing.T)
func TestTokenizeComments(t *testing.T)
func TestTokenizeNewlines(t *testing.T)
func TestTokenizeErrors(t *testing.T)
```

#### `internal/parser/parser_test.go`

```go
package parser

func TestParseConstDecl(t *testing.T)
func TestParseLetDecl(t *testing.T)
func TestParseFnDecl(t *testing.T)
func TestParseTypeDecl(t *testing.T)
func TestParseMatch(t *testing.T)
func TestParsePipeline(t *testing.T)
func TestParseBlock(t *testing.T)
func TestParseErrors(t *testing.T)
```

#### `internal/types/checker_test.go`

```go
package types

func TestCheckPrimitives(t *testing.T)
func TestCheckProductType(t *testing.T)
func TestCheckSumType(t *testing.T)
func TestCheckFunctionCall(t *testing.T)
func TestCheckInference(t *testing.T)
func TestCheckMatchExhaustive(t *testing.T)     // must be exhaustive
func TestCheckMatchTypeMismatch(t *testing.T)
func TestCheckRefField(t *testing.T)            // Ref cannot be struct field
```

#### `internal/borrow/checker_test.go`

```go
package borrow

func TestUseAfterMove(t *testing.T)
func TestMultipleRefs(t *testing.T)
func TestMutRefExclusive(t *testing.T)
func TestScopeEndsBorrow(t *testing.T)
func TestOwnedFieldDrop(t *testing.T)
```

#### `internal/codegen/codegen_test.go`

```go
package codegen

func TestGeneratePrimitives(t *testing.T)
func TestGenerateProductType(t *testing.T)
func TestGenerateSumType(t *testing.T)
func TestGenerateFunction(t *testing.T)
func TestGenerateMatch(t *testing.T)
func TestGeneratePipeline(t *testing.T)
func TestGenerateOwned(t *testing.T)
func TestGenerateDestructor(t *testing.T)
```

#### Integration tests

```go
// cmd/tacolang/main_test.go — end-to-end
package main

func TestCompileHello(t *testing.T)
func TestCompileTypes(t *testing.T)
func TestCompileMatch(t *testing.T)
func TestCompileOwnership(t *testing.T)
func TestCompileWithImports(t *testing.T)
func TestCompileErrors(t *testing.T)
```

---

### CLI polish

```
tacolang build [--out-dir <dir>] <path>
```

- `<path>` can be a single `.taco` file or a directory.
- If a directory, recursively find all `.taco` files.
- `--out-dir` specifies output directory for `.c` files (default: current directory).
- Output files mirror the source structure: `bar/foo.taco` → `out-dir/bar/foo.c`.

Revised `cmd/tacolang/main.go`:

```go
package main

import (
    "flag"
    "fmt"
    "os"
    "path/filepath"

    "tacolang/internal/compiler"
    "tacolang/internal/module"
)

type BuildCommand struct {
    OutDir string
    Path   string
}

func (c *BuildCommand) Run() error {
    // Find .taco files
    var files []string
    // ... walk directory or use single file

    // Resolve modules
    resolver := module.NewResolver(filepath.Dir(c.Path))
    graph, err := resolver.Resolve(files)
    if err != nil {
        return err
    }

    // Compile
    comp := compiler.NewCompiler(graph)
    errs := comp.Compile()
    if len(errs) > 0 {
        // report errors
        return fmt.Errorf("compilation failed")
    }

    // Write .c files
    for _, mod := range graph.Modules {
        outPath := filepath.Join(c.OutDir, mod.Path+".c")
        os.MkdirAll(filepath.Dir(outPath), 0755)
        os.WriteFile(outPath, []byte(mod.CSource), 0644)
    }

    return nil
}
```

---

### `go test ./...` expectations

```
=== RUN   TestTokenizeIdentifiers
--- PASS: TestTokenizeIdentifiers (0.00s)
=== RUN   TestParseFnDecl
--- PASS: TestParseFnDecl (0.00s)
=== RUN   TestCheckPrimitives
--- PASS: TestCheckPrimitives (0.00s)
...
ok  	tacolang/internal/lexer    	0.01s
ok  	tacolang/internal/parser   	0.01s
ok  	tacolang/internal/types    	0.01s
ok  	tacolang/internal/borrow   	0.01s
ok  	tacolang/internal/codegen  	0.01s
ok  	tacolang/cmd/tacolang      	0.02s
```
