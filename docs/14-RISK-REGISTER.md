# 14 — Risk register and open questions

**Status:** Open, with Phase 2A phone-library/TV-playback direction recorded in [ADR-009](adr/ADR-009-phone-library-tv-playback.md). Probability/impact are qualitative until tested. Owners are roles, not assigned people.

| ID | Risk / open question | Impact | Next validation / fallback |
| --- | --- | --- | --- |
| R1 | Exact Xiaomi Mi TV Stick generation, OS, decoder profiles, memory, and free storage unknown. | High | Obtain model/build and run physical codec/storage matrix; narrow supported formats. |
| R2 | iOS may suspend a phone-host server when backgrounded or locked. | High | Test lifecycle on real iPhone; foreground-only host or Android host fallback, with clear UX. |
| R3 | Android foreground-service type and platform limits may constrain long-running local hosting. | High | Prototype under target SDK/OS; review service type and user-visible session with official guidance. |
| R4 | MKV container may carry unsupported codecs/profiles; CDG needs custom rendering. | High | Probe representative rights-cleared files; list combinations, reject unsupported ones. |
| R5 | Router isolation/multicast restrictions may block discovery or direct stream. | Medium | Test common networks; QR/manual IP fallback and network diagnostics. |
| R6 | LAN transport without encryption exposes media/control. | High | Decide identity and encryption bootstrap; test unauthorized clients before v1. |
| R7 | Incorrect title/audio/lyrics/timing association damages trust. | High | Human verification gate, checksums, audit history, targeted regression. |
| R8 | Rights to catalog text, lyrics, audio, or video may be unclear. | High | Store provenance; exclude unlicensed distribution and reject ambiguous assets. |
| R9 | Phone free space/cache limit or Wi-Fi throughput may cause stalls; TV must not retain songs. | High | Measure phone space and TV stream on devices; enforce configurable 2 GB managed target with free-space headroom, show host errors. |
| R10 | Multiple paired phones can conflict over queue/catalog authority. | Medium | Limit initial session to one host/controller; define roles in later ADR. |
| R11 | No macOS/Xcode environment confirmed for iOS build validation. | Medium | Secure a Mac/test device before declaring iOS support verified. |
| R12 | No source for a lawful 3,000-entry catalog established. | Medium | Define lawful metadata acquisition/import path; treat 3,000 as capacity target. |

Other open decisions: minimum OS versions, whether actual phones can support the initial configurable 2 GB cache target, latency targets, protocol serialization, transport encryption and identity bootstrap, phone-owned queue reconciliation, supported timed-lyrics format, and Android/iOS hosting lifecycle. The TV has no complete-file offline cache under ADR-009. Resolve each with evidence and update the relevant ADR/docs.
