# release-versioning Specification

## Purpose

How pitch names a release and what a version promises. A formatter's output is
its compatibility surface, so a downstream project that pins a version must be
able to tell exactly which formatter produced its tree.

## Requirements

### Requirement: One committed file is the version source of truth

The repository SHALL carry a `VERSION` file holding a single Semantic Versioning
version `MAJOR.MINOR.PATCH` and nothing else. Every version pitch reports, tags
or documents SHALL be derived from it. No source file SHALL spell the version as
a literal.

#### Scenario: The reported version follows the file

- **WHEN** `VERSION` is changed and pitch is rebuilt
- **THEN** `pitch --version` reports the new version with no other source edit

#### Scenario: A version literal in source is rejected

- **WHEN** the release check runs over a tree in which an application source spells the current version as a string literal
- **THEN** the check fails and names the file

### Requirement: A change that alters output bytes advances the minor version

Before 1.0, a change SHALL advance the minor version if it alters pitch's output for any input at any width, or changes the command-line or configuration surface. A change that leaves every output byte identical but changes cost, diagnostics or build compatibility SHALL advance the patch version. A change to docs, tests or planning artifacts alone needs no bump.

#### Scenario: A layout change is a minor release

- **WHEN** a change makes any corpus member format differently at any width the suite exercises
- **THEN** its release advances the minor version and resets the patch to zero

#### Scenario: A pure performance fix is a patch release

- **WHEN** a change leaves every output byte identical over the corpus at every exercised width
- **THEN** its release may advance only the patch version

#### Scenario: One release takes one bump

- **WHEN** a release contains several changes of different levels
- **THEN** the version advances once, at the highest level any of them warrants

### Requirement: Each release has a changelog section

`CHANGELOG.md` SHALL hold a section headed `## X.Y.Z` for each released version, newest first. The section SHALL state whether output layout changed, and SHALL name every issue the release fixes. Unreleased work MAY collect under `## Unreleased`, which the next release renames.

#### Scenario: The release check needs a section

- **WHEN** the release check runs and `CHANGELOG.md` has no nonempty section for the version in `VERSION`
- **THEN** the check fails and names the missing heading

#### Scenario: A reader can tell whether layout moved

- **WHEN** a downstream maintainer reads a release's changelog section
- **THEN** it says explicitly whether that release changes formatted output

### Requirement: A new version advances over every existing tag

A release version SHALL be numerically greater, component by component, than every existing `v*` tag, and SHALL NOT already be tagged.

#### Scenario: A stale version is refused

- **WHEN** the release check runs and `VERSION` is less than or equal to an existing tag
- **THEN** the check fails and names the conflicting tag

#### Scenario: Components compare numerically

- **WHEN** the newest tag is `v0.9.0` and `VERSION` is `0.10.0`
- **THEN** the check treats the version as advancing

### Requirement: The build stamps its own identity

Every build SHALL embed the release version and, when Git metadata is available, the abbreviated commit of the source it was built from, with a `-dirty` marker if the tree had uncommitted changes. The development door and the standalone executable SHALL report the same identity for the same tree.

#### Scenario: A clean build names its commit

- **WHEN** pitch is built from a clean checkout at commit `9f57119` with `VERSION` `0.2.0`
- **THEN** the build's identity is version `0.2.0`, commit `9f57119`

#### Scenario: An uncommitted tree is marked

- **WHEN** pitch is built from a checkout with modified tracked files
- **THEN** the build's commit carries the `-dirty` marker

#### Scenario: A build without Git still has a version

- **WHEN** pitch is built from a source tree with no Git metadata
- **THEN** the build's identity is the version alone and the build succeeds

### Requirement: A release is a tag on a merged main commit

A release SHALL be an annotated tag `vX.Y.Z` on a commit reachable from `main` whose `VERSION` reads `X.Y.Z`, plus a GitHub release whose notes are that version's changelog section. A published tag SHALL never be moved or deleted, and a published release's assets SHALL never be replaced. A defect is fixed by a later version.

#### Scenario: Tagging an unmerged commit is refused

- **WHEN** tagging is requested for a commit not reachable from `main`
- **THEN** no tag is created and the refusal names the reason

#### Scenario: Tagging is idempotent

- **WHEN** tagging is requested again for a version already tagged at the same commit
- **THEN** nothing is created or moved and the existing tag and release are reported

#### Scenario: A tag at a different commit is not moved

- **WHEN** tagging is requested for a version whose tag already exists at a different commit
- **THEN** the request fails and the tag is left where it is

### Requirement: An agent entry point finishes a change into a release

The repository SHALL provide an agent skill that takes one named, implemented OpenSpec change. It SHALL run the release check, sync and archive the change's specs, and commit the version bump and changelog with them in one pull request. After the maintainer merges that pull request, it SHALL perform the tag and release. It SHALL NOT merge a pull request unless the maintainer explicitly asks.

#### Scenario: No change is named

- **WHEN** the skill is started without naming a change
- **THEN** it lists the active changes and stops without modifying anything

#### Scenario: A finished change becomes one pull request

- **WHEN** the skill finishes a change whose tasks are complete and whose release check passes
- **THEN** one pull request carries the implementation, the synced main specs, the archived change, `VERSION`, and its changelog section

#### Scenario: The skill waits for the merge

- **WHEN** the pull request is open and unmerged
- **THEN** the skill reports it ready for review and creates no tag
