# Protected playback database

The v0.7 first slice adds nullable `protected_playback_ref` metadata to catalogue
titles and adds `playback_provider` plus `protected_playback_ref` to episodes.
The migration is additive and does not remove or rewrite historical migrations,
account data, profile data, My List entries, or viewing progress.

Big Buck Bunny's signed Mux playback ID is associated with its existing title
through a narrowly guarded migration update. The older public playback reference
remains in place temporarily and must not be deleted without explicit approval
after signed-playback validation.

Playback references are server-only delivery metadata. Viewer catalogue
responses expose only a boolean availability signal. Firebase UID and the sole
viewing-profile relationship form the ownership boundary for session issuance.
Video data, Mux API credentials, JWTs, and signing private keys are never stored
in PostgreSQL.
