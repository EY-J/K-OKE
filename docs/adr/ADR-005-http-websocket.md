# ADR-005 — HTTP media streaming and WebSocket communication

**Status:** Proposed (2026-11-16).

**Phase 8J.14 supersession:** The V1 plaintext WebSocket and phone-media route are retired by [ADR-025](ADR-025-v2-only-session-and-v1-retirement.md). The historical feasibility decision remains recorded.

## Context

Media seeking requires byte-addressable transfer, while queue, playback, and session state require timely bidirectional commands.

## Decision

Use local HTTP with byte-range support for media and an authenticated WebSocket for commands/state. Pair by QR; use local discovery where available with a manual fallback.

## Alternatives considered

WebSocket for media would require custom seeking, flow control, and caching. HTTP polling for control adds delay and request overhead. Cast protocols may not cover CDG and custom queue/lyrics semantics consistently.

## Advantages

Standard range semantics for seeking; clear control/media separation; event-driven state updates.

## Disadvantages

Two transports, pairing and security complexity, and LAN/firewall/discovery variability.

## Consequences

Version the protocol, define acknowledgments and retries, use short-lived media grants, and test `206`/`416`, reconnect, authorization, and LAN confidentiality before freezing v1. See [API plan](../05-API-AND-COMMUNICATION.md).
