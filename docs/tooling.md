# Tooling

## Testing

```fun
use std.io;

fun add(num a, num b) num { ret a + b; }

test "add works" {
  assert add(2, 3) == 5, "expected 5";
}

fun main() {
  // Clicking Run here only runs main - an ordinary compile ignores
  // the test block above entirely (see below); use `fun test` to run it.
  println_fmt("add(2, 3)={num}", add(2, 3));
}
```

- **Declaration**: `test "description" { ... }` at the top level (like
  `fun`). The body reuses ordinary statement parsing, so `assert`,
  `panic`, `if`/`for`, etc. all just work inside. What `assert` and `panic`
  print is a `str`; `format` writes any other value into one.
- **Ignored by an ordinary compile**: `fun -in file.fn` never type-checks
  or emits `test` blocks at all, so a test referencing something broken
  doesn't stop the normal program from compiling.
- **Running tests**: `fun test <path>` (shorthand for `fun -in <path>
  -test`) compiles `test` blocks into a runner and runs it. Every plain
  `test` runs across a pool of worker threads sized to the CPU count,
  pulled from a shared queue rather than a fixed split, printing `test:
  <name> ... PASS`/`FAIL` as each one completes (in completion order, not
  declaration order) and a `N/N tests passed` summary at the end. Prefix
  a test with `sequential` (`sequential test "description" { ... }`) to
  opt it out of that pool - it then runs alone, before any other test in
  the file starts, for the rare case that can't tolerate a sibling
  running at the same time (a shared env var, a fixed file path, the
  process's working directory). An ordinary `test` is expected to be
  thread-safe on its own: independent state only, no shared mutable
  globals.
- **Filtering to one test**: `fun test <path> --"exact name"` (space
  omitted here only so this line reads as one code span; write it with a
  space in a real shell) runs just the matching test(s) instead of the
  whole file, what an editor's per-test Run/Debug button uses under the
  hood, needing no separate flag.
- **Running every test in a project**: `fun test` (no path) or `fun test
  <dir>` discovers every `.fn` file under that root declaring a `test`
  block and runs them across a pool of worker processes (default 8,
  override with the `FUN_TEST_JOBS` environment variable - `=1` for
  strictly one file at a time) pulling from a shared queue. Every file still gets its own compile pass and its own
  process, so one file's failure or crash can't take the rest of the run
  down with it. `fun test <file.fn>` compiles and runs just that one file.
- **What a run shows**: on a terminal, a live view: a bar with what's
  running now, and above it a line per file as it finishes, `✓` or `✗`
  with its test count and time. A failed test is named there with its
  message, where it failed and the source line. Off a terminal and in CI
  the lines are the same without the bar, colored in GitHub's and GitLab's
  logs. `-verbose` names every test. A single file's run through a pipe
  prints each test as `test: <name> ... PASS` for tools to read.

  ```text
    ✗ src/calc.fn  1 of 6 failed  912ms
        ✗ halves an odd number
          expected it rounded down
          src/calc.fn:14:3
            14 | assert half(5) == 3, "expected it rounded down";
    ✓ src/text.fn  9 tests  1.1s
  ```
- **Whose tests run**: a test binary runs only its own file's `test`
  blocks. The modules a file imports (including `[deps]` dependencies and
  the standard library) are compiled in for their code, but their tests
  are not run from the importer; a module's tests run when that module is
  tested itself. Directories named `fixtures` or ending in `_fixtures` are
  left out of a `fun test <dir>` scan, the same as for `fun lint`.
- **Failure semantics**: a failing `assert` prints its message, then the
  file, line and column it's at (`  at src/calc.fn:14:3`), as `panic` does
  in any program. Inside a test it is caught and
  reported as `FAIL`, it does NOT abort the run, so every other test
  still executes. `panic`, by contrast, still aborts the whole process
  outright (no per-test recovery for it yet), prefer `assert` over
  `panic` inside a test body for this reason.
- **Time-mocked tests**: `use std.mock_time;` provides a `Clock` shape
  implemented by `SystemClock` (the real clock) and `MockClock` (a fully
  controllable fake one, for tests). A function that needs "the current
  time" to be testable should accept a `Clock` parameter instead of
  calling `std.time`'s `now()` directly:

```fun
use std.io;
use std.mock_time;
use std.time;

fun is_expired(Clock c, Timestamp issued_at, num ttl_seconds) flag {
  ret diff_seconds(c.now().epoch, issued_at.epoch) >= ttl_seconds;
}

test "a token expires after its ttl" {
  MockClock clk = mock_clock_at(0);
  Timestamp issued = clk.now();
  assert !is_expired(&clk, issued, 60), "should not be expired yet";
  clk.advance(61); // instant, no real waiting
  assert is_expired(&clk, issued, 60), "should be expired now";
}

fun main() {
  MockClock clk = mock_clock_at(0);
  Timestamp issued = clk.now();
  println_fmt("expired at 0s? {flag}", is_expired(&clk, issued, 60));
  clk.advance(61);
  println_fmt("expired at 61s? {flag}", is_expired(&clk, issued, 60));
}
```

A concrete value always coerces to a shape-typed parameter by its address
(`&clk`), same as any other shape coercion.

## Code Coverage

`fun test` can measure which statements your tests run. Coverage is line
based: a line counts when a statement starts on it, and it is covered when
that statement ran at least once. Statements inside `test` and `fuzz` blocks
are not measured, only the code they exercise.

```text
fun test -cover                          # prints "coverage: 87.3% of statements"
fun test src -cover -cover-report lcov,cobertura,html
fun test -cover -cover-min 80            # exit 1 below 80%
fun test file.fn -cover                  # just that file's own tests
```

- `-cover` builds each test binary with a counter in front of every
  statement of your project's files (files under the current directory, not
  the standard library, dependencies, `fixtures` directories or `fun-out`),
  then merges the counts from every binary. A file no test touches still
  appears, at 0%. It needs no external tool, so it works the same with
  `clang`, `gcc` and `cl.exe` on Windows, macOS and Linux, and the counters
  are atomic, so parallel tests are counted correctly.
- **What is measured, and whose tests run.** A test binary runs only its
  own file's `test` blocks: the modules it imports (the standard library,
  `[deps]` dependencies, your other files) are compiled in for their code,
  but their tests are not run from the importer, so a dependency's tests
  never run from your project. Coverage follows the same line: only files
  under the project directory are measured. The standard library and
  `[deps]` checkouts live outside it (the installed stdlib directory and,
  by default, `~/.local/share/fun/deps`), so they never appear in a report,
  nor do `fixtures` / `*_fixtures` directories or `fun-out`. If you point
  `FUN_DEPS_CACHE` at a directory inside the project, that directory counts
  as project code and `fun test <dir>` will discover its tests, so list it
  in `[coverage] exclude`.
- The total is always printed as the one line `coverage: 87.3% of
  statements`. That is the form CI systems scrape: for GitLab, set the job's
  `coverage:` regex to `/coverage: (\d+(?:\.\d+)?)% of statements/`.
- `-cover-report <format[=path],...>` writes one or more reports, and implies
  `-cover`. Without `=path` each format goes to its default file:

  | Format | Default file | Read by |
  |---|---|---|
  | `lcov` | `lcov.info` | Codecov, Coveralls, SonarQube, `genhtml`, most editor extensions (for example Coverage Gutters) |
  | `cobertura` | `cobertura.xml` | GitLab merge-request line coloring, Jenkins, Azure DevOps |
  | `json` | `coverage.json` | editors and scripts; the totals plus every counted line with its hit count |
  | `html` | `coverage.html` | people; one self-contained page with each file's source shaded by coverage |
  | `text` | standard output | people; a per-file table and the total |

- `-cover-min <percent>` (`80`, `87.5`) makes the run exit 1 when total
  coverage is below it, for a CI gate.
- `-cover-exclude <path,...>` leaves files or directories out of the report
  (`-cover-exclude examples,scripts`).
- `allow no_cover, "reason";` right above a function (or `allow
  no_covers, "reason";` for the whole file) leaves just that one
  function, or every function in the file, out of the report - the
  same per-function grain `-warn-unused`'s own `allow`/`expect`
  directives already give warnings (see [Warning
  Controls](language.md#warning-controls)), for code that is
  genuinely unsafe to exercise from an automated test rather than
  merely inconvenient to. Unlike `-cover-exclude`, this is not a
  whole-file concession: the rest of the file still counts normally.

The minimum and the exclusions can live in `fun.toml`, so a bare
`fun test -cover` enforces them everywhere (on the command line, `-cover-min`
wins over the file, and `-cover-exclude` adds to it):

```toml
[coverage]
min = 80                       # or 87.5
exclude = ["examples", "scripts"]
```

A GitHub Actions job that uploads to Codecov (this project's own
`ci-dev.yml` does exactly this):

```yaml
- run: fun test -cover -cover-report lcov
- uses: codecov/codecov-action@v5
  with:
    token: ${{ secrets.CODECOV_TOKEN }}
    files: lcov.info
```

and a GitLab job that shows coverage on the merge request:

```yaml
test:
  script: fun test -cover -cover-report cobertura
  coverage: '/coverage: (\d+(?:\.\d+)?)% of statements/'
  artifacts:
    reports:
      coverage_report:
        coverage_format: cobertura
        path: cobertura.xml
```

## Memory Checker

`-memcheck` redirects every `malloc`/`calloc`/`realloc`/`free` in the
compiled program through a built-in, native-Fun checker, catching leaks,
double-frees, use-after-free, and buffer overflows, with no external
sanitizer and no change to your own source:

```text
fun -in file.fn -memcheck
fun test [<path>] -memcheck
```

- Each allocation gets its own guarded page(s): freeing one revokes
  access to the whole span forever rather than returning it to the
  system, so a later read or write through it faults immediately and
  deterministically, naming the real `.fn` file and line (both where it
  was allocated and, for a double-free or use-after-free, where it was
  first freed):

  ```text
  [memcheck] use-after-free: allocation #0 (16 bytes), allocated at main.fn:5, freed at main.fn:8
  [memcheck] double-free: allocation #0, 16 bytes, allocated at main.fn:5, already freed at main.fn:6, double-freed at main.fn:7
  [memcheck] buffer overflow: past the end of allocation #0 (16 bytes), allocated at main.fn:5
  [memcheck] buffer underflow: before the start of allocation #0 (16 bytes), allocated at main.fn:5
  ```

  A fault or a double-free aborts the process immediately (a nonzero,
  CI-visible exit). An overflow (writing past the end) is always caught,
  even by a single byte. An underflow (writing before the start) is
  caught too, but only past a page-rounding gap before the guard page -
  `mprotect` only works at whole-page granularity, so a non-page-sized
  allocation can be byte-precise against at most one of its two ends.
- Leak reporting (every allocation still live when the process exits) is
  **off by default**, including under `-test`: a short-lived process -
  every CLI invocation this compiler itself makes, and every `-test`
  binary - never has to free a transient allocation before it exits a
  moment later anyway, so treating that as a leak would flag ordinary,
  harmless code. Pass `-memcheck-leaks` alongside `-memcheck` to turn
  it back on for a program that's meant to run long enough that "still
  allocated when it finally exits" is a real bug (a long-running server
  or daemon):

  ```text
  fun -in server.fn -memcheck -memcheck-leaks
  ```

  ```text
  [memcheck] leak: allocation #0, 16 bytes, allocated at main.fn:5, never freed
  ```
- Works with any C compiler this project already supports (`clang`,
  `gcc`, `cl.exe`), on Windows, macOS and Linux.
- `fun test <path> -memcheck` runs the whole suite under this: every
  test file still compiles and runs in parallel with the others
  (`FUN_TEST_JOBS`), and each one's own test blocks run in parallel
  with each other too (`FUN_TEST_INTRA_JOBS`) - two independent layers
  of parallelism, both defaulting lower under `-memcheck` than they do
  otherwise, since guard-page `mmap`/`mprotect` makes every allocation
  markedly more expensive than a plain `malloc`, and both layers
  multiplying at full strength means a lot of concurrently expensive
  work at once. Override either explicitly to trade that back for
  speed on a machine that can take it:

  ```text
  FUN_TEST_JOBS=8 FUN_TEST_INTRA_JOBS=8 fun test . -memcheck
  ```

## Fuzzing

```fun
fuzz "parser never crashes on garbage input" (raw* data, num len) {
  parse_bytes(data, len);
}

fun main() {
  // Like a test block, a fuzz block is ignored by an ordinary compile;
  // Run here only runs main. Use `fun fuzz` to actually run the target.
}
```

- **Declaration**: `fuzz "description" (raw* data, num len) { ... }` at
  the top level. Parameters are written out explicitly, like an ordinary
  function's, but the TYPES are fixed by the fuzzing calling convention
  (`data` is always `raw*`, a byte buffer; `len` is always `num`, its
  length), so a declaration with any other shape is rejected.
- **Ignored by an ordinary compile or `fun test` run**: same reasoning as
  `test` blocks, a `fuzz` block is only type-checked/emitted in its own
  compile mode.
- **Running**: `fun fuzz <path> [<target>]` (shorthand for `fun -in
  <path> -fuzz [-fuzz-target <target>]`) compiles the named `fuzz` block
  (or the only one, if a file declares just one) into a single-purpose
  harness and runs it. The harness has no `main` of its own, a
  coverage-guided fuzzing engine's own driver supplies one, generating
  inputs, tracking which code paths each one reaches, and mutating
  toward inputs that explore new behavior. When it finds an input that
  crashes the harness, it saves that input so the crash can be
  reproduced and debugged afterward.
- **A crash is the point**: unlike `test`'s recovered `assert`, an
  `assert` (or a real memory error) inside a `fuzz` block crashes the
  process outright, that's the signal the engine is watching for.
- **Passing flags to the fuzzing engine itself**: everything after the
  `--` separator goes straight through to the compiled harness's own
  argv, the same passthrough every other Fun program already gets, no
  fuzz-specific wiring. This is how you control the engine's behavior (as
  opposed to `-fuzz-target`, which picks which Fun `fuzz` block gets
  built):

```sh
fun fuzz file.fn -- -max_total_time=30   # run for 30 seconds
fun fuzz file.fn -- -runs=10000          # run a fixed number of inputs
fun fuzz file.fn -- -max_len=256         # cap generated input size
fun fuzz file.fn -- corpus/              # persist/seed a corpus directory
```

These flags belong to the underlying engine, not to `fun` itself,
consult its own `-help=1` output (run the compiled harness directly with
that flag) for the full list.

- **Platform/toolchain caveat**: this needs a compiler whose toolchain
  bundles a coverage-guided fuzzing runtime. That's not guaranteed on
  every platform or default compiler install, notably, Xcode's bundled
  clang on macOS does NOT include it. `fun fuzz` tries `clang` first,
  then falls back to a couple of common non-default install locations
  (Homebrew's LLVM on macOS, versioned `clang-N` on Linux since the
  unversioned symlink isn't always installed, the official LLVM
  installer's default path on Windows) before giving up with a clear
  message.
- **`FUN_FUZZ_CC`**: point at a specific compiler if none of the
  automatic candidates work for you. Deliberately a SEPARATE variable
  from `FUN_CC` (the ordinary-build compiler override, see Platforms &
  Compilers), your normal build compiler (gcc, cl, ...) has nothing to do
  with whether it can ALSO do coverage-guided fuzzing, so `fun fuzz`
  never looks at `FUN_CC` at all; the two can safely be different
  compilers without stepping on each other.
- **If it compiles but hangs immediately on running**: some
  restricted/sandboxed/containerized environments hang during
  AddressSanitizer's own startup (its shadow-memory setup), independent
  of Fun or the fuzzing engine entirely. `FUN_FUZZ_NO_ASAN=1` drops just
  the memory-safety-detection half of the sanitizer flag, coverage-guided
  fuzzing still runs and still finds crashes/failed asserts, just without
  ASan's additional detection.
- **Windows is unverified**: everything above has been confirmed working
  on macOS (after the Homebrew-LLVM fallback) and is expected to work
  similarly on Linux, but there is no Windows machine to test on. Plain
  LLVM `clang.exe` (not `clang-cl.exe`, which isn't tried) should in
  principle accept the same flags, but whether the runtime is reliably
  bundled and the result actually runs correctly on Windows is genuinely
  unknown, treat it as "might work," not confirmed.
- **Running every fuzz target in a project**: `fun fuzz` (no path) or
  `fun fuzz <dir>` discovers every `.fn` file under that root declaring
  one or more `fuzz` targets and runs each for a short, bounded budget
  (`FUN_FUZZ_DEFAULT_SECONDS`, default 30s) instead of the open-ended
  campaign a single named target normally gets. This form is for a
  CI-style "did anything regress" sweep, not a real fuzzing session, a
  target that survives its whole budget with nothing found counts as
  clean, exactly like a target that stops early on its own. Because the
  fuzzing engine's own `-max_total_time` flag isn't reliable in every
  environment, the budget is enforced independently: a watchdog
  force-kills a target's process if it's still running when the budget
  elapses, and that alone is never treated as a failure (only an actual
  crash is). A target name only makes sense alongside one specific file,
  so this form never takes one; `fun fuzz <file.fn> [target]` keeps its
  existing open-ended single-target behavior.

## Formatting

- `fun -fmt -in file.fn` formats a file in place.
- `fun -fmt-all -in file.fn` formats local imports too (skips `std.*`).
- `fun -fmt-check-all` checks formatting across a file or tree without
  writing, exits non-zero if anything would change (useful in CI).
- `fun -fmt-diag -no-exec` formats and collects diagnostics in a single
  pass, avoiding two sequential compiler invocations.
- Asm block contents are preserved as raw text.
- What neighbouring lines have in common is lined up: the names of fields,
  and of parameters on lines of their own, the `=` of constants, enum
  values and a literal's fields, the `->` of one-line `fit` arms, and
  comments after code:

  ```fun
  pub compound Account {
    str           name; // as shown
    // Paid in, by month.
    Map<str, num> deposits;
    flag          open; // false once closed
  }
  ```

  A blank line or a change of indent starts new columns. A type or a name
  wider than 32 columns stands on its own instead of pushing the others
  out, and code is never moved past 100 columns.

## Linting

`fun lint [<path>]` reports every warning across a file or a whole tree in
one run, instead of one `fun -in file.fn -warn-unused` per file:

```text
$ fun lint examples/advanced
examples/advanced/unused_variable_warning.fn:12:7: warning[unused_variable]: unused variable 'value'
...

Warnings by kind:
  unused_function  3
  unused_variable  2
Files with warnings:
  examples/advanced/assert_with_message.fn  2
  ...
14 warnings in 13 of 75 files
```

- `<path>` is a `.fn` file or a directory, scanned recursively the same
  way `fun -fmt-check-all` scans one (default `.`). Directories named
  `fixtures` or ending in `_fixtures` are left out of a directory scan,
  since test inputs are often deliberately odd; a fixture named directly
  is always linted.
- Each file is analyzed the way `-warn-unused` does, warnings and unused
  declarations both, with its own `allow`/`expect` statements honored.
  Only what the file itself declares is reported, never what it imports.
  It does not typecheck or build anything: a type error is the compile's
  job, not the lint's.
- A file that does not parse is reported as an error and counted as
  "could not be analyzed", and the run carries on with the rest.
- `-summary` prints only the totals, without each warning.
- The exit code is 1 when there is any warning or any file that could
  not be analyzed, and 0 otherwise, so it can gate a CI job.

## API Reference

`fun doc [<path>]` writes an API reference from source: a Markdown page
for each module under `<path>` listing what it makes public, and an
index of the modules.

```text
$ fun doc src -out docs/api
wrote 12 modules' pages and an index to docs/api, 12 changed
```

- `<path>` is a `.fn` file or a directory, scanned the way `fun lint`
  scans one (default `.`). A module is named by its path under
  `<path>`, its directories joined by dots: `src/geometry/mesh.fn`
  under `src` is `geometry.mesh`, written to `geometry.mesh.md`.
- Each public item is listed in the order its file declares it: its
  declaration as written (a function's signature without its body, a
  compound, enum or shape whole but for private `_` fields, a constant
  without a value too long to read), then the `//` comment block
  directly above it. A type's public methods follow it.
- The page opens with the comment block the file starts with, and the
  index lists each module with that comment's first sentence. A module
  with nothing public gets no page.
- `-out <dir>` is where the pages go (default `docs/api`). Pages
  `fun doc` wrote before for modules since removed are deleted; any
  other file in the directory is left alone.
- `-check` writes nothing, lists the pages that would change, and exits
  1 if any would, so CI can keep a committed reference current.

## Binding a C Library

`fun bindgen <header.h>` reads a C header and writes Fun declarations for
it, so a shared library can be called without writing its bindings by
hand. Nothing links against the library when the program is built: the
generated loader opens it while the program runs.

```text
$ fun bindgen include/physics.h -out src/physics.fn -name Physics -prefix PHY_
```

- Numeric `#define`s become typed constants (`f32`, `f64`, `i32`, `u32`,
  `i64` or `u64`, from the literal's form and value). Include guards and
  macros that only stand for attributes or calling conventions are left
  out.
- An enum becomes an alias of `i32` and one constant per value, its
  values worked out (`1 << 2`, `A | B`, implicit increments). A value
  whose name starts with `_` is taken to be the header's own and left
  out.
- A struct becomes a compound with the same fields in the same order,
  arrays and function pointers included, so its layout matches. A
  struct that is only ever declared, never defined, becomes an alias of
  `raw`, used through pointers.
- A union becomes a compound whose storage is as wide and as aligned as
  its widest member, with a method per member returning a pointer to it:
  `*v.of.f64() = 2.5;`. Sizes are those of the 64-bit systems Fun runs
  on.
- A struct or union written inside another becomes a compound of its
  own, named for its parent and the field holding it (`Import_u` for
  `union { ... } u;` in `Import`); one with no field name is a field
  named for its place, `anon2`.
- A typedef becomes an alias; a function pointer or function type
  becomes a function type. A typedef of a pointer is written out as the
  pointer wherever it is used, since an alias can't be a pointer.
- A header's own `#include "name.h"`, found beside the header including
  it, is read in, each once; `<name.h>` includes are the system's and
  are left out.
- Every function becomes a field of one compound, named by `-name`
  (default: the header's file stem in CamelCase), with `-prefix` taken
  off each field's name. `<name>_load(path)` opens the library and
  looks up every function, failing on the first one it lacks;
  `<name>_close(lib)` closes it. With `-allow-missing`, a function the
  library lacks is left `nil` instead, for a library built with only
  some of what its header declares; test a field against `nil` before
  calling it.

```fun
use physics;

fun main() num {
  let loaded = physics_load("libphysics.so");
  if loaded.is_err() {
    println(loaded.unwrap_err());
    ret 1;
  }
  Physics* phy = loaded.unwrap();
  defer physics_close(phy);
  _ = phy.Init();
  ret 0;
}
```

- `#if`, `#ifdef` and the rest are evaluated, with `-D name=value`
  defining what the header tests; nothing else is predefined.
- `char*` is `str`, `void*` is `raw*`, `bool` is `flag`, `size_t` is `u64`
  and the fixed-width integer types are their Fun counterparts. `long`
  and `wchar_t` change size between platforms, so a header using them is
  rejected, naming the declaration.
- Functions taking variadic arguments are left out, each reported on
  stderr; a bit-field is an error, as is a union holding a type the
  header never defines. Functions defined in the header itself have no
  symbol to load and are skipped.
- The output is formatted, so it passes `fun -fmt-check-all` as written.

## The Language Server (`fls`)

`fls` is Fun's language server: diagnostics, formatting-aware workflows,
hover, completion, go-to-definition, and related editor features over
LSP.

- On save with format-on-save enabled, `fls` uses a single `fun -fmt-diag
  -no-exec` subprocess to format the file and collect diagnostics
  simultaneously, avoiding the cost of two sequential compiler
  invocations.
- When format-on-save is disabled, diagnostics use `fun -no-exec` under
  the hood.
- A 1500 ms debounce prevents redundant diagnostic subprocess launches
  when formatting already ran one on the same save event.

## VS Code Debug Experience

- **Run** and **Debug** code lenses appear above every `fun main(`
  declaration.
- **Run** compiles and runs the file in an integrated terminal.
- **Debug** performs a three-step build: `fun -g -no-exec -outf` then the
  C compiler with `-g`/`/Zi` then a native debugger launch.
- `-g` embeds `#line N "file.fn"` directives in the generated C so DWARF
  maps directly to Fun source lines.
- Breakpoints, call stack, and step-through work on `.fn` files without
  any manual configuration.
- Variable types are remapped from C (`int64_t`, `char*`, `bool`, ...) to
  Fun (`num`, `str`, `flag`, ...) via a DAP message tracker.
- Internal C boilerplate frames (`__fun_async_entry_*`, etc.) are marked
  secondary and collapsed in the call stack.
- Temp `.c` and compiled binary files are created in the OS temp
  directory and deleted automatically when the session ends.
- Debugger auto-detection order: `fun.debugger.type` setting, then
  CodeLLDB, then cpptools, then a platform default (CodeLLDB on
  macOS/Linux, cpptools on Windows).
- On Windows: tries `clang-cl` (DWARF, works with CodeLLDB) then `cl.exe`
  (CodeView, works with the cpptools MSVC engine).

## Other Editors

The official VS Code extension is published on the Visual Studio
Marketplace. A Zed extension (`editors/zed`) and a matching theme extension
(`editors/zed-theme`) live in the repository. Vim, Neovim, Emacs, JetBrains,
and Sublime setup notes are available in `editors/README.md`.

### Tests and coverage in the editor

In VS Code every `test` block appears in the Testing view with VS Code's own
gutter run, debug and coverage buttons. Running with coverage shades your
source green (ran) and red (never ran) and shows a percentage per file and in
total. Only lines that hold a statement are shaded, so blank lines, comments and
closing braces are left alone.

Other editors get the same information from the reports `fun test` writes: run
`fun test -cover -cover-report lcov` (or `cobertura`, `json`, `html`) and open
the file with that editor's coverage viewer. lcov (`lcov.info`) is the widest
supported format: the *Coverage Gutters* extension for VS Code,
`nvim-coverage` for Neovim and `cov` for Emacs read it directly, and Cobertura
XML is what most CI systems show.
`fun test -cover-report html` writes a single page anyone can open in a
browser. Running individual tests from a gutter button is only in the VS Code
extension so far.

GitHub Linguist has no native Fun grammar yet, so `.fn` files render as
plain text in the GitHub UI.

## CLI

```text
fun -in <input_file> [-out <output_file>] [-no-exec] [-outf] [-ast] [-g] [-warn-unused] [-warn-unused-lenient] [-D name=value] [-test] [-fuzz] [-fuzz-target <name>] [-memcheck] [-memcheck-leaks] [-help] [-version] [-- <program args>]
fun test <input_file>   (shorthand for `fun -in <input_file> -test`)
fun test [<dir>]        (runs every `test` block under <dir>, default '.'; aggregate summary)
fun test [<path>] -verbose   (names every test, not only the failed ones)
fun test [<path>] -cover [-cover-report <format[=path],...>] [-cover-min <pct>] [-cover-exclude <path,...>]
                         (measures code coverage, see Code Coverage)
fun test [<path>] -memcheck   (runs under the memory checker, see Memory Checker)
fun fuzz <input_file> [<target>]   (shorthand for `fun -in <input_file> -fuzz [-fuzz-target <target>]`)
fun fuzz [<dir>]        (runs every `fuzz` target under <dir> for FUN_FUZZ_DEFAULT_SECONDS each, default '.'/30s)
fun lint [<path>] [-summary]   (reports every warning under <path>, a file or directory, default '.')
fun doc [<path>] [-out <dir>] [-check]
                         (writes a Markdown API reference of <path>'s modules into <dir>, default docs/api, see API Reference)
fun bindgen <header.h> [-out <file.fn>] [-name <Name>] [-prefix <prefix>] [-D name=value]
                         (writes Fun bindings for a C header, see Binding a C Library)
fun build                (reads ./fun.toml, installs optimized binaries under fun-out/bin/)
fun init [lib|exe|mix]   (scaffolds fun.toml and src/, default exe, see Get Started)
fun add <name> -git <url> [-path <subfolder>] [-tag <ref> | -branch <ref> | -rev <sha>] [-token-env <VAR>] [-raw-flags]
fun add <name> -path <dir>
                         (adds or updates a [deps] entry in fun.toml, fetched from git or a local directory, see Get Started)
fun deps update [<name>] (re-resolves tag/branch [deps] entries and rewrites fun.lock)
fun upgrade [-check]    (downloads and installs the latest fun release over whatever's on PATH; -check only reports whether one exists)
```

- `-no-exec`/`-outf`/`-out` apply the same way under `-test`/`-fuzz`
  (both the single-file and `test`/`fuzz` subcommand forms) as they do
  for a plain compile: `-no-exec` stops right after writing the C file
  instead of also compiling and running it, `-out` names where it's
  written, and `-outf` (or naming `-out` at all) keeps it afterward
  instead of deleting it once compiled. This is what the VS Code
  extension's own Debug Test command relies on to get just the C file to
  compile and debug itself.
- `-warn-unused`/`-warn-unused-lenient` also apply under `-test`/`-fuzz`,
  both forms.

## Upgrading

`fun upgrade` finds whatever `fun` is currently first on `PATH`,
downloads the matching release asset for the host OS/architecture from
GitHub, and replaces both it and `fls` (and the bundled standard
library) in place - no reinstalling by hand. `fun upgrade -check` only
reports whether a newer release exists, without downloading anything.

On Windows, replacing a binary that's actively running can fail with
a sharing violation (the same reason `release.yml`'s own self-hosted
build copies a stage's binary aside before overwriting it) - if that
happens, `fun upgrade` prints the exact command to finish the swap by
hand once nothing still has the file open. A machine-wide install
under Program Files (the MSI installer's `-Scope Machine`) is left
alone entirely: `fun upgrade` would need elevation it doesn't have,
and overwriting those files in place regardless would desync the
MSI's own installed-file tracking from what's actually on disk -
download and run the latest `.msi` from the releases page instead.

A project can also require a minimum `fun` version itself, via
`min_fun_version` in `[package]` (see "The build manifest" in Get
Started) - `fun build` refuses to build an older compiler against it
and points at `fun upgrade`.

## Environment Variables

| Variable | Default | Purpose |
|---|---|---|
| `FUN_STDLIB_DIR` | `<exe>/../share/fun`, then a nearby `stdlib/` search, then a system path | Where the compiler looks for the standard library. |
| `FUN_DEPS_CACHE` | `$HOME/.local/share/fun/deps` | Where fetched `[deps]` checkouts are cached, keyed by repo and resolved commit; shared across every project on the machine. |
| `FUN_CC` | `cc` (`cl` on Windows) | Overrides the host C compiler used to build the generated C. |
| `FUN_CC_ARGS` | (none) | Extra space-separated flags appended to every C compiler invocation. `fun build` adds `-O2` (`/O2` for MSVC) itself unless `-g` is given or these flags already set an optimization level, so `FUN_CC_ARGS=-O0` gives an unoptimized build. `fun -in` and `fun test` compile unoptimized. |
| `FUN_SPLIT_C` | on | `fun build` splits a program whose C is over 1 MB into a header and a part for every 512 KB, as many as it has CPU cores up to 16, compiles the parts at once and links them, which on a large program builds several times faster. Each function and global is still defined once, so the program is the same. `0` builds the C as one file. |
| `FUN_FUZZ_CC` | `clang` (searched on `PATH` and common package-manager install paths) | Overrides the compiler used for `-fsanitize=fuzzer` builds under `fun fuzz`. |
| `FUN_FUZZ_DEFAULT_SECONDS` | `30` | Per-target wall-clock budget for `fun fuzz [dir]`'s directory-wide form. |
| `FUN_FUZZ_NO_ASAN` | off | Drops AddressSanitizer from fuzz builds (keeps just `-fsanitize=fuzzer`), for sandboxes where ASan's startup hangs. |
| `FUN_DEADLOCK_WATCHDOG_MS` | unarmed | Milliseconds a virtual thread may block before the concurrency runtime's watchdog warns about a likely deadlock. |
| `FUN_DEADLOCK_ABORT` | warn only | When set to `1`, the deadlock watchdog aborts the process instead of just warning. |
| `FUN_SCHED_MAX_WORKERS` | `4096` | Caps how many OS worker threads the virtual-thread scheduler may grow to under load. |
| `FUN_TEST_JOBS` | `8` (`4` on Windows, `2` under `-memcheck`) | How many test files `fun test [dir]` compiles and runs at once. `1` runs them strictly one at a time. Lower by default on Windows, where `cl.exe`'s heavier spawn cost makes both layers of parallelism running at once more likely to exhaust a resource-limited machine, and under `-memcheck`, where guard-page `mmap`/`mprotect` makes every allocation markedly more expensive. |
| `FUN_TEST_INTRA_JOBS` | CPU count (`2` on Windows, under `fun test [dir]`; half the CPU count under `-memcheck`) | Caps how many worker threads a single compiled test binary's own pool uses. Unset by default (full CPU count) for a directly-invoked `fun test file.fn`; `fun test [dir]` itself sets it to `2` on Windows for the same reason `FUN_TEST_JOBS` is lower there, unless already set. Under `-memcheck`, the compiled-in fallback itself is half the CPU count instead of the whole thing, for the same reason `FUN_TEST_JOBS` is lower there - paired with that `2`, it lands close to the real core count rather than well past it. |
| `FUN_TEST_TIMING` | off | When set, `fun test [dir]` also prints, per file, how long lowering to C, the C compiler and the test run each took, and a per-phase total at the end. |
| `FUN_RUNTIME_BACKEND` | auto-detected | Forces the concurrency runtime backend (`posix`/`windows`, or `1`/`2`), mainly for cross-backend testing. |
| `FUN_RUNTIME_OS` | auto-detected | Forces the OS family (`posix`/`unix`/`windows`) the runtime backend detection resolves to. |

## Standard Library, at a Glance

The Std Library tab documents every module interactively; this is a
quick orientation.

- `std.io`: file helpers + `print`/`println`/`print_num`/`print_dec`/
  `print_flag`, plus a `Sink` stream (`Sink.Stdout`/`Stderr`/`Stdin`/
  `File(File)`) with `write`/`try_write`/`flush` and
  `write_to`/`writeln_to` for writing, `read_line_max`/`read_bytes` for
  reading, and a `RotatingSink` (size-capped, generation-rolling file
  logger).
- `std.vec`, `std.map`, `std.set`: dynamic vectors, generic maps
  (`Map<K, V>`), and sets built on maps.
- `std.option`/`std.result`: generic `Option<T>` and `Result<T, E>`
  containers (`ok`/`err`/`err_kind`/`err_error` are fixed to `E = Error`;
  a custom `E` is constructed directly via `ret .Err(CustomKind.Variant);`).
  The postfix `expr?`/`expr!` operators unwrap either one and propagate
  `.None`/`.Err(e)` up automatically, and `expr?!(err)`/`expr!?` bridge
  between the two (an `Option` into a `Result`, or the reverse); see
  [Option/Result Propagation](#language?anchor=language-option/result-propagation) and
  [Cross-type propagation](#language?anchor=language-cross-type-propagation-/).
- `std.collections`: collection shapes (`len`/`is_empty`).
- `std.string`: string helpers. `utf8_decode(s, at, &next)` reads the
  codepoint starting at byte `at` and where the next one starts, standing
  in U+FFFD for malformed bytes, for walking text a character at a time.
- `std.channel`/`std.task`/`std.sync`: the concurrency primitives covered
  in [Concurrency](#concurrency).
- `std.runtime_backend`/`std.thread_runtime`/`std.sync_runtime` and their
  `*_backend_posix`/`*_backend_windows` modules: the backend-selection
  machinery covered in [Platforms & Compilers](#platforms).
- `std.fs`: files and directories; `read_binary`/`write_binary` read and
  write whole binary files as bytes, zeros included; `modified_time` says
  when a file last changed, so a program can reload what it watches;
  `rename_file` moves a file over another, so a file written beside its
  destination and moved into place is never read half written;
  `make_dir`/`remove_dir` make and remove one directory, `remove_dir`
  only an empty one; `walk_files` lists every file under a directory,
  sorted, and `copy_dir` copies one whole; `copy_file` and `copy_dir`
  keep each file's permission bits, which `file_mode`/`set_file_mode`
  read and set (on Windows only the owner's write bit, as read-only).
- `std.process`: running programs and reading their output, whole or a
  line at a time as it's written (`run_lines`); `exe_path`
  is the running program's own file, so it can find what ships beside
  it wherever it was started from, and `current_dir` the directory it
  runs in, which `set_current_dir` moves, for the programs it starts
  too.
- `std.base64`: `encode` bytes as base64 text and `decode` it back.
- `std.zlib`: `deflate`/`inflate` for raw DEFLATE data and
  `zlib_compress`/`zlib_decompress` for zlib streams (header and checksum
  checked on the way in), as PNG images, ZIP archives and HTTP bodies
  hold them, at levels 0 (stored) to 9 (smallest), plus the `adler32` and
  `crc32` checksums.
- `std.zip`: ZIP archives. `zip_create` starts one and `add_bytes`,
  `add_file`, `add_dir` and `add_tree` add to it, each file deflated
  unless that saves nothing, keeping its permission bits and when it
  last changed; `finish` writes its directory. `zip_open` reads one back:
  `entries` lists it, `read` gives a file's bytes checked against its
  CRC, and `extract` writes everything into a directory, refusing any
  name that would land outside it. Names are UTF-8, and archives past
  4 GB or 65,535 files use ZIP64.
- `std.json`: typed JSON via the `JsonValue` data enum (`Null`/`Bool`/
  `Num`/`Str`/`Array`/`Object`); `parse(str) -> Result<JsonValue>`,
  Option-returning accessors, and `to_string`/`stringify`.
- `std.toml`: typed TOML via `TomlValue`: strings, numbers, booleans,
  arrays (which may span lines) and inline tables. `parse_document` reads
  top-level keys, `[name]` sections and `[[name]]` entries; `get` with
  `as_int`/`as_float`/`as_num`/`as_str`/`as_bool`/`as_array` reads them;
  `set`, `add_table` and `add_array_table` build a document, and
  `stringify` writes it back, keys in the order they were set.
- `std.serde`: text-layer `to_string`/`from_string`, dispatching through
  `std.shapes`' generic `To<str>`/`From<str>`.
- `std.log`: structured logging (`LogLevel`, `LogFormat`, a `Logger`
  routed to any `std.io.Sink`, text or one-JSON-object-per-line output).
  Text is colored on a terminal and in CI logs; `with_color(.Never)` or
  `(.Always)` decides it instead.
- `std.term`: colors and styles for a terminal (`paint(.Green, "done")`,
  `style(.Red).bold().paint("failed")`), left out when the output is a file
  or a pipe or `NO_COLOR` is set, and kept in a GitHub or GitLab job, whose
  log shows them, or when `FORCE_COLOR` is set; `is_terminal`, `has_color`
  and `columns` say what the output is, and `use_utf8` has a Windows console
  show UTF-8.
- `std.shapes`: common shapes, `Sized`, `Display`, `Clearable`,
  `Iterator<T>`, and the generic conversion shapes `To<T>`/`From<T>`.
- `std.time`, `std.rand`, `std.math`, `std.path`, `std.net`, and more.
- `std.time`'s `monotonic_ns()` and `monotonic_seconds()` read a clock that
  only moves forward, whatever the time of day does: subtract two readings
  for how long passed, as timers, timeouts and frame clocks need.
- `std.simd`: portable 128-bit vectors (`F32x4`, `F64x2`, `I32x4`) with
  lane-wise operators, comparison masks and `select`, plus bulk
  `add_f32`/`mul_f32`/`scale_f32`/`sum_f32`/`dot_f32` over arrays. SSE2 on
  x86, NEON on ARM, plain loops elsewhere, with the same results on each.
- `std.bytes`: `ByteWriter` packs numbers, floats and strings into bytes
  (`put_u8`/`put_u16`/`put_u32`/`put_u64`, `put_f32`/`put_f64`,
  `put_bytes`, `put_str`, little-endian, with `_be` variants), and
  `ByteReader` reads them back in order. A read past the end returns 0 and
  marks the reader failed, so a parser checks `ok()` once at the end.
- `std.crypto`: hashing (`sha256`, `sha512`, streamed or one-shot),
  `hmac_sha256`, `random_bytes`, AES-256-GCM (`Aes256Gcm`) and Ed25519
  signing, over hex text; OpenSSL on macOS and Linux, Windows' own CNG on
  Windows (no Ed25519 there). For bytes that aren't text, such as network
  packets: `aes256gcm_key(key)` sets up an `AeadKey` once, whose `seal` and
  `open` encrypt and check bytes in place of hex; `x25519_generate` and
  `x25519_shared` agree on a secret over an open channel;
  `hmac_sha256_bytes` derives keys from it; and `random_fill` fills a
  buffer with secure random bytes.
- `std.dynlib`: loads shared libraries while a program runs:
  `library_open`/`library_open_any`, `symbol` to look up a function's
  address (convert it with `as fun(...) R` to call it), and `close`.
  `library_file_name("game")` is the file a library named `game` is on
  this system (`libgame.dylib`, `libgame.so` or `game.dll`).
  `dlopen` on macOS and Linux, `LoadLibrary` on Windows.
- `std.mock_time`: `Clock`/`SystemClock`/`MockClock`, see Testing above.
- `std.sys`: environment and process helpers (`env`/`env_or`/`set_env`/
  `clear_env`, `sys_exit`, `sys_abort`, `sys_system`).
- `std.net`: URL parsing and pure Fun TCP/HTTP helpers, cross-platform
  (POSIX sockets and Winsock2). UDP too: `udp_bind(port)` gives a
  `UdpSocket` whose `send_to(addr, data, len)` sends one datagram to a
  `NetAddr` (`net_addr(host, port)`), and whose `recv_from(buf, cap)`
  returns `Option<Datagram>` (its length and sender), nothing when none is
  waiting. `set_nonblocking(true)` makes a receive return at once, as a
  game loop wants, and `set_timeout(ms)` bounds a waiting one. Any socket,
  TCP included, can go non-blocking with `socket_set_nonblocking(fd, on)`;
  after a read or write fails, `socket_would_block()` says whether it only
  would have waited.
