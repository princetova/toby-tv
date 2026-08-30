# Catalogue custom artwork persistence

The additive `catalogue_artwork` table holds at most one `POSTER` and one
`BACKDROP` row per catalogue title. It stores an object key, versioned public
HTTPS reference, MIME type, width, height, byte size, uploader administrator,
and timestamps. It never stores image bytes, temporary signed URLs, credentials,
or provider secrets.

The migration creates one enum, one table, two indexes, and two foreign keys.
It does not alter or delete existing catalogue, playback, account, rights, or
Mux references. Existing protected Mux thumbnails remain the fallback until
custom artwork is attached.

Administrative workflow:

Create Draft -> Metadata -> Genres -> Secure Media Ingestion -> READY -> Poster
-> Backdrop -> Rights -> Review -> Publish.

Superseded or detached remote objects are intentionally retained. A later
reviewed lifecycle job may remove unreferenced objects; current endpoints do no
destructive object cleanup.
