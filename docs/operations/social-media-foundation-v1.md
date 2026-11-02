# Social Media Foundation V1

## Scope

This foundation supplies normalized GIF and TOBY TV sticker metadata plus one
reusable Flutter picker. It is intentionally not connected to Comments,
Notifications, or future Private Messaging yet. No personal image upload is
accepted by this subsystem.

## GIF provider

The API uses a small `GifProvider` boundary. The initial production adapter is
Tenor API v2 and requests only `gif` plus `tinygif` formats with the medium
content filter. Provider bytes are delivered directly from the provider CDN;
NestJS handles search metadata and validation but does not proxy GIF bytes.

Set this private API environment variable in each deployed API environment:

- `SOCIAL_GIF_TENOR_API_KEY`

Do not place the key in Flutter, source control, screenshots, logs, or API
responses. When it is absent, the API uses a non-networking unavailable provider
and returns a safe temporary-unavailable response. No credential was added by
this implementation.

Future comment/message writes must submit only the normalized identity
(`type`, `provider`, `mediaId`) to `POST /api/v1/social/media/resolve`. They must
never trust a Flutter-supplied URL. GIF identity is re-resolved through the
configured provider.

## TOBY TV stickers

Sticker metadata is stored in `social_sticker_packs` and `social_stickers`.
Binary assets live behind the existing HTTPS R2/CDN delivery convention under a
dedicated prefix such as `social/stickers/`; PostgreSQL stores only references,
dimensions, alt text, ordering, and enabled state.

Runtime validation requires sticker references to use the configured
`ARTWORK_STORAGE_PUBLIC_BASE_URL` origin and its `/social/stickers/` path. An
HTTPS URL from another origin, even if present in a database row, is rejected.

Normal clients receive only enabled packs and stickers. Packs and stickers have
opaque public UUIDs; internal database IDs are not returned. Populate the first
pack through a separately reviewed operational process after the additive
migration is authorized and deployed. This milestone adds no seed or uploader.

Suggested first development pack:

- Name: `TOBY TV — Movie Night`
- A small set of licensed, first-party WebP or PNG assets
- Maximum practical display dimensions: 8192 pixels per server validation;
  authoring should use substantially smaller optimized assets

## Endpoints

- `GET /api/v1/social/gifs/trending?limit=20&cursor=...`
- `GET /api/v1/social/gifs/search?query=...&limit=20&cursor=...`
- `GET /api/v1/social/sticker-packs?limit=20&cursor=...`
- `GET /api/v1/social/sticker-packs/:packId/stickers?limit=20&cursor=...`
- `POST /api/v1/social/media/resolve`

All endpoints require normal Firebase authentication, return no-store responses,
and are covered by the existing global throttling plus a 60-per-minute controller
limit. Page size defaults to 20 and cannot exceed 50.

## Migration and deployment boundary

The migration `20260905000100_social_media_foundation_v1` creates only the two
sticker catalogue tables, their indexes, uniqueness constraints, and foreign
key. It must not be applied until separately reviewed and authorized.

No R2 object, provider resource, seed data, or database row is created during
automated verification.
