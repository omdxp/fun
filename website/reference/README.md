# Fun Language Reference Website

Interactive local website for the Fun language with:

- Full language + reference docs rendered from repository markdown
- Standard library explorer generated from `stdlib/std/**/*.fn`
- Editable runnable code blocks (for `fun` fenced code)
- Local API runner that executes snippets using your real `fun` compiler

## Prerequisites

- Node.js 20+
- The Fun compiler binary at `fun-out/bin/fun`
  - from repo root, run: `fun build`

## Development

From `website/reference`:

```bash
npm install
npm run dev
```

This starts:

- Web UI: http://localhost:5173
- Run API: http://localhost:8787

## Build + Production Run

```bash
npm run build
npm run start
```

The server serves API and static frontend from `dist`.

## Deep links

The UI supports URL hash links for direct navigation:

- `#language`
- `#reference`
- `#playground`
- `#stdlib?module=<path>&symbol=<name:line>`

Example stdlib deep link:

- `#stdlib?module=string.fn&symbol=len:109`

When browsing the Std Library tab, the hash updates automatically so module/symbol views are shareable.

## How snippet execution works

The browser posts code to `/api/run`, the server writes a temp `.fn` file, and invokes:

- `fun-out/bin/fun -in <temp-file>`

The process runs with `FUN_STDLIB_DIR` pointed at repo `stdlib/` so std imports resolve consistently.

## Multi-file snippets

Runnable `fun` code blocks can define multiple files using markers:

```fun
// file: main.fn
use mod1 as one;

fun main() {
  num v = one.pick();
  _ = v;
}

// file: mod1.fn
pub fun pick() num { ret 7; }
```

- Each marker starts a new file at the given path (relative, must end in `.fn`).
- The runner executes `main.fn` if present; otherwise it uses the first file.

## Who can reach the runner

The runner compiles and runs whatever code it's sent, with your user's
access to files, network and shell, so it only ever answers this machine:

- it listens on `127.0.0.1`, and the dev server on `localhost`;
- it refuses a request whose `Host` isn't a loopback name, or that comes
  from a page on another origin;
- the snippet runs with only the environment variables a C compiler needs,
  not the server's own.

There is no remote runner. On GitHub Pages, examples run in the browser
through WebAssembly, and an edited example that needs the backend says to
run the site locally.
