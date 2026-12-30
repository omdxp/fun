<!-- Written by `fun doc` from the source; edits here are overwritten. -->

# fmt

Source formatting.

Formatting works from the token stream rather than the parse tree, so
comments and blank lines survive: the lexer keeps both, and the
emitter decides spacing, indentation, and where lines break.

## FmtState

```fun
pub compound FmtState {
  StringBuilder   out;
  num             indent;
  flag            at_line_start;
  // True when a separator ended the line and the break has not been
  // written yet, which is what lets a trailing comment stay put.
  flag            force_break;
  // How many delimiters are still open, so a construct broken across
  // lines keeps its continuation lines indented under the line that
  // opened it.
  num             open_delims;
  // The line each still-open delimiter was opened on, innermost last,
  // and whether it's a plain grouping parenthesis, as opposed to a
  // call's, an index's or a literal's.
  Vec<num>        delim_lines;
  Vec<flag>       delim_grouping;
  // Extra indent levels for a line continuing constructs opened on
  // earlier lines: one per earlier line that still has one open.
  num             continuation;
  // Width already written on the current line, which is what a
  // decision about breaking a construct is measured against.
  num             col;
  // The indent the current line was written at.
  num             line_indent;
  // Lines written so far, and the line each still-open compound literal
  // opened on, so a literal whose fields went onto lines of their own
  // closes on a line of its own too.
  num             line_count;
  Vec<num>        literal_open_lines;
  // How many newlines have been seen since the last emitted token, so a
  // blank line in the source survives as a blank line.
  num             pending_newlines;
  flag            has_prev;
  Token           prev;
  // One entry per open brace, recording what it opened so its close
  // knows which context it ends.
  Vec<num>        brace_kinds;
  // How many generic argument lists are open.
  num             angle_depth;
  flag            in_fun_signature;
  flag            pending_decl_block;
  flag            pending_enum_block;
  // Depths of the bodies that hold only declarations, and of function
  // bodies, which together say whether a value expression can appear
  // here at all.
  num             decl_block_depth;
  num             enum_block_depth;
  num             function_body_depth;
  // How many `fit` statements' own arm lists are open.
  num             fit_block_depth;
  flag            pending_fit_block;
  // `function_body_depth`'s own value at the moment each still-open
  // fit's own body started, one entry per nesting level: a comma is
  // only one of an arm's own conditions, rather than one written
  // inside some arm's own body, when the two match - an arm's body
  // always opens at least one deeper.
  Vec<num>        fit_body_depth_at_start;
  // Whether the arm currently being written is long enough to need
  // each of its own conditions on its own line, decided once per arm
  // from a width measurement taken at its own first token.
  flag            fit_arm_wrap;
  // True once an over-long `||`/`&&` chain has wrapped, so its own
  // continuation lines indent under the statement that opened it (it
  // has no enclosing brace of its own to indent under, unlike a fit
  // arm's conditions or an enum's variants). Reset at the next
  // statement boundary.
  flag            bool_chain_wrap;
  // The same idea as `bool_chain_wrap`, for an over-long method chain
  // (`a.b().c().d()`): decided once, at the chain's own first
  // continuation dot (one right after a call's or index's own closing
  // `)`/`]`, not an ordinary field/method access straight off a
  // plain receiver), by measuring the whole remaining chain rather
  // than packing operands the way a bool chain fills each line -
  // every call in an over-long chain gets its own line, not as many
  // as fit. Reset at the next statement boundary.
  flag            method_chain_wrap;
  // One entry per currently-open `(`/`[`, pushed in lockstep with
  // `open_delims` so each nesting level can be asked for its own
  // answer independently: true when that opener is a call's own `(`
  // (not a grouping paren or an index's own `[`) whose argument list
  // doesn't fit inline, decided once, at the opener itself, by
  // measuring the whole argument list the same way `method_chain_
  // wrap` measures a chain's own remaining calls. One argument per
  // line, the same convention a hand-wrapped function declaration's
  // own over-long parameter list already uses throughout this
  // codebase - unlike a boolean chain or a fit arm's own conditions,
  // which pack as many as fit.
  Vec<flag>       call_arg_wrap;
  // `open_delims`'s own value at the moment each still-open non-
  // literal `{` (a function/decl/enum/fit body, one entry per nesting
  // level) started - a statement inside that body is never a
  // continuation of whatever call or condition the brace itself sits
  // inside (`spawn(fun() { stmt; })`'s own `stmt` is not a
  // continuation of `spawn(`'s still-open paren, even though it is
  // one), since the body's own indent already accounts for that
  // nesting on its own. Continuation only ever means delimiters opened
  // *since* the innermost such brace, so the formula below subtracts
  // this stack's own top rather than comparing `open_delims` to zero
  // outright.
  Vec<num>        open_delims_at_block;
  // True when the token just written was a prefix operator.
  flag            prev_unary;
  // A space owed to the previous token, written only if the line
  // continues rather than ending there.
  flag            pending_space;
  // The first word of the statement being written, which is what tells
  // a declaration's block from a compound literal.
  str             stmt_first;
  // True before the statement's first token has been written.
  flag            at_stmt_start;
  // True between the ``` markers of a fenced block in a doc comment,
  // where a comment body keeps the indentation it was written with.
  flag            in_doc_fence;
  // Where the text holds something that lines up with the lines around
  // it.
  Vec<ColumnMark> marks;
  // The token the current line starts with, and the tokens of the
  // declaration being written that belong in a column.
  num             line_first;
  Cells           cells;
}
```

What the emitter carries between tokens.

### FmtState.mark

```fun
pub mark(ColumnKind kind, num width, flag leads)
```

Marks the text just written, `width` bytes of it, as belonging in a
column.

### FmtState.mark_cell

```fun
pub mark_cell(num i, str text)
```

Marks token `i`, just written as `text`, if it belongs in a column.

### FmtState.inside

```fun
pub inside(num kind) flag
```

Whether the innermost open brace was opened by `kind`.

### FmtState.delims_in_block

```fun
pub delims_in_block() num
```

How many delimiters are open since the innermost block started.

### FmtState.write

```fun
pub write(str text)
```

Writes `text`, indenting first when it starts a line.

### FmtState.space

```fun
pub space()
```

### FmtState.open_delim

```fun
pub open_delim(flag grouping)
```

Records a delimiter opening on the current line, `grouping` when
it's a plain parenthesis around part of an expression.

### FmtState.only_grouping_open

```fun
pub only_grouping_open() flag
```

True when every delimiter still open inside the current block is a
grouping parenthesis, so an expression's own top level reaches here:
a chain written in parentheses is still the expression's, while one
in a call's arguments belongs to that call.

### FmtState.close_delim

```fun
pub close_delim()
```

### FmtState.nest_levels

```fun
pub nest_levels(num baseline, num closing) num
```

Continuation levels for a line inside the delimiters opened since
`baseline` were open, leaving out the innermost `closing` the line
starts by closing: one level per distinct line they were opened on,
so `f(a, g(` opened together still indents its arguments once.

### FmtState.closing_levels

```fun
pub closing_levels(num baseline, num opened_on) num
```

`nest_levels` for the line a closer starts, where `opened_on` is the
line the delimiter it closes opened on: any still open from that same
line indent nothing more, so `f(Point{` closes as `})` under `f`.

### FmtState.newline

```fun
pub newline()
```

### FmtState.flush_newlines

```fun
pub flush_newlines()
```

Ends the current line, keeping at most one blank line between
statements.

## fmt_state_new

```fun
pub fun fmt_state_new() FmtState
```

## token_text

```fun
pub fun token_text(Token t) str
```

The text a token occupies in formatted output.

## is_char_literal

```fun
pub fun is_char_literal(Token t) flag
```

True for a character literal, which is a number-kind token carrying a
char rather than a numeric value.

## format_source

```fun
pub fun format_source(str src, str filename) Result<str, str>
```
