# Shared contracts

Current runtime uses protocol version 2 exclusively over pinned WSS. The V1 examples in the draft are historical and must not be used for new implementations. See [Phase 8J.14](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/70-V2-ONLY-ARCHITECTURE-AND-V1-RETIREMENT.md).

[PROTOCOL-DRAFT.md](PROTOCOL-DRAFT.md) records proposed JSON examples for pairing, status, songs, queue, and playback. No networking code or frozen schema exists. Keep platform-specific implementation out of this directory until the Phase 1 contract is tested.
