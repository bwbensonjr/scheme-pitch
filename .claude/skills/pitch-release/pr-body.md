## Summary

{{One paragraph: what the change does and why, in the user's terms.}}

- **Change:** `{{change-name}}`, archived at `openspec/changes/archive/{{archive-dir}}/`
- **Version:** `{{X.Y.Z}}` ({{minor|patch}}: {{why that level}})
- **Layout:** {{"changed" or "unchanged"}}. {{The `tools/release.sh layout` result, and against which baseline.}}

## Issues

{{One line per issue: `Fixes #N` where the evidence closes it, `Refs #N` where it does not, with a short reason.}}

## Validation

| check | result |
|---|---|
| `make test` | {{result}} |
| `make oracle-layout` | {{result, or "not owed: why"}} |
| `make bench` | {{ratios, or "not owed: why"}} |
| `tools/release.sh check` | {{result}} |
| `openspec validate --all` | {{result}} |

## After merge

Tag and publish with `tools/release.sh tag <merge sha>`; nothing is tagged
before the merge.

{{attribution line the session requires}}
