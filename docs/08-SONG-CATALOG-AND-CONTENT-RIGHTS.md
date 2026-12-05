# 08 — Song catalog and content rights

**Status:** [ADR-012](adr/ADR-012-direct-filtered-youtube-search.md) permits conservative, automatically filtered live YouTube results in public search, clearly distinguished from human-approved records. Metadata screening is not content verification. [ADR-011](adr/ADR-011-karaoke-only-catalog.md) retains the SQLite editorial catalog and review history; approved song `0001` is present. No download library is planned for this route. The file-import and download discussion below is historical. See [the direct-search report](36-DIRECT-YOUTUBE-KARAOKE-SEARCH.md).

Only verified karaoke, minus-one, instrumental, or legitimate backing-track items can enter the playable catalog. Each online source requires its own license/terms, creator attribution, availability check, and permitted player route. A Commons file's license cannot be assumed for another Commons file. No third-party media is bulk-downloaded or bundled. The [single-file Commons proof](22-COMMONS-MEDIA3-PROOF.md) records the reviewed CC BY-SA 3.0 source and attribution.

The target of about 3,000 entries is a metadata capacity goal, not permission to distribute 3,000 recordings. Catalog records and assets are separate. A metadata row may be searchable while its media status is `Missing Media`. Do not ship copyrighted songs, instrumentals, videos, lyric text, or cover art without distribution rights. Personal use does not automatically grant redistribution rights.

## Import policy

Users import files they are authorized to use. Record the source description, permission basis, license or purchase reference where applicable, permitted usage scope, date, checksum, and any restrictions. The app should display a clear import confirmation and provide deletion. A rights record supports provenance but cannot itself prove authorization; ambiguous rights are reviewed before marking an association playable. No DRM circumvention, prohibited platform downloading, or unauthorized scraping is in scope.

## Catalog quality

Keep stable song IDs separate from optional familiar song numbers. Preserve original title and artist; normalized fields support search. Multiple recordings of the same composition may be distinct assets, each with its own lyric track and verification. Avoid auto-merging based only on title. Imported media is matched with a human confirmation step; file names and AI suggestions are hints. Categories and language tags can be edited. Rights and verification history must survive catalog updates.

## Distribution boundary

Repository and installers contain no commercial media by default. Tiny fixtures for automated tests must be original, public-domain with documented basis, or explicitly licensed for redistribution. Any future public distribution needs a separate legal review of compositions, masters, lyrics, sync/video, and territorial scope; do not infer it from this personal-use design. See [verification process](07-PLAYBACK-AND-LYRICS-ACCURACY.md).
