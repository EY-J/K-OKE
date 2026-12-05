# ADR-001 — Flutter for mobile applications

**Status:** Proposed (2026-11-16).

## Context

The phone app needs one songbook/remote experience on Android and iOS, while local media import and phone hosting depend on platform APIs.

## Decision

Use Flutter and Dart for the mobile UI and shared domain logic. Use narrowly scoped native code/plugins for lifecycle, local-network permissions, storage, and hosting where necessary. Android hosting is the first implementation target; iOS background hosting remains a feasibility question.

## Alternatives considered

Separate Kotlin/Swift apps offer maximum platform control but duplicate UI and domain work. A web app simplifies shared UI but has less predictable local-file and background-host access.

## Advantages

Shared UI, search, catalog presentation, and protocol logic; consistent Android/iOS user journeys.

## Disadvantages

Native bridges and platform-specific testing remain necessary; plugin lifecycle behavior may be insufficient for hosting.

## Consequences

Build iOS on macOS/Xcode and test both platforms independently. Do not equate a shared Flutter codebase with identical platform capabilities. Review after Phase 1 iPhone/Android lifecycle tests.
