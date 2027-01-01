# Language

## Source Structure

- **File extension**: `.fn`.
- **Statements** end with `;`.
- **Blocks** are delimited with `{}`.
- **Comments**: `//` single-line, `/* ... */` block.
- **Visibility**: prefix a declaration with `pub` to export it; without
  `pub` it is module-private. That covers functions, types, constants and
  global variables (`pub u8[256] table = [...];`, `pub Grid world;`).
- **Declaration order**: top-level declarations can appear in any order.
  A function can call a function, name a type, or read a global
  declared further down the same file.

### Documentation comments

A regular `//` comment immediately above a declaration becomes its
documentation, picked up by the website reference and by hover in the
language server. This applies to module summaries, public symbols,
compound fields, and shape members. Keep them short and
declaration-specific.

```fun
use std.io;

// Optional value container. Named Maybe here (not Option) only to avoid
// colliding with std.option's own Option<T> for this standalone example.
pub compound Maybe<T> {
  // True when a value is present.
  flag has;
  // Stored value.
  T    value;
}

// Value that can render itself as text. Named Renderable here (not
// Display) only to avoid colliding with std.shapes' own Display.
pub shape Renderable {
  // Produce a textual representation.
  to_string() str;
}

fun main() {
  Maybe<num> opt;
  opt.has = true;
  opt.value = 42;
  println_fmt("has={flag} value={num}", opt.has, opt.value);
}
```

## Types

| Fun type | C representation | Notes |
|---|---|---|
| `num` | `int64_t` | Signed 64-bit integer, the default integer type. |
| `dec` | `double` | 64-bit floating-point. A decimal literal keeps every digit it needs (`3.141592653589793`, `0.000000001`), written to the generated C so it reads back as exactly the same `double`. |
| `i8` / `u8` | `int8_t` / `uint8_t` | Fixed-width 8-bit integer. |
| `i16` / `u16` | `int16_t` / `uint16_t` | Fixed-width 16-bit integer. |
| `i32` / `u32` | `int32_t` / `uint32_t` | Fixed-width 32-bit integer. |
| `i64` / `u64` | `int64_t` / `uint64_t` | Fixed-width 64-bit integer. |
| `f32` | `float` | Fixed-width 32-bit float. |
| `f64` | `double` | Fixed-width 64-bit float. |
| `iN` / `uN` (arbitrary width) | Nearest standard container up to 128 bits, `_BitInt(N)`/`unsigned _BitInt(N)` past that | See Platforms & Compilers, compiler support past 128 bits varies. |
| `flag` | `bool` | Boolean. |
| `chr` | `char` | Character. |
| `str` | `char*` | Null-terminated string. |
| `raw` | `void` (`raw*` for `void*`) | Opaque type. |

An integer literal must fit the fixed-width type it initializes:
`u8 b = 300;` is a compile error. Write `300 as u8` to wrap it on
purpose (see Conversions below).

### Formatting values

`format`, `print_fmt`, and `println_fmt` (from `std.io`) fill `{}`
placeholders in order. A typed placeholder also checks its argument:
`{str}`, `{num}`, `{dec}`, `{flag}`, `{chr}`, `{ptr}`, and one per
fixed-width type (`{i8}` through `{u64}`, `{f32}`, `{f64}`). A `u64`
prints its full unsigned range.

```fun
use std.io;

fun main() {
  u8 level = 3;
  f32 speed = 2.5;
  println_fmt("level {u8} at {f32} m/s", level, speed);
}
```

### `nil`

The null pointer/string sentinel (a keyword; lowers to C `NULL`). It
coerces to any pointer type and to `str`, and compares with `==`/`!=`:
`num* p = nil;`, `if p == nil { ... }`, `Node{next = nil}`. No import is
needed, unlike the C macro `NULL`, which requires `use std.c.def;`.

### Raw strings

A backtick-delimited literal (`` `...` ``) needs no escaping at all: a
backslash or an embedded double-quote is just a literal byte.

```fun
use std.io;

fun main() {
  let path = `C:\Users\name\file.txt`;
  let msg = `she said "hi" and left`;
  println_fmt("path={str}", path);
  println_fmt("msg={str}", msg);
}
```

Two forms, both starting with a backtick, disambiguated purely by whether
you close it on the same line:

- **Inline**: closed by another backtick on the same line (as above).
- **Multi-line**: a backtick left unclosed before the line's newline
  starts a block. Each subsequent line that begins (after leading
  whitespace) with its own backtick contributes its own content, joined
  with a real newline byte, ending at the first line that doesn't:

```fun
use std.io;

fun main() {
  let sql =
    `SELECT *
    `FROM users
    `WHERE id = ?
  ;
  println_fmt("sql={str}", sql);
}
```

Trailing code that needs to sit on the same line as the last content line
can close the block explicitly instead: `` `WHERE id = ?`; ``.

A literal backtick is written as two (` `` `), the one escape a raw
string has. A single backtick still closes the string, so `` `` `` on its
own is the empty raw string, and content that is itself made of backticks
(a markdown fence, for one) is written by doubling each:

```fun
use std.io;

fun main() {
  let quoted = `a``b`;          // a`b
  let fence = ```````fun`;      // ```fun
  println_fmt("quoted={str}", quoted);
  println_fmt("fence={str}", fence);
}
```

### Comparisons

`==`, `!=`, `<`, `<=`, `>`, and `>=` compare numbers, characters, and
flags by value, and two `str` values by their contents, ordered byte by
byte. A `nil` string equals only another `nil` and orders before every
other string. Comparing a `str` with `nil` or `0` checks for null.

```fun
use std.io;

fun main() {
  str a = "apple";
  str b = "banana";
  println_fmt("{flag} {flag} {flag}", a < b, a == "apple", b >= "c");
}
```

Arrays, tuples, and compounds have no built-in comparison, and comparing
two is a compile error. A compound can define its own through operator
methods (`op_eq`, `op_lt`, ...; see
[Operator Overloading](#operator-overloading)). Pointers of any type
compare by address.

### Arrays

Array literals require uniform element types: `num[] arr = [1, 2, 3];`.
A literal of plain numbers takes the element type of the array it's
stored in or passed as, the way a single number does: `f32[4] c = [1, 0,
0, 1];`.
A literal written one element per line may end with a comma after the
last element, as a compound literal may.

A bracketed size makes it a fixed-size array instead: `num[3] c;` is a
real, inline, stack-allocated C array, not a pointer and not
`Vec<T>` (the separate, heap-backed, growable stdlib type) - a
compound holding one has no indirection to its own fields. It is a value
like any other: `num[3] d = c;`, `d = c;`, `Box{cells = c}` and passing
it to a `num[3]` parameter each copy the elements, so a function changing
its parameter leaves the caller's array alone.

```fun
use std.io;

compound Vec3 {
  num[3] c;
}

fun main() {
  Vec3 v;
  v.c[0] = 1;
  v.c[1] = 2;
  v.c[2] = 3;
  println_fmt("{num} {num} {num}", v.c[0], v.c[1], v.c[2]);
}
```

The size can be any expression, including a named `const`, and
brackets can repeat for a multi-dimensional array: `num[N][N] m;`.

`len` gives an array's size, which is known when the program is
compiled: written in brackets, or taken from the initializer of an array
written without one (`u8[] bytes = [1, 2];` holds two). An array
parameter written without a size has none to give, so `len` refuses it.

### Embedding files

`embed("path")` reads a file into the program when it's compiled, as a
`u8` array the size of the file; `embed_str("path")` reads it as a `str`.
The path is a string literal, written with forward slashes and relative
to the source file naming it, so the program carries the file with it
and needs nothing beside it when it runs. A file that's missing, or empty
for `embed`, is an error at the call.

```fun
use std.io;
use std.string;

const u8[] PALETTE  = embed("assets/palette.bin");
const str  GREETING = embed_str("assets/greeting.txt");

fun main() {
  print(GREETING);
  println_fmt("{num} bytes", len(PALETTE));
}
```

An array written with a size must match the file's
(`u8[6] p = embed("assets/palette.bin");`), and passing `embed(...)`
where a `u8*` is expected hands over the bytes without a copy. A file
embedded in several places is written into the program once.

### Pointers

Pointer depth is written `Type*`: `Node* next;`. Self-referential and
forward-declared types are supported.

`volatile` in front of a type makes every read and write through it reach
memory, in order, which a memory-mapped device register needs: `volatile
u32* uart = 0x10000000 as volatile u32*;`. It works on locals,
parameters, fields, globals, and conversion targets. A `let` copied from
a volatile pointer stays one (`let p = uart;` is a `volatile u32*`), while
a `let` copied from a volatile value is an ordinary value (`let v = *uart;`
is a plain `u32`).

### Conversions (`as`)

`value as T` converts a value explicitly. It binds tighter than any
binary operator and looser than a prefix one, so `p.x as i32 * 2` is
`(p.x as i32) * 2` and `&p as u64` converts `&p`.

- Any number converts to any other numeric type. A float truncates toward
  zero and a wider integer wraps (`300 as u8` is `44`).
- A plain enum converts to an integer and back (`Color.Blue as u8`). It
  goes wherever a number does without `as`, but a number, or a variant of
  another enum, becomes one only through `as` (`65 as Key`).
- A pointer converts to any other pointer type (`raw* r = p as raw*;`).
- A pointer and an integer convert into each other, for an address read
  from hardware or written to a register (`0xB8000 as u16*`).

Anything else, such as a compound or a data-carrying enum, is a compile
error.

```fun
use std.io;

compound Header {
  u32 magic;
}

fun main() {
  dec speed = 2.75;
  num whole = speed as num;
  Header h = Header{magic = 7};
  u64 addr = &h as u64;
  Header* back = addr as Header*;
  println_fmt("{num} {u32}", whole, back.magic);
}
```

### Tuples

`(T1, T2, ...)` groups two or more differently-typed values into one
real type, usable anywhere a type is: a variable's declared type, a
function parameter or return type, or a generic argument - with no
separate `compound` declaration needed.

```fun
use std.io;

fun min_max(num a, num b) (num, num) {
  if a < b {
    ret (a, b);
  }
  ret (b, a);
}

fun main() {
  (num, str) person = (30, "Ada");
  println_fmt("{num} {str}", person.0, person.1);

  let (low, high) = min_max(9, 3);
  println_fmt("{num} {num}", low, high);
}
```

- A tuple **literal** needs at least two comma-separated elements:
  `(1, "hi")`. A single parenthesized value (`(1)`) stays an ordinary
  grouped expression, not a one-element tuple.
- Read an element back **positionally** with `.0`, `.1`, and so on; an
  out-of-range index is a compile-time error. A tuple-of-tuples chains
  directly - `t.0.1` reads element `1` of `t`'s own element `0` - even
  though `0.1` would otherwise lex as one decimal number: the compiler
  splits it back into two positional hops from the token's own raw
  source digits, not its parsed value, so a multi-digit chained index
  (`t.0.10`) still reads back correctly as element `10`, not `1`.
- **`let (a, b, c) = expr;`** destructures a tuple into individually-
  typed names in one step. `expr` is evaluated exactly once no matter
  how many names it destructures into, and each name must actually be
  used or it's an `unused_variable` warning like any other local
  (prefix with `_` to opt out, same convention as elsewhere).
- **`(T1, T2) (a, b) = expr;`** destructures with an explicit declared
  type instead of inferring one, the same way `dec x = 1;` declares a
  type rather than inferring it: each name gets its own declared
  element type, and `expr` must fit the declared type as a whole
  (numeric widening included), not just whatever it happens to infer to.
- **`for (a, b) : pairs { ... }`** destructures each element of a
  tuple-elemented iterable (`Vec<(K, V)>`) into its own names per
  iteration, the same way `let` destructures a plain tuple value;
  `for i, (a, b) :: pairs { ... }` also counts, binding `i` to each
  item's position.
- A tuple works as an ordinary generic argument (`Box<(num, str)>`) and
  as an ordinary type alias's own body - see [Type Aliases](#language?anchor=language-type-aliases)
  for the `als Args = (num, str);` pattern this enables with generic
  aliases.
- **`fit`** matches a tuple subject structurally: `(0, y) -> ...` matches
  when element `0` equals `0`, binding `y` to element `1`. Each position
  is independent - a bare (non-`_`) identifier binds that position's own
  value, `_` matches without binding, and anything else (a literal, or
  any other expression) is a guard that position's own value must equal.
  A later branch is only reached when an earlier one's guard positions
  don't all match:
  ```fun
  use std.io;

  fun main() {
    (num, str) t = (0, "go");
    fit t {
      (0, s) -> { println_fmt("zero, {str}", s); }
      (n, s) -> { println_fmt("{num}, {str}", n, s); }
    }
  }
  ```

## Variables

Variables can be explicitly typed or inferred with `let`.

```fun
fun add(num a, num b) num {
  ret a + b;
}

fun main() {
  num x = 1;
  str name = "fun";
  let count = add(1, 2);
  _ = x;
  _ = name;
  _ = count;
}
```

### Type inference (`let`)

`let` always requires an initializer; the compiler infers the declared
type from the expression:

- Numeric literals infer `num` or `dec` depending on literal form:
  `1` -> `num`, `1.5` -> `dec`.
- `"text"` infers `str`, `'a'` infers `chr`, `true`/`false` infer `flag`.
- Array literals infer element type and become `T[]`: `[1, 2, 3]` ->
  `num[]`, `[Point{x = 1, y = 2}]` -> `Point[]`.
- Function calls infer the function's return type: `let p =
  make_point(1, 2);` -> `Point`.
- Member access uses the receiver's type: `let x = p.x;` -> `num`.
- Indexing an array yields its element type: `let v = nums[i];` -> `num`
  when `nums` is `num[]`.
- If the expression mixes numeric types, inference prefers the wider
  category (`dec` over `num`).

```fun
// fun:no-run
compound Point { num x; num y; }

fun make_point(num x, num y) Point {
  ret Point{x = x, y = y};
}

fun main() {
  let n = 42;                // num
  let d = 3.5;               // dec
  let s = "hello";           // str
  let c = 'Z';               // chr
  let b = true;              // flag
  let nums = [1, 2, 3];      // num[]
  let p = make_point(1, 2);  // Point
  let x = p.x;               // num
  let px = nums[0];          // num
}
```

### Constants

`const` declares an immutable binding, at top level or local scope:
`const MAX = 10;` (inferred, like `let`) or `const num MAX = 10;`
(explicit type). Both forms always require an initializer. `pub const`
exports a top-level constant. Reassigning a `const` (directly or via a
compound-assignment operator like `+=`) is a compile-time typecheck
error, for both local and global constants:

```fun
const num MAX = 100;

fun main() {
  const local_max = MAX;
  MAX = 200;        // error: cannot assign to const 'MAX'
  local_max += 1;    // error: cannot assign to const 'local_max'
}
```

## Enums

```fun
enum Color { Red, Green, Blue }

fun main() {
  Color c = .Red;
  _ = c;
}
```

- **Longhand access**: `Color.Red` (works even if the enum is declared
  later in the file).
- **Shorthand access**: `.Red` (contextual; the expected enum type must
  be known from assignment, argument, or `fit`).
- **Function arguments**: `fun takes(Color c) { ... }` called as
  `takes(.Blue);`.
- **Pattern matching**: `fit c { .Red -> { ... }, .Green -> { ... }, _ ->
  { ... } }`, or the longhand form `Color.Red -> { ... }`.
- **Exhaustiveness**: missing enum variants in `fit` may emit
  `fit_non_exhaustive`; redundant branches or catch-alls may emit
  `fit_unreachable_branch`.

### Data-carrying enums (sum types / tagged unions)

A variant may carry a positional payload, turning the enum into a tagged
union. An enum becomes a tagged union as soon as *any* variant has a
payload; payload-free variants still coexist.

```fun
use std.io;

compound Vec2 { num x; num y; }

enum Shape {
  Circle(num),          // primitive payload
  Rect(num, num),       // multiple payload fields
  At(Vec2),             // compound payload (by value)
  Empty,                // payload-free variant
}

fun area(Shape s) num {
  fit s {
    Shape.Circle(r) -> { ret r * r; }     // r binds the payload
    Shape.Rect(w, h) -> { ret w * h; }     // w, h bind the payload
    Shape.At(p) -> { ret p.x + p.y; }      // p is the compound payload
    Shape.Empty -> { ret 0; }
  }
  ret -1;
}

fun main() {
  Shape s = .Circle(5);   // shorthand construction
  println_fmt("circle area={num}", area(s));

  Shape t = .At(Vec2{x = 3, y = 4});  // compound payload, by value
  println_fmt("at area={num}", area(t));
}
```

- A payload is a parenthesized, comma-separated list of types. Payloads
  can be primitives, compounds (by value), or monomorphized generic
  instances (`Boxed(Box<num>)`).
- Construction: longhand `Shape.Circle(5)`, shorthand `.Circle(5)` when
  the expected type is known, or `Shape.Empty` for a payload-free
  variant.
- Pattern matching destructures the payload into locals visible in the
  arm body; a `_ -> { ... }` catch-all covers the remaining variants.
- A tagged-union enum lowers to a C `struct { Enum_tag tag; union { ...
  } payload; }`; payload-free (plain) enums keep the classic C `enum`
  lowering.
- The same `fit_non_exhaustive` check applies: cover every variant or add
  a `_` catch-all.
- A tagged-union enum has no `==` or `!=`: it is a struct in the generated C,
  and comparing two is a compile error that points at `fit`, the way to ask
  which variant a value is. A plain enum (no payloads) still compares with
  `==`, and a pointer to a tagged-union enum compares against `nil`.
- Any variant, payload-carrying or not, may declare its own explicit
  discriminant (`Ok = 200, NotFound = 404, Unknown(num) = -1`) - useful
  when the numbers mean something (a wire status code) rather than being
  arbitrary. A variant with no explicit value keeps the next ordinal
  after the previous one, same as a plain enum. Read any enum's own
  discriminant back with `.tag_value() num`, a builtin available on every
  enum (plain or tagged-union) with no `impl` of its own needed:

  ```fun
  // fun:no-run
  enum HttpStatus { Ok = 200, NotFound = 404, Unknown(num) = -1 }

  fun code(HttpStatus s) num {
    fit s {
      .Unknown(c) -> { ret c; }
      _ -> { ret s.tag_value(); }
    }
  }
  ```

### Option/Result Propagation

Sugar over `std.option`/`std.result`, replacing the repeated
check-then-unwrap shape with a single postfix operator:

```fun
// fun:no-run
use std.option;
use std.result;

fun half(num x) Option<num> {
  if x % 2 == 1 { ret .None; }
  ret .Some(x / 2);
}

fun to_result(num x) Result<num, str> {
  if x < 0 { ret .Err("negative"); }
  ret .Ok(x);
}

fun combine(num x) Option<num> {
  num a = half(x)?;         // .None short-circuits: returns .None here
  ret .Some(a + 1);
}

fun combine_result(num x) Result<num, str> {
  num a = to_result(x)!;    // .Err(e) short-circuits: returns .Err(e) here
  ret .Ok(a + 1);
}
```

- `expr?` unwraps an `Option<T>`: `.Some(v)` evaluates to `v`; `.None`
  returns `.None` from the enclosing function immediately. The enclosing
  function must itself return `Option<...>`.
- `expr!` unwraps a `Result<T, E>`: `.Ok(v)` evaluates to `v`; `.Err(e)`
  returns `.Err(e)` from the enclosing function immediately. The
  enclosing function must return `Result<_, E>` with the exact same
  error type; there is no automatic conversion between error types.
- Both work anywhere an expression is legal, not just statement-final: a
  `let` initializer, a call argument, a chained access (`half(x)?.field`),
  nested inside another expression.
- A postfix propagation binds as tightly as a call, `.` or `[]`, so a
  prefix `*`, `-`, `!`, `~` or `&` applies to the propagated value:
  `*get(p)?` is `*(get(p)?)`. To propagate the dereferenced value
  instead, parenthesize: `(*opt_ptr)?`. `await` and a channel receive go
  the other way, propagating what they produce: `await f()?` is
  `(await f())?`.
- `foo()!=x` still lexes as the `!=` comparison operator (a space-free
  `!` immediately before `=` always folds), so it never means "propagate,
  then compare"; write `foo()! == x` if propagation was intended.
- This is pure sugar: the equivalent `if`/`ret` form still works
  everywhere and is what these operators expand to.
- A propagation can also be used directly as a `fit` subject
  (`fit expr? { ... }`/`fit expr! { ... }`), with no intermediate `let`
  needed:

  ```fun
  // fun:no-run
  fun describe(num x) Option<str> {
    fit half(x)? {
      0 -> { ret .Some("zero"); }
      _ -> { ret .Some("nonzero"); }
    }
  }
  ```

### Cross-type propagation: `?!`/`!?`

`?`/`!` only ever propagate a matching signal: an inner `.None` becomes
an outer `.None`, an inner `.Err(e)` becomes an outer `.Err(e)`. `?!`
and `!?` bridge the other direction, between `Option` and `Result`:

```fun
// fun:no-run
fun find(num x) Option<num> {
  if x > 0 { ret .Some(x); }
  ret .None;
}

fun combine(num x) Result<num, str> {
  num a = find(x)?!("not found");  // .None -> .Err("not found") here
  ret .Ok(a + 1);
}

fun parse(num x) Result<num, str> {
  if x > 0 { ret .Ok(x); }
  ret .Err("bad");
}

fun safe_parse(num x) Option<num> {
  num a = parse(x)!?;              // .Err(_) -> .None here, discarded
  ret .Some(a * 2);
}
```

- `expr?!(err)` unwraps an `Option<T>`: `.Some(v)` evaluates to `v`;
  `.None` returns `err` from the enclosing function immediately, wrapped
  in whatever shape it needs - `.Err(err)` if it returns `Result<_, E>`,
  or `.Some(err)` if it returns `Option<E>` (the error-channel
  convention where `.Some` carries the error and `.None` means success).
  `err` must be assignable to that slot's own type, the same
  no-conversion discipline `!` already has.
- `err` can be a bare enum-variant shorthand: it reads against the
  enclosing function's own error type, the same way `ret .Variant` reads
  against its return type.

  ```fun
  // fun:no-run
  enum LookupError { NotFound, Broken(num) }

  fun combine(num x) Result<num, LookupError> {
    num a = find(x)?!(.NotFound);      // .None -> .Err(.NotFound)
    num b = find(a)?!(.Broken(a));     // a payload variant works too
    ret .Ok(a + b);
  }
  ```
- `expr!?` unwraps a `Result<T, E>`: `.Ok(v)` evaluates to `v`; `.Err(_)`
  returns `.None` from the enclosing function immediately, discarding
  the error entirely. The enclosing function must return `Option<...>`;
  no relationship between its own generic argument and `E` is required,
  since `.None` carries no payload.
- Each operator asks for exactly what it structurally needs: `?!` takes
  an argument because conjuring an error value from nothing isn't
  possible; `!?` takes none because discarding one needs nothing.
  Reading order is mnemonic: `?!` starts Option-side and ends
  Result/error-shaped ("this is optional, missing means this error");
  `!?` starts Result-side and ends Option-shaped ("this can fail, I
  only care whether it worked").
- Same rules as `?`/`!`: pure sugar for the equivalent `if`/`ret` form,
  works anywhere an expression is legal (a `let` initializer, a call
  argument, a chained access, a `fit` subject), and both operators are
  their own single tokens - `expr?!(err)`/`expr!?` never collide with
  anything else, the way a space-free `!=` folds ahead of `?`/`!`.
- Either operator can be a `fit` subject, matching on the unwrapped
  value with no intermediate `let`:

  ```fun
  // fun:no-run
  fun label(num x) Result<str, LookupError> {
    fit find(x)?!(.NotFound) {
      0 -> { ret .Ok("zero"); }
      _ -> { ret .Ok("nonzero"); }
    }
  }

  fun label_opt(num x) Option<str> {
    fit parse(x)!? {
      0 -> { ret .Some("zero"); }
      _ -> { ret .Some("nonzero"); }
    }
  }
  ```

## Compounds & Shapes

Compounds are like C structs, and can have methods via `impl`.

```fun
compound Point {
  num x;
  num y;
}

fun main() {
  Point p;
  p.x = 1;
  p.y = 2;
}
```

### Packed compounds

`packed compound` lays its fields out with no padding between or after
them, for a layout fixed by hardware or a file format: a GDT or IDT
entry, a device descriptor, a network header. `packed` is only special
right before `compound`, so it stays an ordinary name everywhere else.

```fun
use std.io;

packed compound GdtEntry {
  u16 limit_low;
  u16 base_low;
  u8  base_mid;
  u8  access;
  u8  granularity;
  u8  base_high;
}

fun main() {
  println_fmt("{num} bytes", sizeof(GdtEntry));
}
```

A field of a packed compound may sit at an unaligned address, so taking
its address with `&` gives a pointer some CPUs can't read through
directly. Copy the field to a local first when that matters.

### Unions

`union` declares a type whose fields all share the same storage, as in
C: it is as large as its largest field and holds one of them at a time.
A literal sets exactly one field, and reading another reinterprets the
same bytes. `union` is only special as `union Name {`, so a method can
still be named `union` (as `Set.union` is). A union can be generic, and
`packed union` works like `packed compound`.

```fun
use std.io;

union Bits {
  f32 real;
  u32 bits;
}

fun main() {
  Bits b = Bits{real = 1.0};
  println_fmt("{u32}", b.bits);
}
```

### Alignment (`align(N)`)

`align(N)` makes something start at an address that is a multiple of `N`
bytes, a power of two: a page table, a DMA buffer, a cache-line-sized
counter. It goes in front of a compound or union (every value of the
type), a field, or a variable or constant, global or local.

```fun
use std.io;

align(64) compound Counter {
  u64 hits;
}

align(4096) u8[4096] page;

fun main() {
  align(16) u8[32] buffer;
  u64 page_addr = &page as u64;
  println_fmt("{num} {num}", sizeof(Counter), page_addr % 4096);
  _ = buffer;
}
```

### Private fields (leading `_`)

A compound field whose name begins with an underscore is
module-private: readable/writable only from code in the same module as
the compound's declaration (including its own `impl` methods via
`self._field`). Another module must go through public accessor methods.

```fun
use std.io;

compound Account {
  num id;          // public
  num _balance;    // private to this module
}
impl Account {
  pub balance() num { ret self._balance; }   // ok: same module
}
// In another module: `acc._balance` is rejected; `acc.balance()` works.

fun main() {
  Account acc;
  acc.id = 1;
  acc._balance = 100;
  println_fmt("balance={num}", acc.balance());
}
```

### Shapes (interfaces)

```fun
shape HasArea {
  area() num;
}

compound Square {
  num side;
}

impl Square as HasArea {
  area() num { ret self.side * self.side; }
}

fun main() {
  Square s;
  s.side = 4;
  num area = s.area();
  _ = area;
}
```

- Shape values can be used for dynamic dispatch, like trait objects. A
  shape value is built from a pointer to a type implementing it
  (`HasArea a = &sq;`), and a container of them works the same way:
  `Vec<HasArea> all; all.push(&sq);`. The shape value keeps pointing at
  `sq`, so `sq` must outlive it.
- Shape methods follow normal visibility rules: non-`pub` methods are
  callable inside the declaring module, but not from importing modules.
- Formatting with `{}` uses `Display.to_string()` only when that method
  is accessible at the call site. If `to_string()` is private in another
  module, formatting falls back to pointer-style output for that value.

### Implementations

```fun
use std.io;

shape HasArea {
  area() num;
}

compound Point {
  num x;
  num y;
}

compound Rectangle {
  num w;
  num h;
}

impl Point {
  translate(num dx, num dy) {
    self.x += dx;
    self.y += dy;
  }
}

impl Rectangle as HasArea {
  area() num { ret self.w * self.h; }
}

fun main() {
  Point p;
  p.x = 1;
  p.y = 2;
  p.translate(3, 4);

  Rectangle r;
  r.w = 3;
  r.h = 4;
  println_fmt("p=({num},{num}) area={num}", p.x, p.y, r.area());
}
```

A plain `impl Point { ... }` attaches methods to a compound directly;
`impl Rectangle as HasArea { ... }` implements a shape for it.

In every method `self` is a pointer to the receiver, whatever its type:
`self.x` reads a field through it, and `*self` is the receiver itself.
On an enum that's how a method reads or changes its variant:

```fun
use std.io;

enum Light { Red, Green }

impl Light {
  is_red() flag { ret *self == .Red; }
  flip() {
    fit *self {
      .Red -> { *self = .Green; }
      _ -> { *self = .Red; }
    }
  }
}

fun main() {
  Light l = .Red;
  l.flip();
  println_fmt("{str}", l.is_red() ? "red" : "green");
}
```

### Operator Overloading

An `impl` method with one of the following names is called for the
matching operator instead of being written as a `.method()` call:

| Operator | Method name | Operator | Method name |
| --- | --- | --- | --- |
| `+` | `op_add` | `==` | `op_eq` |
| `-` (binary) | `op_sub` | `!=` | `op_ne` |
| `*` | `op_mul` | `<` | `op_lt` |
| `/` | `op_div` | `<=` | `op_le` |
| `%` | `op_mod` | `>` | `op_gt` |
| `-` (unary) | `op_neg` | `>=` | `op_ge` |
| `!` (unary) | `op_not` | `[]` | `op_index` |
| | | `[]` (assign) | `op_index_set` |

```fun
use std.io;

compound Vec3 {
  num x;
  num y;
  num z;
}

impl Vec3 {
  op_add(Vec3 other) Vec3 {
    Vec3 r;
    r.x = self.x + other.x;
    r.y = self.y + other.y;
    r.z = self.z + other.z;
    ret r;
  }
  op_mul(num s) Vec3 {
    Vec3 r;
    r.x = self.x * s;
    r.y = self.y * s;
    r.z = self.z * s;
    ret r;
  }
}

compound Body {
  Vec3 pos;
  Vec3 vel;
}

impl Body {
  step() Vec3 {
    ret self.pos + self.vel;
  }
}

fun main() {
  Vec3 a; a.x = 1; a.y = 2; a.z = 3;
  Vec3 b; b.x = 10; b.y = 20; b.z = 30;
  // A chained expression and a field access used directly as an
  // operand both dispatch, not just a bare local.
  Vec3 sum = a * 2 + b;
  println_fmt("{num} {num} {num}", sum.x, sum.y, sum.z);

  Body body;
  body.pos.x = 1; body.pos.y = 1; body.pos.z = 1;
  body.vel.x = 5; body.vel.y = 5; body.vel.z = 5;
  Vec3 next = body.step();
  println_fmt("{num} {num} {num}", next.x, next.y, next.z);
}
```

- A binary operator's one declared parameter is the right-hand operand
  (taken by value, like any other method parameter); a unary `-`/`!`
  takes none. The result type is whatever the method declares.
- Inside a method, `self` is always a pointer to the receiver, whatever
  its type: a compound, an enum or anything else. Its fields read through
  it (`self.x`), but as an operand it's the pointer, so `self == nil` and
  `self == p` compare addresses. Write `*self` for the value: `*self * 2`,
  `other + *self`, `-*self`, `*self == .Sea`, `fit *self`, and
  `*self = .Plain` to change it. Comparing the pointer with a value is an
  error.
- There is no overloading *by parameter type* - a type gets exactly
  one `op_mul`, for instance, not one for `Vec3 * Vec3` and a separate
  one for `Vec3 * num`. This matches `impl`'s own existing rule (one
  method per name per type); pick whichever single operand type suits
  the type best.
- A mismatched operand is a real compile error naming the resolved
  method, the same as calling any other method with the wrong
  argument type.
- A type with no matching `impl` method keeps the operator's ordinary
  builtin meaning completely unchanged - this only ever adds a new
  capability, never changes what `+`/`==`/etc. already do on `num`,
  `str`, and every other type that doesn't define one.
- An operand can be a bare local, a chained operator expression
  (`a * 2 + b`), a field access (`self.pos + other.pos`, reaching
  across any number of `.`s), or an index/unary expression that
  itself dispatches (`p[0] + c`, `-a + b`) - these were all resolved
  through a bare local only before, but a chained/field/index/unary
  expression's own type is just as knowable without evaluating
  anything, so it dispatches too now. A compound literal
  (`Vec3{x = 1} + b`) and a call's own result (`get_vec3() + b`,
  `p.pos() + b`) dispatch as well, each evaluated exactly once. **A
  generic function's call result used directly still doesn't** (bind
  it to its own `let` first) - determining a generic call's return
  type can trigger instantiating it, a real side effect this
  speculative check (tried on every operator in the codebase,
  including deep inside stdlib generics that have nothing to do with
  operator overloading) can't risk.
- `[]` assignment (`a[i] = v`) dispatches to `op_index_set(index,
  value)` on a type with no real array/`Vec<T>` field, the write-side
  counterpart to `op_index`. A type with `op_index` but no
  `op_index_set` is a compile error naming the gap, rather than
  silently falling through to invalid C; a plain array/`Vec<T>` keeps
  its own builtin `[]=` meaning unchanged either way.

```fun
use std.io;

compound Grid {
  num a;
  num b;
  num c;
}

impl Grid {
  op_index(num i) num {
    if i == 0 { ret self.a; }
    if i == 1 { ret self.b; }
    ret self.c;
  }
  op_index_set(num i, num v) {
    if i == 0 { self.a = v; }
    elif i == 1 { self.b = v; }
    else { self.c = v; }
  }
}

fun main() {
  Grid g; g.a = 0; g.b = 0; g.c = 0;
  g[0] = 10; g[1] = 20; g[2] = 30;
  println_fmt("{num} {num} {num}", g[0], g[1], g[2]);
}
```

### Generics

Compounds, impls, and free functions can be generic: `compound Vec<T> {
... }`, `fun identity<T>(T x) T { ret x; }`. Use `Vec<num>` etc. where a
concrete instantiation is required.

Type parameters can be constrained with `:` and `|`, on impls, compounds,
and free functions alike:

```fun
use std.io;

// Named Accum here (not Vec) only to avoid colliding with std.vec's own
// Vec<T> for this standalone example; a real project would just use that.
compound Accum<T> {
  T[] data;
  num len;
}

impl Accum<T: num | dec> {
  pub sum(T zero) T {
    T out = zero;
    num i = 0;
    for i < self.len {
      out = out + self.data[i];
      i = i + 1;
    }
    ret out;
  }
}

fun identity<T: num | str>(T x) T {
  ret x;
}

fun main() {
  Accum<num> nums;
  nums.data = [1, 2, 3];
  nums.len = 3;
  println_fmt("sum={num} id={num}", nums.sum(0), identity(5));
}
```

This lets one body work for a fixed set of concrete types; the compiler
monomorphizes each concrete instantiation and rejects a call/instantiation
whose type argument isn't in the declared bound at compile time. A bound
alternative can also name a shape instead of a concrete type, checked by
"does this type implement it" rather than an exact match, or be a full type
expression like a generic instantiation (`T: User | Vec<num>`), not just a
bare identifier - a bound list is a union of concrete types, shapes, and
type expressions, mixed freely.

### Default type parameters

A trailing type parameter can have a default, written `= Type` after its
name (and after its bound, if it has one). A reference that leaves out
those trailing arguments gets them filled in:

```fun
use std.io;

enum Res<T, E = str> {
  Ok(T),
  Err(E),
}

compound Pair<A, B = A> {
  A a;
  B b;
}

fun half(num x) Res<num> {
  if x % 2 == 1 {
    ret .Err("odd");
  }
  ret .Ok(x / 2);
}

fun main() {
  Pair<num> same = Pair<num>{ a = 3, b = 4 };
  Pair<num, str> mixed = Pair<num, str>{ a = 1, b = "x" };
  println_fmt("{num} {str}", same.a + same.b, mixed.b);

  Res<num> r = half(4);  // E defaults to str
  fit r {
    .Ok(v) -> { println_fmt("half={num}", v); }
    .Err(e) -> { println_fmt("err={str}", e); }
  }
}
```

Here `Res<num>` means `Res<num, str>`, and `Pair<num>` means `Pair<num,
num>`: a default can name an earlier parameter, which stands for whatever
was written for it, so `Pair<num, str>` keeps its own second argument.

- Enums, compounds, shapes, aliases, generic functions and a method's own
  type parameters can all have defaults. An `impl`'s type parameters cannot,
  since they come from the type it implements, and an impl header must write
  every type argument of the type it names.
- Defaults are trailing: once a parameter has one, every later parameter
  must too (`<T = num, U>` is an error).
- A default may only name earlier parameters, never its own or a later one,
  and never the declaration it belongs to. A default that itself uses a type
  with defaults gets those filled in as well. Defaults that refer back to
  each other are reported instead of looping.
- Only a reference that writes at least one argument is filled in. Writing
  too few for a declaration whose remaining parameters have no default is an
  error naming how many it needs (`'Wide' expects at least 2 type arguments,
  found 1`).
- A generic function's parameter is usually inferred from its arguments, so
  its default only applies to a parameter nothing else pins down, such as
  one that appears only in the return type: `fun make<T = num>() Vec<T>`
  called as `make()` builds a `Vec<num>`, and `make<str>()` builds a
  `Vec<str>`.
- Filling happens before typechecking, so everything downstream sees the
  arguments as though they had been written out.
- The standard library uses this itself: `Result<T, E = Error>` in
  `std.result`, so `Result<num>` means `Result<num, Error>` and a custom
  error type is still written out (`Result<num, ParseErrorKind>`).

### Generic shapes

A shape can be generic too: `shape To<T> { to() T; }`, and `impl Point as
To<JsonValue> { pub to() JsonValue { ... } }` binds a concrete
instantiation.

- A concrete instantiation dispatches the same way a non-generic shape
  does: a direct method call (`p.to()`), or a shape-typed
  parameter/variable naming the same concrete instantiation
  (`fun to_json_value(To<JsonValue> value) JsonValue { ret value.to(); }`,
  called as `to_json_value(&p)`).
- Each concrete instantiation (`To<JsonValue>`, `To<num>`, ...) is its own
  shape identity: an `impl` binds one specific instantiation, and a
  shape-typed parameter/variable must name that same instantiation to
  dispatch.
- A still-generic reference to a shape's own type parameter (`impl
  Vec<T> as Iterator<T>`) is a different, symbolic binding that
  resolves through the enclosing type's own generic instantiation
  instead of naming one concrete type.

### Type Aliases

`als Name<T1, T2> = <type>;` names a reusable type expression, expanded
wherever it's referenced before typechecking ever runs - the compiler
never sees the alias name itself, only its fully-resolved body, so it's
never a textual macro: the underlying type is still fully enforced.

```fun
use std.io;

// A non-generic alias: just a shorter, more meaningful name.
als Meters = num;

// A generic alias whose body is a function type.
als Callback<A, R> = fun(A) R;

fun square(num x) num {
  ret x * x;
}

fun apply(Callback<num, num> cb, num x) num {
  ret cb(x);
}

// A bound-list alias: stands for a union of types, spliced into a
// generic constraint wherever it's referenced.
als Numeric = num | dec;

fun double<T: Numeric>(T x) T {
  ret x + x;
}

fun main() {
  Meters distance = 5;
  println_fmt("distance={num} applied={num} doubled={num}", distance, apply(square, 4), double(3));
}
```

- An alias can be `pub`, same as any other top-level declaration.
- An alias's own body can reference another alias (`als Top = Middle;`);
  a reference cycle among aliases is a compile-time error, not infinite
  recursion.
- **An alias's own body can never be a pointer type**
  (`als NodePtr = Node*;` is rejected, and so is a pointer-typed
  alternative in a bound-list alias's own body): the point of writing
  `Node* x;` is that the pointer is visible right there at the use site,
  not hidden behind a name that reads like an ordinary value. Applying a
  pointer at a *reference* to a non-pointer alias (`Meters* m;`) is
  unaffected - the pointer is still written explicitly there, exactly
  like any other type.
- A bound-list alias (the `a | b` form) can't itself be generic - it has
  no single instantiation site of its own the way an ordinary alias does.
- An alias's own body can name a shape (`als Drawable = HasArea;`), and
  dynamic dispatch through it works exactly like a plain shape-typed
  variable: `Drawable d = &square;` then `d.area()`. This is still a
  value type, not a pointer - `Drawable*` follows the same explicit-
  pointer-at-the-use-site rule as any other alias.
- An alias's own body can be a [tuple](#language?anchor=language-tuples) (`als Args = (num,
  str);`), and it's then an ordinary generic type parameter like any
  other: `als Callback<A, R> = fun(A) R;` plus `Callback<Args, str>`
  expands to `fun((num, str)) str` - no special-casing needed anywhere
  once tuples themselves exist.
- A type param written in parentheses in the alias's own declaration
  (`als Callback<(Args), Ret> = fun(Args) Ret;`) is a **spread** param:
  when it's bound to a tuple and fills a whole `fun(...)` parameter
  position in the alias's body, that tuple's own members spread into
  separate positional parameters instead of staying one tuple-struct
  parameter. `Callback<(num, dec, str), str>` expands to `fun(num, dec,
  str) str`, matching a hand-written variable-arity function signature.
  A bare (non-parenthesized) param bound to the same tuple stays a
  single tuple-struct parameter, as above - the parentheses at the
  declaration, not the argument's own shape, decide which.

## Functions

```fun
use std.io;

fun add(num a, num b) num {
  ret a + b;
}

fun main() {
  println_fmt("sum={num}", add(1, 2));
}
```

- No nested function declarations.
- `ret value;` returns from a function.
- Generic functions: `fun id<T>(T x) T { ret x; }`, type arguments
  inferred from call sites (`num v = id(1);`), through an array or a
  pointer too: `fun second<T>(T[2] pair) T` given `[7, 8]` returns a `num`.

### Default parameter values

A parameter may declare a default with `= expr`; a call that omits it
uses the default.

```fun
use std.io;

fun greet(str name, num times = 1, str sep = ", ") {
  println_fmt("name={str} times={num} sep={str}", name, times, sep);
}

fun main() {
  greet("a");           // times = 1, sep = ", "
  greet("a", 3);        // times = 3, sep = ", "
  greet("a", 3, "; ");  // all explicit
}
```

- **Trailing only**: defaulted parameters must come last, a required
  parameter cannot follow a defaulted one.
- **Self-contained defaults**: a default expression is evaluated at the
  call site, so it may not reference `self` or an earlier parameter (a
  constant, a global, `nil`, an enum variant, or another self-contained
  expression is fine).
- Works for free functions and methods, including generic, `async`, and
  pointer-receiver methods.

### Function values

`fun(T1, T2, ...) R` names the type of a function taking `T1, T2, ...`
and returning `R` (omit `R` for a `void` function). A function value is
written as a bare reference to a named function, and works as a
parameter, a local variable, a function's own return type, and a
compound field:

```fun
use std.io;

fun add(num a, num b) num { ret a + b; }
fun apply(num a, num b, fun(num, num) num cb) num { ret cb(a, b); }
fun get_op() fun(num, num) num { ret add; }

compound Ops {
  fun(num, num) num op;
}

fun main() {
  println_fmt("result={num}", apply(2, 3, add)); // 5

  fun(num, num) num f = get_op();
  println_fmt("result={num}", f(4, 5)); // 9

  Ops o = .{op = add};
  println_fmt("result={num}", o.op(6, 7)); // 13
}
```

A parameter that's an array is written the same way in the type,
`fun(f32[3]) f32` or `fun(num[], num) num`, its size a whole number or a
constant's name.

A function type also declares a global, and an array of function values
is written with the size after the type, the way any array is. A call
through one of its elements, or through a call that returns a function,
works in place:

```fun
use std.io;

als Handler = fun(num) num;

fun inc(num x) num { ret x + 1; }
fun dbl(num x) num { ret x * 2; }

fun(num) num fallback = inc;
Handler[2] table;

fun pick(num i) fun(num) num {
  if i == 0 {
    ret inc;
  }
  ret dbl;
}

fun main() {
  table[0] = fallback;
  table[1] = dbl;
  println_fmt("{num} {num} {num}", table[0](1), table[1](5), pick(1)(6)); // 2 10 12
}
```

Every call site is checked against the declared signature: arity, every
parameter type, and the return type must match. This holds whether the
function value is passed by name as an argument, called through a
parameter inside the function that received it, called through a
compound field or an array element, or returned by a call, and a generic
method's own type parameter (`Vec<T>`'s `T` in `sort_by(cmp)`) is
substituted with the receiver's real type first. Storing a function into a
`fun(...)` slot (a variable, an array element, a field, or a literal's
field) is checked the same way. A mismatch is a compile error, caught
before it can reach the C compiler.
`Vec<T>.sort_by(cmp)` takes a comparator typed `Comparator<T>`, an alias
`std.vec` exports for `closure(T, T) num` (negative when `a` sorts before
`b`, positive when after, 0 when equal). Since a plain function fits a
closure slot, `v.sort_by(by_name)` works as well as a closure capturing
what it compares against; see [Closures](#closures).

### Closures

Fun has no nested function declarations, but `fun(num a) R { ... }` is
also a closure literal: an anonymous value, written wherever an
expression is expected, that captures every outer local it reads by
value at the moment it's created:

```fun
use std.io;

fun main() {
  num x = 1;
  closure() void show = fun() {
    println_fmt("x={num}", x);
  };
  x = 99;
  show(); // prints "x=1" - the closure captured a snapshot, not a live alias
  show.free();
}
```

A closure's type is `closure(T1, T2) R`, written like a function type
with `closure` in place of `fun`. A closure literal takes parameters
the same way a function does, and a closure can be called any number
of times:

```fun
use std.io;

fun apply(closure(num) num f, num x) num {
  ret f(x);
}

fun twice(num x) num {
  ret x * 2;
}

fun main() {
  num base = 10;
  let add = fun(num n) num {
    ret n + base;
  };
  println_fmt("{num} {num}", apply(add, 1), apply(add, 2)); // 11 12
  println_fmt("{num}", apply(twice, 21)); // 42
  add.free();
}
```

The standard library takes closures where it takes a callback:

- `Vec<T>`: `sort_by(closure(T, T) num cmp)` (a stable merge sort),
  `each(closure(T) void f)`, `filter(closure(T) flag keep) Vec<T>`,
  `map<U>(closure(T) U f) Vec<U>`, `any`/`all(closure(T) flag pred)
  flag`, `find(closure(T) flag pred) Option<T>`, and `reduce<A>(A init,
  closure(A, T) A f) A`.
- `Map<K, V>`: `each(closure(K, V) void f)` and `filter(closure(K, V)
  flag keep) Map<K, V>`; `Set<T>` has the same two over its members.
- `Option<T>`: `filter(closure(T) flag keep) Option<T>` and
  `map<U>(closure(T) U f) Option<U>`.
- An `HttpRouter` route handler is a `closure(HttpServerRequest*)
  HttpServerResponse`, which the router frees in its own `free()`.

None of these free the closure they're given.

A plain function, or a `fun(...) R` value, fits wherever a closure of
the same signature is expected; it runs with nothing captured. The
reverse never holds: a closure carries what it captured alongside its
function, so it can't stand in for a plain `fun(...) R` parameter.
`let c = fun(num a) R { ... };` infers `closure(num) R`, so writing the
type is never required. A closure type works in a type alias
(`als Cmp<T> = closure(T, T) num;`), as a compound field, and with a
generic function's or method's type parameters, including one inferred
from what the closure returns (`fun convert<T, U>(closure(T) U f, T x)
U`).

#### Capturing by value and by reference

A name a closure reads is copied in when the closure is created, and
that copy belongs to the closure: writing it inside the body changes the
closure's own copy, which keeps its value from one call to the next,
while the variable outside is never touched. That is what lets a closure
keep state:

```fun
use std.io;

fun make_counter(num start) closure() num {
  num n = start;
  ret fun() num {
    n = n + 1;
    ret n;
  };
}

fun main() {
  let c = make_counter(0);
  num a = c();
  num b = c();
  println_fmt("{num} {num}", a, b); // 1 2
  c.free();
}
```

A capture list before the parameters names the variables the closure
reaches by reference instead, `&` before each one: reads and writes in
the body go to the variable itself, and any number can be listed.
Everything not listed is still copied in.

```fun
use std.io;

fun main() {
  num lo = 0;
  num hi = 10;
  let narrow = fun[&lo, &hi](num by) {
    lo = lo + by;
    hi = hi - by;
  };
  narrow(2);
  narrow(3);
  println_fmt("{num} {num}", lo, hi); // 5 5
  narrow.free();
}
```

Two closures listing the same variable see each other's writes. A
closure created inside another closure's body copies (or references) the
enclosing closure's own captured variable. Listing a top-level variable
is allowed and changes nothing: a closure reaches it directly anyway.

A by-reference capture points at a local of the function that created
the closure, so that closure must not outlive it. Returning it, or
handing it to `spawn`/`spawn_value`, is a compile error; storing it in a
field or adding it to a collection is the `escaping_ref_capture`
warning (below), since nothing checks how long that field or collection
lives.

What a closure captured lives on the heap until `c.free()` releases it,
once the closure is no longer called. Passing a closure to `spawn`
hands it to the new thread, which frees it after it runs.

#### `closure_captures_escaping_pointer`

A closure that captures a pointer to a local declared in the *same*
enclosing function is flagged when it escapes that function: returned,
assigned into a field, passed to a collection's `push`, `insert`, `put`,
`add` or `set`, or handed to `spawn`. There it can run after the
function has returned and the local is gone. A closure that only runs
while the function does, called directly or passed to a function that
calls it, is fine. Best-effort: it only catches a direct `&local`
assignment visible in the same function, not one that reaches the
capture through a helper function's return value, a struct field, or a
reassignment in a conditional branch. Capturing a pointer to something
heap-allocated, or a parameter handed in from outside, is never flagged.

#### `escaping_ref_capture`

A closure that captures a local by reference (`fun[&n]`) is flagged when
it's assigned into a field or passed to a collection's `push`, `insert`,
`put`, `add`, or `set`, where it can outlive the local it points at.
Returning or spawning one is already a compile error.
Best-effort, like the warning above: it follows a closure literal and the
locals it's bound to within one function.

See [Concurrency](concurrency.md) for `std.thread_spawn`'s `spawn`,
which runs a closure on a new OS thread.

### `missing_return`

A non-`void` function that can fall off the end without returning
triggers `missing_return`, always checked. The analysis is conservative:
a trailing `ret`, an exhaustive `if/elif/else` where every branch
returns, a `fit` with a default branch whose arms all return, and
infinite loops (`for {}`/`for true {}` with no `break`) all count as
returning.

## Control Flow

### If / Elif / Else

```fun
fun main() {
  num x = 1;
  if x > 0 {
    _ = x;
  } elif x == 0 {
    _ = x;
  } else {
    _ = x;
  }
}
```

A further condition is always `elif`; writing `else if` is an error that
says so.

### Ternary Conditional

`cond ? then : else` is a conditional expression, not a statement - it
produces a value, for use anywhere an expression can go:

```fun
use std.io;

fun main() {
  num x = 5;
  str size = x > 10 ? "big" : x > 0 ? "small" : "non-positive";
  println(size);
}
```

Both branches must share a type (the same rule an array literal's
elements already follow); the condition must be a `flag`. `?`/`:` chain
right-associatively, so `a ? b : c ? d : e` reads as `a ? b : (c ? d : e)`.

### For

- Array: `for item : arr { ... }`
- Indexed array: `for i, item :: arr { ... }`
- While-style (condition): `for i < len { ... }`
- Infinite loop: `for true { ... }`
- Everything else - a range, `Vec`, `Map`, `Set`, or any user-defined
  type - iterates through the `Iterator<T>` shape, below.

A raw C array (`num[] arr`) is the one special case: it iterates by
direct index, since it's a primitive language construct with no shape
impls of its own. Every other iterable dispatches structurally through
`Iterator<T>`.

Every name a loop binds has a type: an array's item is its element
type (a 2D array's item is one row), and an iterable's item is what its
`next()` yields. In the two-name form over an array, the first name is
always the index, even when the elements are pairs, and
`for (a, b) : pairs` destructures an array of tuples the same way it
does any tuple-yielding iterable. A range counts too:
`for i, x :: 5..8` binds `i` to 0, 1, 2 and `x` to 5, 6, 7. Walking a
single value (`for c : name` over a `str`, or over a number) is a
compile error.

#### Iterator\<T\>

```fun
// fun:no-run
pub shape Iterator<T> {
  next() Option<T>;
}
```

Any type implementing `Iterator<T>` directly works with `for` - no
`.iter()` indirection, no wrapper type. `for x : v { ... }` checks
whether `v`'s own type implements `Iterator<Elem>` and, if so, splices
that type's own `next()` body directly into the loop (full inlining,
not a per-element function call): a yielded `.Some(x)` becomes binding
the loop variable(s) and running the loop body; `.None` ends the loop.

`Range` (`for i : a..b { ... }`, needs `use std.range;`), `Vec<T>`,
`Map<K, V>` (`Iterator<(K, V)>`, yielding key/value pairs), and `Set<T>`
all implement `Iterator<T>` this way already; so does any type you write
yourself:

```fun
use std.option;

compound Countdown { num n; }

impl Countdown as Iterator<num> {
  pub next() Option<num> {
    if self.n <= 0 { ret .None; }
    self.n = self.n - 1;
    ret .Some(self.n + 1);
  }
}

fun main() {
  Countdown c = Countdown{n = 3};
  for x : c {
    // 3, 2, 1
  }
}
```

**Binding forms**, driven by the iterable's own `Elem` type (`T` in
`Iterator<T>`):

- One name (`for x : it { ... }`): `x` binds to `Elem` directly. For
  `Map`, that means the whole `(K, V)` pair.
- Two names (`for a, b :: it { ... }`): if `Elem` is itself a 2-tuple
  (as `Map`'s is), `a`/`b` bind to its two fields - this is how
  `for k, v :: someMap { ... }` gets a real key and value, not a pair.
  Otherwise, it enumerates: `a` is a running 0-based count, `b` is
  `Elem` - the same form arrays already use.
- Destructuring (`for (a, b) : it { ... }`): binds `Elem`'s own tuple
  fields by position, same arity/type rules as an ordinary `let`
  destructure. Works over any `Iterator` whose `Elem` is a tuple, not
  just `Map`.
- Counted destructuring (`for i, (a, b) :: it { ... }`): the same, with
  `i` a running 0-based count.

**Reentrancy**: a `for` loop always iterates a fresh copy of the value
it started from, never the caller's own variable - a type implementing
`Iterator<T>` directly typically needs a cursor field of its own (like
`Vec<T>`'s `__iter_pos`), and this copy-before-iterate rule is what lets
two independent loops over "the same" value, or one nested inside
another over the same value, not corrupt each other's position. Driving
`.next()` manually (outside a `for` loop) advances the real value's own
cursor directly, with no such protection - the same as calling any
other mutating method.

This style is common in the standard library (for example `std/string.fn`,
`std/net.fn`, and `std/fs.fn`).

#### Steppable\<T\> and StepRange\<T\>

`Range` (above) is fixed to `num`, backing the `a..b` syntax sugar - that
stays exactly as it is. For a range over any other ordered type (dates,
a custom counter, ...), implement `Steppable<T>` and use `StepRange<T>`
directly; there's no `..` syntax for it, only explicit construction.

```fun
// fun:no-run
pub shape Steppable<T> {
  succ() T;
  reached(T end) flag;
}
```

`Steppable<T>` is self-referential the same way `Iterator<T>` is:
`impl MyType as Steppable<MyType>` binds the shape's own `T` to the
implementing type itself, so `succ()` returns a real, concrete `MyType`
with no separate `Self` keyword needed.

```fun
use std.step_range;
use std.c.io;

compound Day { num n; }

impl Day as Steppable<Day> {
  pub succ() Day {
    Day d;
    d.n = self.n + 1;
    ret d;
  }
  pub reached(Day end) flag { ret self.n >= end.n; }
}

fun main() {
  Day start = Day{n = 1};
  Day end = Day{n = 5};
  for d : StepRange<Day>{start = start, end = end} {
    printf("day %lld\n", d.n); // day 1, day 2, day 3, day 4
  }
}
```

`StepRange<T: Steppable<T>>` implements `Iterator<T>` the same way `Range`
does, so every binding form and the reentrancy guarantee above apply to
it unchanged.

### Fit (pattern matching)

```fun
enum Color { Red, Green, Blue }

fun main() {
  Color c = .Red;
  fit c {
    .Red -> { _ = c; },
    .Green -> { _ = c; },
    _ -> { _ = c; }
  }
}
```

Missing variants may produce `fit_non_exhaustive` unless `_` is present.
See Enums above for `fit` over data-carrying (tagged-union) enums.

`fit` matches one subject at a time; it has no multi-value/tuple form. A
comma inside one arm's condition (`0, 1 -> { ... }`) is not that - it's
an OR of several patterns against the same single subject, and works the
same way for an enum's dot-shorthand (`.Red, .Blue -> { ... }`):

```fun
// fun:no-run
fun warm(Color c) flag {
  fit c {
    .Red, .Green -> { ret true; }
    .Blue        -> { ret false; }
  }
}
```

Each named alternative counts as its own arm for `fit_non_exhaustive`
purposes, so a comma-separated arm covering every remaining variant is
still exhaustive with no `_` needed. The comma form is restricted to
plain (non-destructuring) patterns - an alternative that binds a payload
(`.Circle(r), .Rect(w, h) -> { ... }`) isn't allowed, since the arm body
would need consistent bindings across every alternative.

To match on several values together, build a short combined key first and
`fit` on that:

```fun
// fun:no-run
str key = format("{chr}{chr}{chr}", a, b, c);
fit key {
  "str" -> { ... }
  "num" -> { ... }
  _     -> { ... }
}
```

which reads far more clearly than an `if a == .. && b == .. && c == ..
{ ... } elif ...` chain once there are more than two or three
combinations to cover.

### Fit over a shape: structural downcasting

`fit` can also recover the concrete type behind a shape-typed value,
dispatched at runtime through the same vtable an ordinary shape method
call already uses:

```fun
use std.io;

shape HasArea {
  area() num;
}

compound Circle {
  num radius;
}

compound Square {
  num side;
}

impl Circle as HasArea {
  area() num { ret self.radius * self.radius; }
}

impl Square as HasArea {
  area() num { ret self.side * self.side; }
}

fun describe(HasArea s) str {
  str out = "unknown shape";
  fit s {
    Circle(c) -> { out = format("circle, radius {num}", c.radius); }
    Square(sq) -> { out = format("square, side {num}", sq.side); }
    _ -> { }
  }
  ret out;
}

fun main() {
  Circle c;
  c.radius = 3;
  println(describe(&c));
}
```

- A downcast arm is written bare, with no leading dot: `Circle(c)`, not
  `.Circle(c)` - the dotted form is an enum-variant pattern, this is a
  different thing. `Circle` must be a real `impl Circle as HasArea { ...
  }` for the shape being matched, checked at compile time.
- Exactly one binding recovers the whole concrete value as a pointer
  (`c: Circle*` above), never a payload destructure - a shape isn't a
  tagged union, so there's nothing to pull apart field by field the way
  `.Circle(x, y, r)` would for a data-carrying enum variant.
- `fit_non_exhaustive` applies the same way it does for an enum: every
  type registered as implementing the shape *anywhere in the program*
  must be covered, or a catch-all `_` arm is required. Covering the same
  implementor twice reports `fit_unreachable_branch`.
- Ordinary shape method dispatch and this downcast use the same runtime
  representation, so there is no extra cost to make a value fit-able -
  a shape-typed value already carries a vtable pointer.
- A concrete instantiation of a generic implementor can be named too:
  `Box<num>(b) -> ...` against `impl Box<num> as Sized { ... }`, or
  `Wrapper<Circle>(w) -> ...` against `impl Wrapper<Circle> as Sized {
  ... }`.
- A bare generic name auto-resolves when it's unambiguous: `Box(b) ->
  ...` (no `<Args>`) works exactly like `Box<num>(b) -> ...` when
  `Box<num>` is the only instantiation of `Box` implementing the shape
  being matched. Two or more instantiations make the bare form
  ambiguous - write the generic arguments explicitly to pick one. An
  unbound generic itself is still rejected outright: `impl Box<T> as
  Sized { ... }` has no single concrete vtable to dispatch to at all, so
  there's no valid arm to write for it, bare or otherwise.

## Defer

- **Purpose**: run cleanup logic automatically when the current lexical
  scope exits.
- **Order**: LIFO (last `defer` runs first).
- **Forms**: expression (`defer close(fd);`) or block (`defer { log("done");
  cleanup(); }`).
- **Scope semantics**: a `defer` runs when the scope where it appears
  exits; function-scope defers run before `ret` and before implicit
  function end; loop-body defers run at the end of each iteration; on
  `continue`/`break`, defers in the current loop iteration run before
  control leaves it.

A bare block, `{ ... }` written as a statement, opens a scope of its own:
names declared in it end with it, and its defers run when it closes.

```fun
use std.io;

fun main() {
  {
    num x = 2;
    defer println("left the block");
    println_fmt("x={num}", x);
  }
  println("after the block");
}
```

## Inline Assembly

```fun
// fun:no-run
use std.io;

fun main() {
  num x = 21 + 21;
  num y = 0;

  // `volatile` comes before `arch`. This runs when compiled on an
  // aarch64 host; an x86_64 build would instead use:
  //   asm volatile arch x86_64 (out y: "=r" = y; in x: "r" = x; clobber "memory") {
  //     movq %[x], %[y]
  //   };
  asm volatile arch aarch64 (out y: "=r" = y; in x: "r" = x; clobber "memory") {
    mov %[y], %[x]
  };

  println_fmt("y={num}", y);
}
```

- **Block form**: `asm { ... };`. **String form**: `asm "...";` (use this
  for exact formatting/escapes).
- **Volatile**: `asm volatile { ... };` prevents reordering/elision.
- **Architecture guard**: `asm arch x86_64 { ... };` errors if the target
  arch mismatches. Supported names: `x86_64`/`amd64`, `x86`/`i386`,
  `aarch64`/`arm64`, `arm`. The target is the CPU being built for, which
  a cross build sets with `-arch` or `[build] arch` (see Target
  architecture in Platforms & Compilers).
- **Operands & clobbers**: reference named operands in templates with
  `%[name]`. Outputs come first, then inputs, then clobbers (GCC-style
  extended asm). In a block with operands, write registers with a single
  `%` (`mov %cr0, %[v]`): the compiler doubles it to the `%%cr0` C needs,
  leaving operands (`%[v]`, `%0`) and one-letter operand modifiers
  (`%w[v]`, `%b0`) as written.
- **File scope**: an `asm` block outside any function is emitted as it
  stands among the program's own declarations, for interrupt stubs, boot
  code, or section directives. It takes no `volatile` and no operands.

```fun
// fun:no-run
asm arch x86_64 {
  .global isr_stub
  isr_stub:
    iretq
};

fun read_cr0() u64 {
  u64 v = 0;
  asm volatile arch x86_64 (out v: "=r" = v) {
    mov %cr0, %[v]
  };
  ret v;
}
```
- Asm block contents are preserved as raw text (including whitespace and
  comments), and may hold any characters the assembler takes: a `\` in a
  macro argument, `@` in a section flag, an apostrophe in a `#` comment.
  Braces inside the body must balance. Fun does not validate assembly
  syntax inside asm blocks;
  correctness is decided by the downstream assembler/dialect (clang/GAS
  vs NASM, for example).

### Inline assembly pitfalls

- **ISA mismatch**: AArch64 register names (`x0`) will not assemble on
  x86_64. Guard by arch.
- **Operand order**: x86_64 uses `movq src, dst` (AT&T syntax) while
  AArch64 uses `mov dst, src`.
- **Missing size suffix**: x86_64 `mov` needs a size suffix
  (`movb`/`movw`/`movl`/`movq`).
- **Implicit clobbers**: if the asm touches memory not listed in
  operands, include `"memory"`.
- **Named receiver errors**: if you move values into locals via asm,
  ensure `out` targets are assigned to named locals.
- Example: `jmp $` may fail under clang/GAS inline asm; label form like
  `1: ... jmp 1b` is typically more portable in that pipeline.

## Imports & Modularity

- **Standard library**: `use std.c.io;` maps to C standard headers;
  `use std.string;` imports Fun-native stdlib modules.
- **Relative imports**: `use foo.bar;` is `foo/bar.fn` beside the
  importing file, and each `..` in front goes up a folder: `use
  ..foo.bar;` is `../foo/bar.fn`, `use ....foo.bar;` is
  `../../foo/bar.fn`.
- **Import alias**: `use mod1 as one;`, then call symbols as
  `one.some_fn()`.
- **Two modules with the same public name**: alias each and say which one
  is meant:

```fun
// file: mod1.fn
pub fun pick() num { ret 1; }

// file: mod2.fn
pub fun pick() num { ret 2; }

// file: main.fn
use std.io;
use mod1 as one;
use mod2 as two;

fun main() {
  num a = one.pick();
  num b = two.pick();
  println_fmt("a={num} b={num}", a, b);
}
```

- **Circular dependency detection**: the compiler detects and errors on
  circular imports.
- **Imports are transitive.** `use std.io;` alone also resolves every
  name `std.io`'s own imports declare (`std.c.io`'s `putchar`,
  `std.vec`'s `Vec<T>`, and so on), not just `std.io`'s direct public
  API. This is intentional: the whole `use`-connected graph is merged
  into one flat program before typecheck and codegen ever run, the
  same way a `#include`-based build sees everything a header
  transitively pulls in. There is no per-file "only what I directly
  imported" visibility boundary, and none is planned - it would mean
  giving every file its own scoped symbol table, a structural change
  disproportionate to the mild "completion offers a name I didn't
  import directly" symptom this currently produces.
- **A private (non-`pub`) top-level name belongs to its own file.** Two
  files can each declare a private function, compound, enum or shape
  with the same name, such as a `near` helper or a `World` type, and
  each file's code uses its own. In the generated C, an imported
  file's private name that another file also declares gets its file's
  name added (`near__clock`). A file's own private name also wins over a public
  one of the same name from another file.
- **A public name means the one a file imports.** Two modules can each
  declare a public `Color`, and a file that imports one of them uses that
  one, whatever the rest of the program imports. Where a file imports
  neither itself, the name means the one the fewest imports away. In the
  generated C, all but one get their file's name added (`Color__paint`).
- **A file that imports both has to say which it means.** `use paint as one;`
  and `use light as two;` make them `one.Color` and `two.Color`. With only
  one of them aliased, a plain `Color` is the other. With neither, using the
  name is an error.
- **A standard module the program doesn't import itself keeps out of its
  way.** `std.log` uses `std.term`, which declares a public `Color`; a
  program that uses `std.log` can still declare a `Color` of its own, and
  each side uses its own. The few names the compiler itself relies on, such
  as `Option`, `Vec` and `Error`, can't be declared again.

## C Interop

- **C macros**: ALL_CAPS identifiers (`NULL`, `INT_MAX`) are allowed if
  the right header is imported. One the C compiler doesn't know either,
  such as a misspelled Fun constant, is reported as an unknown identifier
  at the Fun line that uses it.
- **Direct mapping**: `use std.c.*;` maps to C headers (`stdio.h`,
  `limits.h`, etc.). Fun stdlib modules under `std.c.*` only declare
  signatures; C provides the implementations.
- **Printf formats**: `num` is `int64_t` in C. Use `PRId64` (from
  `<inttypes.h>`) or cast to `long long` with `%lld` when printing.
- **Names the generated C cannot accept** are rejected with a clear error
  instead of a C compiler failure far from the cause. None of these are
  special in Fun itself, but every declared name is emitted to C, so:
  - C's reserved words (`do`, `int`, `for`, `while`, `void`, ...) can't
    name a function, parameter, `let`/`const`/global variable, compound,
    enum, shape, field, type parameter, `fit` binding, or a `for` loop's
    item, index or destructured names.
  - Neither can a macro or type the always-included C headers declare:
    `NULL`, `EOF`, `bool`, `stdin`/`stdout`/`stderr`, `FILE`, `size_t`,
    `INT_MAX` and the other limit macros, `int64_t` and its relatives.
    Reading one from C stays fine (see C macros above); it is declaring a
    Fun name with that spelling that is rejected. Function-like macros such
    as `va_arg` are not affected.
  - A function with a body can't be named after a function the generated C
    already declares through `stdlib.h`, `string.h`, `stdio.h` or `ctype.h`
    (`div`, `abs`, `strlen`, `printf`, `toupper`, ...). Names from headers
    only included on demand, such as `math.h`, are reported as duplicate
    declarations when the program pulls them in.
  - A generic function's own name is exempt: it always monomorphizes with
    its concrete type arguments (`double<T>` becomes `double__num`,
    `double__dec`, ...), so it never reaches C bare -
    `fun double<T: num | dec>(T x) T { ret x + x; }` is fine. The
    `std.c.*` files, which mirror C's own names on purpose, are exempt too.

See Platforms & Compilers for C compiler selection and per-platform
behavior.

## Error Handling

- Type mismatches, undeclared symbols, duplicate declarations, missing
  imports, and incomplete shape implementations are compile errors.
- Pointer-return, `fit` exhaustiveness, redundant `fit` branches,
  unreachable statements, constant assertions, and optional unused-*
  diagnostics are emitted as warnings (see [Warning Controls](#language?anchor=language-warning-controls) below).

## Warning Controls

### Warning IDs

- `return_local_ptr`: returning the address of a local, an array literal,
  or an array the function itself declared with a size, all of which live
  on the function's own stack
- `fit_non_exhaustive`
- `fit_unreachable_branch`
- `unreachable_code`
- `assert_constant`
- `unused_variable` (with `-warn-unused`)
- `unused_import` (with `-warn-unused`)
- `unused_function` (with `-warn-unused`)
- `unused_compound` (with `-warn-unused`)
- `unused_type_alias` (with `-warn-unused`)
- `missing_return`: a non-`void` function/method that can reach the end
  of its body without returning a value. Always checked, not gated
  behind `-warn-unused`.
- `blocking_fork_deadlock` (with `-warn-unused`): a `WaitGroup` created
  with a literal `wait_group_new(0)` (whose internal signal buffer holds
  only one completion) is `done()`'d from tasks spawned by `fork` inside
  a loop; the producer can block before any receiver drains it. Size the
  WaitGroup to the task count.
- `shared_mutable_capture_race` (with `-warn-unused`): a mutable compound
  with no internal `Mutex`/`Channel` field is passed by `&` into a
  mutating `async fun` that is `fork`ed multiple times (e.g. in a loop),
  so several tasks mutate the same value without synchronization. Guard
  it with a `Mutex` or give each task its own copy. `Channel`/
  `WaitGroup` (self-synchronizing) are exempt.
- `closure_captures_escaping_pointer`: a closure capturing a pointer to a
  local of the same function escapes it; see [Closures](#language?anchor=language-closures).
- `escaping_ref_capture`: a closure capturing a local by reference is
  stored in a field or added to a collection; see
  [Closures](#language?anchor=language-closures).
- `integer_literal_out_of_range` (with `-warn-unused`): a compile-time
  integer literal cannot be represented in the declared arbitrary-width
  integer type, a value larger than the type's width (`u2 x = 5;`, `i6 y
  = 100;`), or a negative value assigned to an unsigned `uN` (`u8 z =
  -3;`).
- `channel_capacity_overflow` (with `-warn-unused`): more blocking sends
  are issued into a bounded channel than its capacity with no concurrent
  receiver, so the producer blocks forever (e.g. `let c =
  channel_new_cap(0, 1); c <- 1; c <- 2; c <- 3;`). Conservative: only
  fires when the capacity and the send count are statically known
  literals, the channel is never received-from, and no `fork` runs
  first.
- `no_cover`: not a detectable condition like every ID above it - a
  directive telling `fun test . -cover` to leave the next function (or,
  plural `no_covers`, the whole file) out of its report entirely, for
  code that is genuinely unsafe to exercise automatically (for
  instance, a test that would itself have to spawn a subprocess
  recursively running `fun build`, which can deadlock this project's
  own parallel test-runner scheduler). Valid only with `allow`, never
  `expect`: nothing ever reports it, so `expect` could never be
  satisfied.

### Control statements

- `allow <warning_id>, "reason";` suppresses the next emitted warning
  with that ID, then stops - a later occurrence of the same ID reports
  normally again.
- `allow <warning_id>s, "reason";` (the plural spelling of the same ID)
  suppresses every emitted warning with that ID for the rest of the
  file, not just the next one.
- `expect <warning_id>, "reason";` / `expect <warning_id>s, "reason";`
  follow the same singular/plural split, but compilation fails if that
  ID is never emitted at all.

`allow`/`expect` are statement directives that work inside function
bodies; `unused_variable`, `unused_import`, `unused_function`,
`unused_compound`, `unused_type_alias`, and `no_cover` may also be
controlled at module scope, anywhere before the imports/declarations
they cover. The
reason string is required and documents why the warning is being
allowed/expected. No warning ID needs a plural form registered by
hand: `unused_imports`, `unused_variables`, `fit_non_exhaustives`, and
so on all resolve automatically from the same ID's ordinary English
plural.

```fun
fun bad() num* {
  expect return_local_ptr, "tracked until allocator refactor";
  num x = 1;
  ret &x;
}

fun partial(flag x) {
  allow fit_non_exhaustive, "legacy branch set, cleanup pending";
  fit x {
    true -> { }
  }
}

fun noisy_helper() {
  // Every unused local in here is deliberate scaffolding, not just
  // the first one - the plural form covers the whole function.
  allow unused_variables, "scaffolding while wiring the real call sites";
  num a = 1;
  num b = 2;
}

fun main() {
  partial(true);
  num* p = bad();
  _ = p;
  noisy_helper();
}
```

See also:

- examples/advanced/warning_allow.fn
- examples/advanced/warning_expect.fn
- examples/advanced/warning_expect_plural.fn
- examples/advanced/return_local_ptr_allow.fn
- examples/advanced/unused_variable_warning.fn
- examples/advanced/unused_variable_allow.fn
- examples/advanced/unused_variable_expect.fn
- examples/advanced/unused_import_warning.fn
- examples/advanced/unused_import_allow.fn
- examples/advanced/unused_import_allow_plural.fn
- examples/advanced/unused_import_expect.fn
- examples/advanced/unused_function_warning.fn
- examples/advanced/unused_function_allow.fn
- examples/advanced/unused_function_expect.fn
- examples/advanced/unused_compound_warning.fn
- examples/advanced/unused_compound_allow.fn
- examples/advanced/unused_compound_expect.fn
- examples/advanced/unused_type_alias_warning.fn
- examples/advanced/unused_type_alias_allow.fn
- examples/advanced/unused_type_alias_expect.fn
- examples/advanced/fit_unreachable_branch_warning.fn
- examples/advanced/unreachable_code_warning.fn
- examples/advanced/assert_constant_warning.fn
- examples/error_cases/warning_expect_unmet.fn (expected compile failure)

## Example

```fun
use std.io;

compound Point { num x; num y; }

impl Point {
  translate(num dx, num dy) {
    self.x += dx;
    self.y += dy;
  }
}

fun main() {
  Point p;
  p.x = 1; p.y = 2;
  p.translate(3, 4);
  println_fmt("p=({num},{num})", p.x, p.y);
}
```

## Additional Features

- **Forward declarations**: compounds can reference each other
  regardless of order.
- **Self-referential types**: supported via pointers.
- **Exhaustive and non-exhaustive pattern matching**: with a `_` default
  branch.
- **CLI tooling**: compile, transpile, and run Fun code from the command
  line, see Tooling for the full reference.
