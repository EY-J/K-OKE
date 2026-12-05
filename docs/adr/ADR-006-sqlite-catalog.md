# ADR-006 — SQLite-based local catalog

**Status:** Proposed (2026-11-16). [ADR-009](ADR-009-phone-library-tv-playback.md) retains phone SQLite for metadata and user state but supersedes the TV projection/store assumption; no physical schema exists yet.

## Context

The phone needs offline search and reliable associations among metadata, assets, rights, lyrics, and verification for roughly 3,000 catalog entries.

## Decision

Use SQLite for the phone master catalog and a small TV projection/session store. Use explicit migrations, foreign keys, indexes, and transactional updates.

## Alternatives considered

JSON files are easy to inspect but weak for relational integrity and incremental updates. A cloud database adds network and account dependencies. A platform-specific object database may simplify models but complicate shared schema and migration review.

## Advantages

Portable local database, robust transactions, indexing, and inspectable schema.

## Disadvantages

Migration discipline and separate platform bindings are required; full-text search choice remains open.

## Consequences

Define physical schema and migrations in Phase 1/2, keep phone file paths out of the TV projection, and invalidate verification when referenced assets change. See [database design](../04-DATABASE-DESIGN.md).
