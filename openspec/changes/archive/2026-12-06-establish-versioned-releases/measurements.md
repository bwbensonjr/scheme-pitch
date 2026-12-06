# Measurements: issue #15 and design D6

All numbers come from one host in one session (Apple M3, Darwin 25.6.0, Emit
0.18.0). Each figure is `make bench`'s best of three, run three times while
nothing else in the session was running. Load averages sat between 1.9 and 3.8
throughout, from the desktop rather than from this work.

## Builds compared

- **before**: this branch with groups 1 and 2 applied (the Emit 0.18.0 fix and
  the version stamp) and D6 not yet applied. Copied aside before D6 so that the
  comparison isolates D6.
- **after**: the same tree plus D6. `format-source` is split so that
  `check-output` runs once the tree, the document and the layout result are
  out of scope.

## Before (3.1)

| run | code-small s/1000 | code-large s/1000 | data-large s/1000 | size ratio | shape ratio | code-large peak | data-large peak |
|---|---|---|---|---|---|---|---|
| 1 | 0.47 | 0.55 | 0.74 | 1.17 | 1.34 | 267.5 MiB | 379.1 MiB |
| 2 | 0.47 | 0.55 | 0.74 | 1.17 | 1.34 | 266.2 MiB | 396.1 MiB |
| 3 | 0.47 | 0.55 | 0.74 | 1.17 | 1.34 | 267.5 MiB | 396.1 MiB |

## After (3.4)

| run | code-small s/1000 | code-large s/1000 | data-large s/1000 | size ratio | shape ratio | code-large peak | data-large peak |
|---|---|---|---|---|---|---|---|
| 1 | 0.47 | 0.56 | 0.75 | 1.19 | 1.34 | 302.2 MiB | 362.4 MiB |
| 2 | 0.47 | 0.55 | 0.75 | 1.17 | 1.36 | 267.7 MiB | 361.9 MiB |
| 3 | 0.47 | 0.55 | 0.75 | 1.17 | 1.35 | 267.8 MiB | 344.6 MiB |

## Answer preservation (3.3)

- `tools/release.sh layout` against a `9f57119` build, with only #20's import
  patch applied, reports `identical` over 156 file-width pairs: the bench
  corpus, the fixtures, and pitch's own sources and tests, at widths 20, 40
  and 88. Standard output, standard error and exit status were all compared.
- `make oracle-layout` reports 82 entries, all in agreement.
- `test-format-r7rs` (204) and `test-check-r7rs` (115) pass.

## Reading

**The bound holds in every run, before D6 as well as after.** All six runs put
the size ratio between 1.17 and 1.19 against a 1.50 bound. The shape ratio is
between 1.34 and 1.36 against 1.50. `reduce-formatting-cost` recorded 1.45 to
1.56 for the size ratio, straddling the bound. Between that change and this
one, Emit's runtime moved from the version measured there to 0.18.0, and the
"before" column here already holds the bound comfortably. Most likely Emit's
side of P21 (string ports) and its collector-related work removed the residual.
This change did not diagnose that, and does not claim it.

**D6 bought memory, not time.** The `data-large` peak fell from 379–396 MiB to
345–362 MiB, about 9%. `code-large` is unchanged apart from one 302 MiB outlier
in after-run 1. Per-line cost is unchanged to two decimal places. Emit's
collector is conservative, so a value whose binding has gone can still be
reached from a stale stack slot, and the design (D6) said the measurement would
decide. It decided: D6 is kept because it preserves the answer and reduces peak
memory on the data-dense member, but it is not what closes #15.

The shape ratio is higher than the 1.19 recorded in
`reduce-formatting-cost`, though inside its bound. Both its members are faster
per line than in that record (code-large 0.55 against 0.72 there). Code
improved more than data did, which raises the ratio without either getting
slower. It is noted here rather than chased, because nothing in this change
touches the resolver or translation.

## Decision

**#15 is fixed.** All three idle runs hold both ratios within their 1.5
bounds, which was D6's stated condition. The pull request says `Fixes #15`.
The bound and the corpus are unchanged.
