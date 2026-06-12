## Phase 3 — Module System

### Files Created

| File | Purpose |
|------|---------|
| `internal/module/resolver.go` | Module resolution & dependency graph |
| `internal/compiler/pipeline.go` | Compilation pipeline orchestrator |

---

### `internal/module/types.go` (new file, or part of resolver.go)

```go
package module

import (
    "tacolang/internal/ast"
    "tacolang/internal/types"
)

type Module struct {
    Path    string            // e.g. "bar/foo"
    FilePath string           // e.g. "bar/foo.taco"
    Program *ast.Program
    Types   *types.Context    // resolved type context for this module
    CSource string            // generated C code (populated in Phase 5)
}

type ModuleGraph struct {
    Modules map[string]*Module // keyed by module path
    Edges   map[string][]string // dependency edges: module → deps
}
```

---

### `internal/module/resolver.go`

```go
package module

import (
    "fmt"
    "os"
    "path/filepath"
    "strings"
)

type Resolver struct {
    RootDir string // root directory for module resolution
}

// NewResolver creates a resolver rooted at the given directory.
// All .taco files are resolved relative to this directory.
func NewResolver(rootDir string) *Resolver

// Resolve takes a list of file paths (the input files) and produces a ModuleGraph.
// Steps:
//   1. Parse each file into an AST.
//   2. Find all @import macros in each file.
//   3. Map import paths to filesystem paths.
//   4. Build dependency graph.
//   5. Detect circular imports.
//   6. Topologically sort.
func (r *Resolver) Resolve(files []string) (*ModuleGraph, error)

// ResolveFile reads, lexes, and parses a single .taco file.
func (r *Resolver) ResolveFile(filePath string) (*Module, error)

// ImportPathToFilePath converts "@import("bar/foo")" to "bar/foo.taco".
func (r *Resolver) ImportPathToFilePath(importPath string) string
```

#### Graph construction

```go
// BuildGraph constructs the ModuleGraph from parsed modules.
func (r *Resolver) BuildGraph(modules []*Module) *ModuleGraph

// DetectCycles returns an error if the graph has a cycle.
func (g *ModuleGraph) DetectCycles() error

// TopoSort returns module paths in topological order (dependencies first).
func (g *ModuleGraph) TopoSort() ([]string, error)
```

#### Cycle detection (DFS-based)

```
visited = set()
in_stack = set()

for each module in graph:
    if module not visited:
        if DFS(module, visited, in_stack, path):
            return error("circular import: " + join(path, " -> "))

DFS(module, visited, in_stack, path):
    add module to visited
    add module to in_stack
    add module to path

    for each dep in graph.Edges[module]:
        if dep not in visited:
            if DFS(dep, visited, in_stack, path):
                return true
        else if dep in in_stack:
            path.append(dep)
            return true

    remove module from in_stack
    path.pop()
    return false
```

#### Topological sort (Kahn's algorithm)

```
in_degree = map of module → count of incoming edges
queue = all modules with in_degree == 0
result = []

while queue not empty:
    mod = pop queue
    result.append(mod)
    for each dep in graph.Edges[mod]:
        in_degree[dep]--
        if in_degree[dep] == 0:
            queue.push(dep)

if len(result) != len(graph.Modules):
    error("circular import detected")
```

---

### `internal/compiler/pipeline.go`

```go
package compiler

import (
    "tacolang/internal/module"
    "tacolang/internal/types"
)

type Compiler struct {
    Graph *module.ModuleGraph
}

// NewCompiler creates a compiler from a resolved module graph.
func NewCompiler(graph *module.ModuleGraph) *Compiler

// Compile orchestrates the full compilation pipeline for all modules.
// Modules are processed in topological order.
func (c *Compiler) Compile() []error

// compileModule processes a single module: type-check then codegen.
func (c *Compiler) compileModule(mod *module.Module) error

// collectErrors collects errors from all phases into a flat list.
func (c *Compiler) collectErrors() []error
```

#### Pipeline flow

```
Resolve(files) → ModuleGraph
for each module in topological order:
    Parse (.taco → AST)
    Type-check (AST → typed AST with context)
    (Borrow-check in Phase 4)
    Codegen (typed AST → C source)
```

#### Cross-module type resolution

When checking module A that imports module B:
- Before type-checking A, the compiler must have already type-checked B (guaranteed by topological order).
- All top-level declarations in B are stored in `B.Types` (a `*types.Context`).
- When A references a type from B (e.g. `Option`), the resolver's context must include B's exported types.
- The checker for A gets a merged context containing A's own declarations + B's exported declarations.

```go
// MergeContexts merges parent contexts into ctx for cross-module resolution.
func MergeContexts(ctx *types.Context, parents []*types.Context) *types.Context
```

#### Error accumulation

The compiler does not stop on first error. It collects errors from all modules and reports them at the end:

```go
type CompileError struct {
    Module  string
    Phase   string // "lex", "parse", "typecheck", "borrow", "codegen"
    Message string
    Line    int
    Col     int
}
```
