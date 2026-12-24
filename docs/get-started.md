# Get Started

## Overview

Fun is a statically-typed, C-transpiling language focused on performance
and clarity. The compiler emits readable C and relies on the system C
toolchain for linking and execution. It is self-hosted: the compiler and
its language server are themselves written in Fun and compile themselves.

The language provides high-level default numerics (`num`, `dec`),
fixed-width scalar types (`i32`, `u64`, `f32`, `f64`), and arbitrary-width
integers (`iN`, `uN`) so the same codebase can target ergonomic
application code and lower-level systems work, with practical concurrency
(virtual threads, channels, async/await) as a first-class part of the
language and standard library.

## Installation

Release assets are published as install bundles containing the compiler,
the standard library under `share/fun/`, and platform-specific install
assets.

- Windows releases are available as `.msi` installers and portable `.zip`
  archives, which preserve the same `bin/` and `share/fun/` layout as an
  installed release and include `README-portable.txt` with startup notes.
- Linux and macOS releases are tarballs with an `install.sh`/`uninstall.sh`
  pair. See Platforms & Compilers for the exact target matrix.

At runtime, the compiler discovers the standard library in this order:

1. `FUN_STDLIB_DIR`
2. `<exe>/../share/fun`
3. Common system install locations for the active platform

`std.c.*` modules are signature-only C interop definitions used for
typechecking and tooling; `std.*` modules without the `.c` namespace are
Fun-native standard library modules.

### Building from source

With a `fun` binary already on `PATH` (from a release, or a previous
build), rebuild the compiler and language server from this repository's
own source:

```sh
git clone https://github.com/omdxp/fun.git
cd fun
fun build
```

This reads `fun.toml` and produces `fun`/`fls` under `fun-out/bin/`.
Building with nothing installed at all needs a one-time bootstrap step
first; see `CONTRIBUTING.md` in the repository.

## Quickstart

Create `hello.fn`:

```fun
use std.c.io;

fun main(str[] args) {
  printf("Hello, World!\n");
}
```

Run it:

```sh
fun -in hello.fn
```

`fun -in file.fn` compiles and runs a Fun program in one step, with
nothing else needed for a single-file script.

## Starting a project with `fun init`

For anything beyond a single script, `fun init [lib|exe|mix]` scaffolds a
real project: a `fun.toml` manifest, a `src/` directory with a starter
file, and a `.gitignore`, all in the current directory.

```sh
mkdir myproject && cd myproject
fun init
```

`kind` picks what gets scaffolded (`exe` is the default if omitted):

| Kind | Creates |
|---|---|
| `exe` | `src/main.fn`, plus a `[[exe]]` target in `fun.toml` |
| `lib` | `src/lib.fn`, plus a `[lib]` entry in `fun.toml` |
| `mix` | Both of the above |

`fun init` refuses to run if a `fun.toml` already exists in the current
directory, so it never overwrites an existing project.

## The build manifest (`fun.toml`)

A manifest declares build targets, not an import graph: `use` already
does path-based module resolution, so `fun.toml` only needs to name which
entry file produces which binary.

```toml
[package]
name = "myproject"
version = "0.1.0"

[[exe]]
name = "myapp"
path = "src/main.fn"
```

- `version` is optional (defaults to `0.0.0`).
- The rest of `[package]` is optional too, and purely informational
  except `min_fun_version`:
  - `description`, `license`, `repository` - plain strings.
  - `authors = ["name <email>", ...]` - an array of strings.
  - `min_fun_version = "0.70.0"` - a plain `MAJOR.MINOR.PATCH` floor on
    the compiler itself. `fun build` compares it against the running
    `fun`'s own version and refuses to build (pointing at `fun
    upgrade`) when it's older than this, before anything else about
    the project is even looked at.
- An optional `[coverage]` table sets what `fun test -cover` enforces:
  `min = 80` (a percentage, decimals allowed) fails the run below it, and
  `exclude = ["examples", "scripts"]` leaves files or directories out of the
  report. See "Code Coverage" in the tooling guide.
- Multiple `[[exe]]` targets are supported (the Fun compiler's own
  `fun`/`fls` binaries are a real example, built from one manifest).
- A `[[shared]]` target (`name` and `path`, like `[[exe]]`) builds a
  shared library a program loads while it runs, into `fun-out/lib/`:
  `libNAME.dylib` on macOS, `libNAME.so` on Linux, `NAME.dll` on
  Windows (`std.dynlib.library_file_name` gives that name). The entry file's `pub fun`s are exported under their own names,
  and nothing else is; its globals are initialized as the library loads,
  since it has no `main`. A program loads it with `std.dynlib` and calls
  what it exports through a function type. Rebuilding it while the program
  runs, and reloading it once `std.fs.modified_time` shows it changed, is
  how game code is swapped in without restarting: keep the state the
  library works on in memory the program owns, pass it in, and copy the
  library to a fresh path before loading it, since Windows won't replace a
  DLL that's loaded and other systems may hand back the copy already open.

  ```toml
  [[exe]]
  name = "game"
  path = "src/main.fn"

  [[shared]]
  name = "gameplay"
  path = "src/gameplay.fn"
  ```

- A `[[wasm]]` target (`name` and `path`) builds a WebAssembly module a
  host program loads and runs, such as a sandboxed mod, into
  `fun-out/lib/NAME.wasm`. Its entry file's `pub fun`s are exported, and a
  function declared without a body is one the host provides. It builds
  with wasi-sdk; see "WebAssembly modules" in the platforms guide.

  ```toml
  [[wasm]]
  name = "coins"
  path = "src/coins.fn"
  ```

- A `[lib]` table (one `path`, no name) declares a library entry point:
  `fun build` compiles it to an object file under `fun-out/lib/` instead
  of a linked executable, with no `main` required. This is unrelated to
  sharing code with another project: nothing reads or links against a
  `[lib]` entry automatically, and a repo doesn't need one at all for
  `[deps]` below to pull source from it. `[lib]` is about what one
  project's own `fun build` produces; `[deps]` is about pulling another
  project's source in.
- Only a narrow TOML subset is supported: no multi-line or escaped
  strings, and nested tables only in the one-level inline-table form
  `[deps]` entries use below (`key = { a = "x", b = "y" }`); nothing
  deeper.

`fun build` reads `./fun.toml`, compiles every `[[exe]]`, `[[shared]]` and
`[[wasm]]` target, and installs executables under `fun-out/bin/` and shared
libraries and modules under `fun-out/lib/`. Naming targets builds just those: `fun build
gameplay` rebuilds one shared library in a moment, without relinking the
program that has it loaded. Unlike `fun -in file.fn`, nothing is run
afterward: `fun build` only ever compiles.

### `PACKAGE_NAME` and `PACKAGE_VERSION`

`fun build` (and `fun -in`/`fun test`/`fun fuzz` when a `fun.toml` is
present) makes the manifest's own `[package]` `name` and `version`
available inside the program itself, as two ordinary string constants:

```fun
use std.io;

fun main() {
  println(format("{str} v{str}", PACKAGE_NAME, PACKAGE_VERSION));
}
```

Neither is declared anywhere in source; the build injects them ahead
of the program's own declarations before type-checking. This is how
`fun`/`fls` themselves report a real version for `-version` without
reading `fun.toml` at runtime. `fls` mirrors this for hover, completion,
and go-to-definition too, so both names resolve and jump straight to
the manifest's own `name`/`version` line like any other declared
constant would.

### `TARGET_OS` and `TARGET_ARCH`

Every build, with a `fun.toml` or without, also names what the program
is built for, as two more string constants: `TARGET_OS` is `"windows"`,
`"macos"` or `"linux"` (`"wasm"` for the browser, `"none"` for a
freestanding build), and `TARGET_ARCH` is `"x86_64"`, `"aarch64"`, and so
on (`"wasm32"` for the browser), following `-arch`, `[build] arch` or the
C compiler's target when one is set. A program can name a file the way
the system it runs on does, or label what it ships with:

```fun
use std.io;
use std.string;

fun main() {
  str library = equals(TARGET_OS, "windows") ? "engine.dll" : "libengine.so";
  println(format("{str} on {str}/{str}", library, TARGET_OS, TARGET_ARCH));
}
```

A `-D TARGET_OS=...` given on the command line takes the place of the
built-in one.

## Native code and libraries (`[build]`)

A `[build]` table tells the C compiler and linker what the program needs
beyond its own generated C: a C library to link (SDL, raylib, a vendored
`.a`), extra C or assembly files, and raw flags. Every key is an
optional array of strings, and paths are relative to the project root.

```toml
[build]
sources = ["native/glue.c", "boot/start.S"]
include_dirs = ["vendor/include"]
lib_dirs = ["vendor/lib"]
links = ["SDL2", "m"]
cflags = ["-march=native"]
ldflags = ["-Wl,-rpath,vendor/lib"]
```

- `sources` are compiled and linked together with the program, so a
  file there can call into Fun code or be called from it. Every `pub`
  function of the program's own is kept in the build when there are
  `sources`, even one no Fun code calls, since native code can only reach
  it by name.
- `links` names libraries the way the linker does (`"SDL2"` links
  `-lSDL2`, or `SDL2.lib` with MSVC). Libraries and `ldflags` come after
  every source on the command line, so a static library's symbols always
  resolve.
- `cflags` come before the generated source, with `include_dirs`.
- These apply to every compile in the project: `fun build`, `fun -in`,
  `fun test`, and `fun fuzz`.
- `output = "object"` makes `fun build` compile every target, and every
  file in `sources`, to its own object under `fun-out/obj/`, for a
  project that links them in a separate step (a kernel with its own
  linker invocation, say). `fun build -obj` does the same for one build
  without changing `fun.toml`, and `fun -obj -in file.fn` does it for one
  file. Nothing is left out of an object as unused, since whatever links
  it may call any of its functions.
- `[build.macos]`, `[build.linux]` and `[build.windows]` take the same
  lists (and `os_main_thread` and `c_runtime`) for one OS, added after
  `[build]`'s own when building on it: a library's per-platform paths,
  or the system libraries only Windows links.
- `os_main_thread = true` runs `main` on the process's own first thread,
  which a windowing library on macOS needs. See Stack size in Platforms &
  Compilers.
- `c_runtime = "dll"` links the DLL C runtime instead of the static one
  when building with clang or `cl` on Windows, as most prebuilt Windows
  libraries expect. The program then needs the Visual C++ runtime
  installed to start. See Windows C runtime in Platforms & Compilers.
- `freestanding = true` builds for bare metal, and `arch = "x86_64"`
  names the CPU being built for when it isn't this machine's own. See
  Bare metal in Platforms & Compilers.
- Without a `fun.toml`, `FUN_LDFLAGS` adds linker arguments the same
  way, after every source, and `FUN_CC_ARGS` adds compiler arguments
  before it.

To call into a C library, declare each function without a body and each
struct as a compound with the same fields in the same order:

```fun
compound Vector2 {
  f32 x;
  f32 y;
}

fun vec2_add(Vector2 a, Vector2 b) Vector2;
fun run_frames(i32 n, fun(f32, raw*) void cb, raw* user) i32;
```

A Fun function can be passed wherever the C side takes a callback, as
`run_frames` does above.

## Dependencies (`[deps]`)

Fun shares libraries straight from git, no central package index to run
or trust. Add a dependency and use it:

```sh
fun add somejson -git https://github.com/user/somejson -tag v1.2.3
```

```fun
// fun:no-run
use deps.somejson.parser;
```

That writes a `[deps]` table in `fun.toml`, one inline table per
dependency, keyed by the name used in `use deps.<name>...`:

```toml
[deps]
somejson = { git = "https://github.com/user/somejson", tag = "v1.2.3" }
httpclient = { git = "https://github.com/other/repo", path = "libs/httpclient", branch = "main" }
privatelib = { git = "git@github.com:org/private-repo.git", tag = "latest", token_env = "GITHUB_TOKEN" }
```

- `git` is required; everything else is optional.
- `path` points at a subfolder inside the repo that itself acts as the
  dependency root, so a library doesn't need to live at the repo's own
  root, and the repo owner doesn't need to cooperate or declare
  anything special for that subfolder to work: any subfolder of any
  repo just works, decided entirely by the consumer's own manifest.
- Exactly one of `tag`, `branch`, or `rev` pins what's fetched. Omitting
  all three defaults to the highest semver-sorted tag, or the remote's
  default branch if it has no tags. `tag = "latest"` is equivalent to
  omitting it, spelled out for clarity.
- `token_env` names an environment variable holding a git credential
  for that one remote (a personal access token, for a private repo);
  the value is never written into `fun.toml`, `fun.lock`, or the
  checkout's own git config, and is passed to `git` only as a one-shot
  header on that fetch.
- `raw_flags = true` lets the dependency add raw compiler and linker
  flags (see Native settings below).

### Local dependencies

A dependency can also be a directory on this machine, with `path` and no
`git`: a library you're working on next to the program using it, or one
installed somewhere fixed.

```sh
fun add engine -path ../engine
```

```toml
[deps]
engine = { path = "../engine" }
```

`path` is relative to the `fun.toml` naming it, or absolute. Nothing is
fetched or pinned, so it takes no `tag`, `branch`, `rev` or `token_env`;
`fun.lock` records where it is, and every build reads it as it is on
disk. A local dependency's own local dependencies are found from its
own directory. A dependency fetched from git can't name a local one,
since the directory would be on whatever machine fetched it.

### Native settings

A dependency's own `[build]` and `[build.<os>]` settings (see Native
code and libraries) come with it: a library wrapping a C library links
that library into every program using it, with nothing to copy into the
program's own `fun.toml`.

- A dependency's relative `sources`, `include_dirs` and `lib_dirs` are
  found from its own root.
- Each source, directory and library is used once. Libraries keep their
  last place, after everything using them, as static libraries need.
- Any package asking for `os_main_thread` gets it, and every package
  naming a `c_runtime` must name the same one; a mismatch stops the
  build, naming both.
- `freestanding`, `arch` and `output` are the program's own.
- Raw `cflags` and `ldflags` can make the compiler or linker load and
  run code, so a dependency fetched from git may add them only when its
  entry in the program's own `[deps]` says `raw_flags = true` (`fun add
  ... -raw-flags`). Otherwise the build stops and says so. A local
  dependency's flags are always used.

Fetching shells out to the system `git`, so private repos work exactly
the way `git clone` already works for you: an SSH key in your agent for
`git@...` URLs, a credential helper for `https://...`, or `token_env`
for CI. There is no separate "registry" to authenticate against.

`fun build`/`test`/`fuzz` resolve and fetch any `[deps]` entry not
already cached automatically, no separate install step. Fetched
checkouts are cached once per machine
under `$FUN_DEPS_CACHE` (default `$HOME/.local/share/fun/deps`), keyed
by repo and resolved commit, shared across every project that pins the
same commit.

Fetching never checks whether the repo is actually a Fun project, or
that `path` points at anything real: `use` is already path-based with
no manifest involved, so a `[deps]` entry just clones the ref and lets
the ordinary `use` machinery find (or fail to find) files under it. A
wrong `path`, or a repo with no Fun code at all, fetches successfully
and only surfaces as a normal "import not found" error at the `use
deps.<name>...` line that needed it, naming the missing file.

### Transitive dependencies

A fetched dependency that has its own `fun.toml` with its own `[deps]`
gets those resolved too, automatically, flattened into your project's
own `fun.lock` and the same flat `use deps.<name>...` namespace - `use
deps.<name>` works for a transitive dependency exactly the way it works
for one you declared yourself. A `git`/`path`/spec conflict two
different sources have for the same name is caught for real: identical
declared pins (or pins that happen to resolve to the exact same commit)
dedupe silently, but two sources genuinely pinning different commits of
the same name is a hard build error naming both. Your project's own
`[deps]` always wins a same-name claim from somewhere deeper in the
graph, silently, no error - the fix for any transitive conflict is
adding your own `[deps]` entry for that name to pick a version yourself.

`fun build` prints one line per dependency actually fetched or updated
(nothing at all when everything's already cached), including which
dependency pulled in a transitive one, so a slow first build is never
silent about what it's doing.

### `fun.lock`

Resolving a `tag`/`branch` writes the exact commit it resolved to into
`fun.lock`, alongside the manifest:

```toml
[deps]
somejson = { git = "https://github.com/user/somejson", path = "", spec = "tag:v1.2.3", resolved_rev = "a1b2c3d4e5f6..." }
```

`resolved_rev` is what every build actually checks out, not `tag`/
`branch` read fresh each time: a `tag`/`branch` entry only re-resolves
on an explicit `fun deps update`, never implicitly, so nobody who
doesn't control your lockfile can silently swap out an already-locked
dependency's content. A `rev`-pinned entry never re-resolves, matching
the same guarantee a commit SHA already gives on its own.

```sh
fun deps update            # re-resolve every tag/branch entry
fun deps update somejson   # re-resolve just one
```

Commit `fun.lock` for a binary project, the same way you'd commit any
other lockfile; a library may leave that choice to whatever consumes it.

### Security

- Every `git` invocation goes through an argv array (never a shell), so
  classic shell-metacharacter injection is structurally impossible; `fun
  add`/manifest parsing still reject a `tag`/`branch`/`rev`/`name` value
  that looks like a flag (starts with `-`) or contains `..`, since a
  crafted ref value passed straight into `git clone --branch <ref>` is a
  known real attack against the git CLI itself.
- A fetched dependency's `path` is validated to never escape the
  checkout: no `../`, no leading `/`, no backslashes.
- `git` URLs are restricted to `https://`, `ssh://`/`git@`, and
  `file://`; anything else (`ext::`, `fd::`, and similar transport
  helpers with a history of local command execution via a crafted "URL")
  is rejected.
- A fetched dependency is source text, parsed and compiled the same as
  any other `use`. There is no build-script/install-hook concept at
  all, so a dependency never runs arbitrary code as a side effect of
  being fetched. Its `[build]` settings can add C sources, directories
  and libraries to the build, but raw compiler and linker flags, which
  can make those tools run code, only with `raw_flags = true` in your
  own `[deps]`.
- A git-based system has no central review or yank mechanism the way a
  hosted registry can. `fun.lock`'s pinned `resolved_rev` is the actual
  defense against a dependency's content silently changing out from
  under you; it does not vet the content itself.

## What's next

- **Language**: the full syntax, type system, and control flow.
- **Concurrency**: `async`/`await`, `fork`, and channels.
- **Tooling**: testing, fuzzing, formatting, the language server, editor
  setup, and the full CLI reference.
- **Platforms & Compilers**: C compiler selection, runtime backends, and
  what's supported where.
- **Std Library**: browse every standard library module and its
  documentation interactively.
- **Playground**: try Fun code directly in the browser.
