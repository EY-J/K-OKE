# ADR-002 — Kotlin and Jetpack Compose for Android TV

**Status:** Proposed (2026-11-16).

## Context

The TV app requires reliable D-pad navigation, media lifecycle control, HDMI display, and integration with Android media APIs on a constrained stick.

## Decision

Use Kotlin and Jetpack Compose for the Android TV UI, with Android-native Media3 integration.

## Alternatives considered

Flutter TV UI would share some mobile code but adds uncertainty around TV focus and device behavior. Classic Android Views are mature but would increase UI boilerplate; they remain an escape hatch for a measured Compose issue.

## Advantages

Native TV/platform integration, Kotlin ecosystem, and composable UI for queue, browse, and player overlays.

## Disadvantages

Separate TV UI codebase and potential performance/focus tuning on low-memory hardware.

## Consequences

Test focus, remote keys, recomposition, memory, and animation on the exact stick. Keep TV UI modules minimal until the hardware baseline is known.
