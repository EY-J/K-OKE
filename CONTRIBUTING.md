# Contributing

K-OKE is in documentation phase. Begin with `README.md`, `AGENTS.md`, the relevant requirement pages, and the ADR index.

1. Open or update a requirement before a major feature. Identify acceptance criteria and status.
2. Add an ADR for a major design decision; preserve old decisions and supersede them explicitly.
3. Keep API and database docs in sync with code and migrations. Update the changelog for significant features.
4. Validate on real target hardware where behavior depends on codecs, network access, background execution, or TV input.
5. Record test evidence and limitations. Never label an untested feature complete.
6. Use only media and lyrics you have rights to import and test. Do not add copyrighted assets, keys, personal media paths, or secrets to the repository.

Changes should be small and reviewable. The Phase 1 quality gate is defined in `docs/13-ROADMAP-AND-MILESTONES.md`.
