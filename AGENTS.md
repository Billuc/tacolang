# TacoLang agent instructions

Read these instructions before changing the project. Keep them up to date when
the architecture or development workflow changes.

## Project context and goals

TacoLang is a small, strictly typed functional language inspired by Gleam and
Rust. Its intended long-term target is human-readable C99/C11 with no runtime.
The current repository contains the Gleam front end: a lexer, a recursive
descent parser, an AST, diagnostics, a formatter, and a command-line interface.
Name resolution, type checking, borrow checking, C code generation, and the
standard library are not implemented yet.

The front-end goals are to:

- accept the syntax described by `docs/grammar.md` and `examples/test.taco`;
- produce a clear AST while retaining source locations;
- report useful diagnostics without losing recoverable syntax; and
- keep later language phases separate from lexing and parsing.

`LANGUAGE_DESIGN.md` describes the language and its intended semantics,
`docs/grammar.md` describes the accepted syntax, and the example program is the
concrete reference when those documents disagree. Do not treat intended future
semantics as implemented behavior.

The project requires Gleam 1.18 or newer and Erlang/OTP. `gleam.toml` targets
Erlang and uses `gleam_stdlib` and the `gleeunit` test framework. The current
implementation does not use the former C, Flex, Bison, or Makefile architecture.

## Architecture

The main data flow is:

```text
UTF-8 .taco source
  -> src/tacolang/lexer.gleam
  -> src/tacolang/token.gleam
  -> src/tacolang/parser.gleam
  -> src/tacolang/ast.gleam
  -> src/tacolang/format.gleam or src/tacolang/diagnostic.gleam
  -> src/tacolang/cli.gleam
```

| Path | Responsibility |
| --- | --- |
| `src/tacolang.gleam` | Public `parse(source)` API and the program entry point. It combines lexer and parser diagnostics and returns the recovered AST. |
| `src/tacolang/token.gleam` | `Loc`, `Token`, and `TokenKind`. Locations are one-based; columns count characters rather than bytes. |
| `src/tacolang/lexer.gleam` | Grapheme-based scanning, token construction, lexical diagnostics, and continued scanning after errors. Newlines are significant tokens. |
| `src/tacolang/ast.gleam` | Gleam ADTs for programs, declarations, statements, expressions, types, patterns, and blocks. User-written nodes generally retain `Loc`. |
| `src/tacolang/parser.gleam` | Recursive descent parsing, the `Parser` state, `Step(a)` results, line-oriented grammar rules, diagnostics, and error recovery. |
| `src/tacolang/diagnostic.gleam` | Diagnostic messages, locations, widths, optional labels, and source rendering. |
| `src/tacolang/format.gleam` | Conversion of the AST to the indented representation used by the CLI and tests. |
| `src/tacolang/cli.gleam` | Argument handling, Erlang file/argument interop, token and AST output modes, diagnostics, and exit statuses. |
| `test/` | Gleeunit tests for lexing, parsing, errors, robustness, and shared fixtures. |
| `LANGUAGE_DESIGN.md`, `docs/grammar.md`, `examples/test.taco` | Language semantics, accepted grammar, and the reference example. |

### Front-end contracts

- `tacolang.parse(source)` returns `#(ast.Program, List(Diagnostic))`. It returns
  whatever AST could be recovered even when diagnostics are present; callers
  must not assume that an empty diagnostic list is the only successful result.
- The lexer returns tokens and diagnostics and always includes an `Eof` token.
  Lexical errors are data, not a reason to abort the whole scan.
- The parser returns a program and diagnostics. Its recovery logic is designed
  to continue at a safe line boundary and guarantee progress; preserve that
  behavior when changing grammar rules.
- The CLI supports AST and `--tokens` modes. It exits with `0` for clean input,
  `1` for read/UTF-8/diagnostic problems, and `2` for invalid arguments.

## Language and parser invariants

- TacoLang is line oriented. Newlines separate statements, type variants, and
  case arms; there are no semicolons. Blank lines are ignored, and `//` starts a
  line comment. Parameter, argument, type-argument, and variant-field lists are
  currently single-line constructs.
- The lexer classifies names before parsing. Uppercase names are `TypeName`
  (types or variants), other names are `Variable`, and underscore-prefixed
  names are `Hole`. The parser relies on these classes; do not duplicate or
  change that classification without updating the lexer and tests.
- Types and variants intentionally share the uppercase class. Distinguishing
  them is a later type-checking responsibility, not a parser responsibility.
- A minus sign directly before a digit belongs to a signed numeric literal.
  Subtraction must be written with spaces, as in `a - 1`; preserve the specific
  diagnostic for the ambiguous `a -1` form.
- A block's final bare expression is stored as `Block.tail`. Preserve this
  representation when changing block or statement parsing.
- Invalid user input should produce located diagnostics rather than panic.
  Recovery, deterministic output, and termination are part of the parser
  contract, including for truncated and deeply nested input.

## Gleam coding rules

### Keep changes small and reviewable

- Read the relevant modules, callers, tests, and language documentation before
  editing. Make the smallest change that satisfies the request.
- Match the surrounding Gleam style and module boundaries. Do not reformat
  unrelated files or combine unrelated refactors with a behavioral change.
- Prefer immutable Gleam values, ADTs, and explicit state records such as
  `State` and `Parser`. Do not introduce global mutable state or C-style manual
  memory management.
- Keep public APIs stable unless the task requires a change. Update all call
  sites and tests together when a signature or AST shape changes.

### Preserve diagnostics and phase boundaries

- Use `diagnostic.error` and `diagnostic.labelled` for front-end errors, and
  retain accurate `Loc` values. Do not silently discard diagnostics or turn
  ordinary syntax errors into panics.
- When changing tokens, grammar, AST nodes, or recovery, update the lexer,
  parser, AST, documentation, and tests as needed. Add regression coverage for
  both valid syntax and the relevant error cases.
- Do not implement name resolution, type checking, borrow checking, or C code
  generation incidentally while working on the front end. Update the language
  documents when verified syntax or semantics change, but do not mark future
  phases complete without evidence.

## Tests and verification

- Use Gleeunit and `gleeunit/should`, following the existing test module style.
  Test functions use the `_test` suffix, and `test/tacolang_test.gleam` is the
  test entry point.
- Add focused tests for behavior changes and regressions. For parser work,
  include diagnostics, source locations, recovery, and multiple-error cases
  where relevant; preserve the robustness coverage in `test/fuzz_test.gleam`.
- Format only changed Gleam files with `gleam format`.
- Run `gleam test` for the suite. Also check the CLI when its behavior changes:
  `gleam run -- examples/test.taco` and `gleam run -- --tokens examples/test.taco`.
- Report the commands actually run and their results. If Gleam or Erlang/OTP is
  unavailable, state that verification was not run rather than claiming success.

A change is ready for review when it is scoped, documented where needed, and
accompanied by relevant test results. The pull request should explain the
intent, the main design choice, and any assumptions or remaining limitations.
