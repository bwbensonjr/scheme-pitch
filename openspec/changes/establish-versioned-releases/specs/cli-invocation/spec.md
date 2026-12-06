# Spec Delta

## ADDED Requirements

### Requirement: The version line names the release and the build commit

The `--version` output SHALL be exactly one line, `pitch X.Y.Z (COMMIT)`, where `X.Y.Z` is the release version embedded at build time and `COMMIT` is the build's abbreviated source commit, suffixed `-dirty` for an uncommitted tree. A build with no embedded commit SHALL print `pitch X.Y.Z`. The form is fixed so a downstream version pin can parse it.

#### Scenario: Version names the release and the commit

- **WHEN** a build of version `0.2.0` from clean commit `9f57119` is invoked with `--version`
- **THEN** standard output is exactly `pitch 0.2.0 (9f57119)` followed by a linefeed

#### Scenario: An uncommitted build says so

- **WHEN** a build of version `0.2.0` from commit `9f57119` with modified tracked files is invoked with `--version`
- **THEN** standard output is exactly `pitch 0.2.0 (9f57119-dirty)` followed by a linefeed

#### Scenario: Version without a commit

- **WHEN** a build of version `0.2.0` with no embedded commit is invoked with `--version`
- **THEN** standard output is exactly `pitch 0.2.0` followed by a linefeed

#### Scenario: Both doors report the same identity

- **WHEN** the development door and the standalone executable built from the same tree are each invoked with `--version`
- **THEN** their standard output is identical
