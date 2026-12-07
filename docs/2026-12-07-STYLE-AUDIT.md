# Style and safety audit · 7 December 2026

Kind: catalogue only. No code was changed in the audit, and this pull request adds documentation only. It is the per-repo extract of a survey of the hyperswine fpr/Sol trees (ARI-53), measured against fprisc's own style docs.

Scanned from this repo's origin default branch at `e31cb766a5d5` (`e31cb766a5d5e79bf056fe7a92a2f0d36787a892`), 6–7 December 2026, Australia/Sydney (AEDT, UTC+11).

## Summary

Grapher produced **2** findings in its fpr/Sol sources: a blanket `unsafe extbase.` header on `native/main.fpr` (high), and a hand-rolled list walk `sumList` in `cli/features.fpr`. The Swift/SwiftUI application was not part of this scan.

| severity | findings |
|---|---|
| high | 1 |
| med | 1 |
| low | 0 |
| **total** | **2** |

| category | high | med | low | total |
|---|---|---|---|---|
| `unsafe-blanket` | 1 | 0 | 0 | 1 |
| `hand-recursion` | 0 | 1 | 0 | 1 |

Scanner totals for this repo (line or file counts, not finding rows):

| measure | count |
|---|---|
| `.fpr` files | 18 |
| `.sol` files | 5 |
| `measure` lines | 11 |
| Precondition lines | 12 |
| `|>` pipeline lines | 1 |
| `error` calls | 5 |
| Headerless `.fpr` files | 17 |

## Style basis

The ideal style is taken from fprisc's own docs and from its best-written modules (`core/prelude.fpr`'s blessed list schemes, `std/list.fpr`'s measured range schemes). These pages live in [hyperswine/fprisc](https://github.com/hyperswine/fprisc):

| Source | Rule |
|---|---|
| [`docs/archive/2026-09-02-DESIGN_PATTERNS.md`](https://github.com/hyperswine/fprisc/blob/main/docs/archive/2026-09-02-DESIGN_PATTERNS.md) §5 | Recursion schemes and `\|>` wherever possible. Explicit recursion is the exception and should be justifiable on the spot. Prefer builtin composition; do not spam helpers. |
| DESIGN_PATTERNS §2–§4, §6 | Data-last argument order so values pipe; one config record with `Module.defaults`; MVU, with effects as data returned from `update`; `Str.*` over bare HAL names (D1, proposed); one spelling per operation (D2). |
| [`docs/2026-11-29-STYLE-SWEEP.md`](https://github.com/hyperswine/fprisc/blob/main/docs/2026-11-29-STYLE-SWEEP.md) | Receive loops belong on `Sys.loop`; two-arm Bool `case` becomes `if`; drop blanket `unsafe module.` headers; replace prelude aliases with std. |
| [`docs/2026-09-19-PROFILES.md`](https://github.com/hyperswine/fprisc/blob/main/docs/2026-09-19-PROFILES.md) | `unsafe base.` is the blanket marker; `profile base, effects.` turns on effects and coeffects; a file with no header is Base. |
| [`docs/2026-11-29-PRECONDITIONS-SWEEP.md`](https://github.com/hyperswine/fprisc/blob/main/docs/2026-11-29-PRECONDITIONS-SWEEP.md) | Turn argument-validation `Err` into preconditions; replace `unsafe` structural walks with `measure`. |
| [`docs/2026-12-02-SURFACE-ERGONOMICS-IMPACT-ANALYSIS.md`](https://github.com/hyperswine/fprisc/blob/main/docs/2026-12-02-SURFACE-ERGONOMICS-IMPACT-ANALYSIS.md) | Prefer measured `List.foldRange` / `mapRange` / `buildRange` (and the planned `Int.foldRange` / `Int.times`) over hand loops. |
| [`docs/2026-11-25-STDLIB-DEPRECATIONS.md`](https://github.com/hyperswine/fprisc/blob/main/docs/2026-11-25-STDLIB-DEPRECATIONS.md), `compiler/Infer/Builtins.hs:86` | Deprecated std module aliases were removed in v0.17.0. `intMax` / `intMin` are refused in new commits (Int is arbitrary-precision in v1.0). |

## Findings

Findings are grouped by category, then by severity. A category with 40 or fewer rows is shown in full; larger ones give the count and the highest-severity examples. Every count below was taken from the audit tables; nothing was invented.

### `unsafe-blanket` (1: 1 high)

A file-level `unsafe program/module/base/extbase` header marks every binding unsafe and hides real unsafety (STYLE-SWEEP, PROFILES).

Default suggested fix: Move to `profile base, effects.` and give only the genuinely unsafe functions explicit signatures

| file:line | severity | what's wrong | suggested fix | effort |
|---|---|---|---|---|
| `native/main.fpr:1` | high | Blanket `unsafe extbase.` marks every binding unsafe and hides real unsafety | Move to `profile base, effects.` and give only the genuinely unsafe functions explicit signatures | M |

### `hand-recursion` (1: 1 med)

A list walked by explicit recursion (`Nil` / `::`) where a fold, map, filter or measured scheme fits (DESIGN_PATTERNS §5).

Default suggested fix: Express as `List.fold`/`List.map`/`filter` (or a measured scheme); keep explicit recursion only when justified

| file:line | severity | what's wrong | suggested fix | effort |
|---|---|---|---|---|
| `cli/features.fpr:29` | med | `sumList` walks a list by explicit recursion (Nil / ::) | Express as `List.fold`/`List.map`/`filter` (or a measured scheme); keep explicit recursion only when justified | S |

## Cross-repo items that affect this repo

- The `unsafe extbase.` header on `native/main.fpr` matches qrepo `editor/main.fpr` and qrepo's SwiftUI examples.
- The Swift application sources were not scanned; only the fpr/Sol files in this repo are in the catalogue.

## Suggested pre-v1 fix order

This is a suggested order only. Nothing in this pull request implements it.

1. **Replace the `native/main.fpr` blanket header (M).** Same `unsafe extbase.` pattern as qrepo's editor.
2. **Rewrite `sumList` (S).** `cli/features.fpr:29` should be a `List` scheme.
3. **Not in this catalogue.** The Swift/SwiftUI sources still need a separate pass.

## What was not checked

This catalogue is a mechanical scan plus a sampled fpr 0.18.0 (`84102710`) `--editor-json` pass, and a read of the sites that scan highlighted. It is not a proof, and it is not a runtime test.

**Out of scope for every repo in the survey**

- Mac-only code paths and macOS launchers.
- Native, QEMU and hardware runtime behaviour.
- The Playground archive (652 files, counted only, not catalogued).
- Haskell sources (the fprisc compiler, neomusic, NeoProlog, simple-risc) and other non-fpr/Sol languages.
- Docs snapshots and generated store blobs under `.fpr/`.

**Limits of the scan itself**

- `duplicate-helper` counts any name defined in three or more non-test files, so sibling modules that share an API name (`open`, `stop`, `build`) inflate the total. Treat it as an upper bound.
- List-walk and counting-loop checks match code patterns (a self-recursive definition with `Nil`/`::`, or `+ 1` against a bound). They do not understand when a function is the scheme layer itself (prelude primitives are marked as such where they appeared).
- Dead-code sampling looked only at qos `programs/mods` + `std/` and terra-ii `src/`. A name used from another repo would show up as unreferenced here.
- Compiler type errors from the audit harness were discarded as unreliable (`fpr --stdcheck` still passes those std modules). Only SafetyError results from a root check of fprisc `std/` are reported, and only 53 of 86 std modules returned results in that pass.

- The Swift/SwiftUI application was not styled; only `.fpr` / `.sol` files are in this catalogue.

---

Effort key used in the tables: **S** = minutes to an hour, **M** = a focused session, **L** = a multi-PR change. Severity is scaled by file role (library and app code higher; tests, benches and examples lower).
