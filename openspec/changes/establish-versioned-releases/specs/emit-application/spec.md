# Spec Delta

## ADDED Requirements

### Requirement: Pitch builds on Emit 0.18.0 and refuses older Emits early

The minimum supported Emit SHALL be 0.18.0, where `(scheme base)` and `(scheme char)` export only R7RS-small names and Emit's extensions live in `(emit base)` and `(emit char)`. Pitch's libraries SHALL import each Emit extension they use from those libraries by name. An Emit without them SHALL be refused before any application library is compiled.

#### Scenario: Pitch builds against Emit 0.18.0

- **WHEN** the standalone executable is built with Emit 0.18.0 from a clean checkout
- **THEN** the build succeeds and the application suites pass

#### Scenario: An Emit without the split libraries is refused early

- **WHEN** the selected Emit does not provide `(emit base)` or `(emit char)`
- **THEN** the build stops before compiling application libraries
- **AND** the diagnostic names Emit 0.18.0 as the required version

#### Scenario: The generated reader names its Emit imports

- **WHEN** the Emit reader is regenerated from the authoritative reader
- **THEN** it imports `list->bytevector` and `char-general-category` from `(emit base)` and `(emit char)` by name, and the regeneration check reproduces the committed file byte for byte
