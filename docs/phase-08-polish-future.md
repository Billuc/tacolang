## Phase 8 — Polish & Future Work

### Files Created / Modified

| File | Purpose |
|------|---------|
| `internal/diagnostic/reporter.go` | Enhanced error messages with source snippets |
| `internal/codegen/codegen.go` | FFI support via `@extern` |
| `internal/types/checker.go` | Generics support |
| `internal/ast/ast.go` | New AST nodes for generics, extern |
| `cmd/tacolang/main.go` | `--emit-bin` flag, GCC/Clang invocation |

---

### 1. Better error messages with source snippets

Enhance `internal/diagnostic/reporter.go` to show source snippets for every diagnostic:

```
error: tests/type_error.taco:5:12: type mismatch: expected I32, got Bool
    5 | let x: I32 = true
      |              ^^^^ this is a Bool literal

note: x was declared here:
    5 | let x: I32 = true
      |          ^ declared as I32
```

Implementation:

```go
func (r *Reporter) renderSourceSnippet(d *Diagnostic) {
    // Read source file
    // Find the relevant line
    // Print with line number and padding
    // Underline the relevant column range with ^
}
```

Multi-line diagnostics: when an error spans multiple lines (e.g. a block with mismatched return type), show the entire relevant span.

---

### 2. FFI with C (`@extern`)

Allow TacoLang programs to call C functions directly.

```taco
@extern("printf", fn(I32) -> I32)
```

#### New AST node

```go
// internal/ast/ast.go
type ExternDecl struct {
    Token    lexer.Token // the @extern macro
    CName    string      // C function name
    FnType   *FunctionTypeExpr
}
```

#### Parser changes

```go
// internal/parser/parser.go
// extern_decl → "@extern" "(" STRING "," type_expr ")"
func (p *Parser) parseExternDecl() *ast.ExternDecl
```

#### Codegen for extern

```c
// Forward declaration of the C function
int32_t printf(int32_t x);

// Usage in generated code
printf(my_val);
```

No ownership is tracked across FFI boundaries — the user is responsible for memory management.

```go
// internal/codegen/codegen.go
func (g *Generator) emitExternDecl(ed *ast.ExternDecl) {
    cType := ResolveCType(ed.FnType.Return)
    params := ed.FnType.Params
    g.linef("// extern: %s", ed.CName)
    // ... emit C declaration
}
```

---

### 3. Generics

Add parametric polymorphism to types and functions.

#### Syntax

```taco
type Option(Ok, Err) = Ok(value: Ok) + Err(error: Err)

fn unwrap(Ok, Err)(result: Result(Ok, Err)) -> Ok {
    match result {
        Ok(value) => value,
        Err(_) => panic(...)
    }
}
```

#### New AST nodes

```go
// internal/ast/ast.go additions

type TypeParam struct {
    Token lexer.Token
    Name  string
}

// Extended TypeDecl
TypeDecl struct {
    Token    lexer.Token
    Name     string
    Params   []TypeParam  // NEW: generic parameters
    Variants []Variant
}

// Extended FnDecl
FnDecl struct {
    Token      lexer.Token
    Name       string
    TypeParams []TypeParam  // NEW: generic parameters before param list
    Params     []Param
    ReturnType TypeExpr
    Body       *Block
}
```

#### Type system changes

```go
// internal/types/types.go additions

type GenericType struct {
    Name string        // e.g. "Ok", "Err"
    Id   int
}

type ParameterizedType struct {
    Base   Type        // the generic type being instantiated
    Args   []Type      // concrete type arguments
}
```

#### Monomorphisation approach

Instead of full HM with let-polymorphism, use **monomorphisation** (C++ templates style):

1. When a generic function or type is used with concrete types, create a specialised copy.
2. Maintain a mapping: `(generic_name, [concrete_types]) → specialised_name`.
3. Codegen emits the specialised versions with mangled names.

```
fn unwrap(Ok, Err)(result: Result(Ok, Err)) -> Ok { ... }

// usage:
unwrap(val : Result(I32, I32))  → specialised as unwrap__i32__i32
unwrap(val : Result(Bool, I32)) → specialised as unwrap__bool__i32
```

```
// Generated C:
int32_t unwrap__i32__i32(Result__i32__i32 result) { ... }
bool unwrap__bool__i32(Result__bool__i32 result) { ... }
```

---

### 4. Recursive types

Allow types that reference themselves, e.g. a linked list:

```taco
type List = Node(value: I32, next: Owned(List)) + Nil
```

#### Implementation requirements

- The type checker must handle recursive type definitions — a type can reference itself as long as it's behind an `Owned(T)` pointer (ensuring finite size).
- The code generator already handles `Owned(T)` as a heap pointer, so recursive types will work naturally.
- The borrow checker must handle cycles in ownership — a recursive drop is handled by destructors calling destructors recursively (which C handles naturally with function calls, but deep recursion may overflow the stack).

#### Type checking recursive types

```go
func (ch *Checker) checkTypeDecl(td *ast.TypeDecl) {
    // Register the type name first (before checking fields)
    // so that self-references resolve correctly
    ch.ctx.BindType(td.Name, &UnresolvedType{Name: td.Name})

    // Then resolve variants and fields
    // ...
}
```

---

### 5. Standard library wrapping C functions for real I/O

```taco
@extern("putchar", fn(I32) -> I32)
@extern("getchar", fn() -> I32)

fn print_char(c: I32) -> I32 {
    putchar(c)
}

fn read_char() -> I32 {
    getchar()
}
```

```taco
// stdlib/io.taco
@extern("puts", fn(Owned(I32)) -> I32)  // oversimplified — real strings later

fn print_string(s: Owned(I32)) -> I32 {
    puts(s)
}

fn print_int(n: I32) -> I32 {
    print_int_impl(n)  // convert to string and print
}
```

---

### 6. Invoke GCC/Clang automatically (`--emit-bin`)

```go
// cmd/tacolang/main.go addition

type BuildCommand struct {
    OutDir   string
    Path     string
    EmitBin  bool
    CC       string // C compiler path, default "gcc"
}

func (c *BuildCommand) Run() error {
    // ... compile to .c files ...

    if c.EmitBin {
        for _, mod := range graph.Modules {
            outPath := filepath.Join(c.OutDir, mod.Path+".c")
            binPath := filepath.Join(c.OutDir, mod.Path+".exe")
            cmd := exec.Command(c.CC, "-o", binPath, outPath, "-lm")
            if err := cmd.Run(); err != nil {
                return fmt.Errorf("C compilation failed: %v", err)
            }
        }
    }
    return nil
}
```

---

### 7. Package manager / module registry

Future consideration — not implemented in this phase. Possible approaches:

- A central registry (`tacopkg.example.com/packages/`) with package metadata.
- `tacolang.toml` project file (like `Cargo.toml`) with dependencies.
- `tacolang get <package>` downloads packages to a global cache.
- Dependency resolution with semantic versioning.

Not detailed here as it is far future work.

---

### Summary of Phase 8 priorities

| Item | Priority | Complexity |
|------|----------|------------|
| Better error messages | High | Low |
| FFI (`@extern`) | Medium | Medium |
| Generics | Medium | High |
| Recursive types | Medium | Medium |
| I/O stdlib wrappers | Low | Medium |
| `--emit-bin` flag | Low | Low |
| Package manager | Low | Very High |
