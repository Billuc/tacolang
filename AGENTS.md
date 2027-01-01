# TacoLang agent instructions

These instructions apply to work in this repository. Read them before changing
code, and keep them up to date when the architecture or development workflow
changes.

## Project context and goals

TacoLang is an experimental compiler project for a small, typed functional
language. The current implementation is C-based and is still incomplete. The
README contains a feature checklist, but it is a progress tracker rather than a
complete language specification. Do not infer semantics that are not present in
the code, tests, or documentation; ask when a language decision is genuinely
ambiguous.

The immediate goals are to:

- build a reliable lexer and parser for `.taco` source files;
- represent parsed programs with a clear, consistent AST;
- provide evaluation and C code-generation hooks without losing source
  locations or diagnostics;
- add language features incrementally, with focused tests; and
- keep the implementation small enough to understand and review.

The current code uses GCC, Flex, Bison, and the Check unit-testing framework.
The Makefile discovers C sources and tests, generates parser/lexer sources under
`build/`, and builds the compiler and test binaries. Treat the implementation as
work in progress: existing debug output, commented-out tests, and unchecked
features are context, not proof of correct behavior.

## Architecture

The main data flow is:

```text
.taco source
  -> src/taco.lex (Flex lexer)
  -> src/taco.y (Bison grammar and parser actions)
  -> src/ir/ast (AST nodes and their eval methods)
  -> src/ir/eval (evaluation context, symbols, and types)
  -> generated C text and diagnostics
```

| Path | Responsibility |
| --- | --- |
| `src/taco.lex` | Flex rules for tokens, literals, comments, identifiers, and source locations. |
| `src/taco.y` | Bison grammar, semantic values, AST construction, and the compiler entry point. Parser actions currently invoke program evaluation. |
| `src/ir/ast/` | AST node types, constructors, destructors, and `eval` methods. Nodes commonly carry a `location_t`, a `free` function pointer, and an `eval` function pointer. Evaluation results commonly contain a `generated_code` string. |
| `src/ir/eval/` | `EvalContext`, symbol-table operations, type representations, and type modifiers used during evaluation. |
| `src/utils/` | Shared linked-list, string, error, and source-location utilities. |
| `test/` | Check-based unit tests, mocks, fixtures, and the test runner. |
| `Makefile` | Lexer/parser generation, compilation, linking, and test targets. |

Files under `build/` are generated outputs. Edit the source grammar or lexer,
not generated C files, and do not commit build artifacts.

### Ownership and evaluation conventions

AST and utility objects use manual memory management. Constructors and
destructors are paired through the existing `free` function pointers, and
linked lists may own their elements through a `freeData` callback. Evaluation
methods receive an `EvalContext` and return data that must also be released.
Preserve these conventions: a change must not introduce leaks, double frees,
or accidental ownership transfers. Pass context explicitly rather than adding
new global state.

## Coding rules

### Keep changes small and reviewable

- Read the relevant source, headers, callers, tests, and any nested `AGENTS.md`
  before editing.
- Make the smallest change that satisfies the request. Do not combine unrelated
  refactors, formatting, or feature work in the same change.
- Match the style of the surrounding file. Do not reformat whole files or
  introduce a new style solely for consistency with another directory.
- Use descriptive names and keep functions focused on one responsibility.
- Prefer a small, well-tested change over a broad rewrite. If a larger refactor
  is necessary, separate it from the behavioral change whenever possible.

### Preserve interfaces and correctness

- When changing a public function or structure, update its header, implementation,
  all call sites, and affected tests together.
- Preserve source locations and existing diagnostic paths. Use the utilities in
  `src/utils/error_utils.*` for errors rather than silently ignoring failures.
- Follow the existing ownership conventions and check allocations and null
  results where the surrounding code requires it.
- Avoid new global state and hidden side effects. Use `EvalContext` or another
  explicit parameter for state that belongs to an evaluation.
- Do not edit generated files under `build/`. After changing `src/taco.lex` or
  `src/taco.y`, regenerate and compile through the Makefile.

### Treat language and compiler phases separately

- Distinguish lexer behavior, grammar, AST representation, semantic evaluation,
  and C generation. A parsing change does not automatically define semantics.
- Do not implement an unchecked README feature incidentally while working on an
  unrelated change.
- When verified behavior changes, update the README feature checklist or other
  relevant documentation. Do not mark a feature complete without evidence.
- Keep this file accurate when adding or removing architectural layers.

## Tests and verification

Use the existing test framework and layout:

- Add focused tests for new behavior and regressions, including error cases when
  diagnostics are part of the change.
- Follow the existing Check test style and register new suites in
  `test/test_runner.c`; a test file that is not registered does not run.
- Run `make run-tests` for the test suite and `make` for the compiler build.
  Report the commands actually run and their results.
- If a required tool or dependency is unavailable, say so rather than claiming
  verification. Do not hide failures or weaken tests to make them pass.

A change is ready for review when it is scoped, documented where needed, and
accompanied by relevant test results. In the pull request, explain the intent,
the main design choice, and any assumptions or remaining limitations.
