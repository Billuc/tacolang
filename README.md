# tacolang

A toy functional language that compiles to C. This repository currently holds
the front end: a lexer and a recursive descent parser written in Gleam.

[`LANGUAGE_DESIGN.md`](LANGUAGE_DESIGN.md) is the language specification;
[`docs/grammar.md`](docs/grammar.md) is the grammar it accepts.

## Requirements

- Gleam 1.18 or newer
- Erlang/OTP (the project targets the Erlang backend)

## Usage

```sh
gleam run -- examples/test.taco        # print the AST
gleam run -- --tokens examples/test.taco   # print the token stream
gleam test                             # run the test suite
```

The process exits with `0` when the file is clean, `1` when it has problems and
`2` when the arguments are wrong.

```
$ gleam run -- examples/test.taco
Program
  SumType MyType
    Variant Variant1
    Variant Variant2
      Field a: I8
      Field b: U32
    ...
```

Errors point at the source, and every problem in a file is reported in one run:

```
error: Expected `=` after the binding's type, found `@`
  --> sum.taco:2:24
  |
2 |     result: @Owned(I8) @own(0)
  |                        ^

1 error found
```

## Layout

| Path                        | Purpose                                        |
| --------------------------- | ---------------------------------------------- |
| `src/tacolang.gleam`        | Public API: `parse(source)`                    |
| `src/tacolang/token.gleam`  | Token kinds, source locations                  |
| `src/tacolang/lexer.gleam`  | Source text to tokens, reporting lexical errors |
| `src/tacolang/ast.gleam`    | AST node types                                 |
| `src/tacolang/parser.gleam` | Recursive descent parser with error recovery   |
| `src/tacolang/diagnostic.gleam` | Diagnostics and their rendered form       |
| `src/tacolang/format.gleam` | AST to indented tree                           |
| `src/tacolang/cli.gleam`    | Command line front end                         |
| `examples/test.taco`        | Example program used by the tests              |
| `docs/grammar.md`           | The syntax the parser accepts                  |
| `LANGUAGE_DESIGN.md`        | The language specification                     |

## Parsing from code

```gleam
import tacolang

let #(program, diagnostics) = tacolang.parse(source)
```

The AST is returned even when `diagnostics` is not empty: whatever could be
recovered is kept, so tools can keep working on a file that has errors.
