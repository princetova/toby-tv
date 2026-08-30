# Mux webhook development restart procedure

The local webhook route is `POST /api/v1/mux/webhooks`. It requires the exact
raw request body and a valid Mux signature; Firebase authentication is not used
for this provider callback.

Cloudflare Quick Tunnel hostnames can change whenever the tunnel restarts. Use
this sequence for local development:

1. Start NestJS on port `3000` with the private ignored API environment file.
2. Confirm `GET /api/v1/health` succeeds locally.
3. Start an installed Cloudflare tunnel outside the repository:
   `cloudflared tunnel --url http://localhost:3000`.
4. Copy the newly reported HTTPS origin and append `/api/v1/mux/webhooks`.
5. In the Mux development environment, update the intended development webhook
   endpoint manually. Do not delete or overwrite another environment's
   endpoint.
6. Keep `MUX_WEBHOOK_SIGNING_SECRET` only in `apps/api/.env`, then restart the
   API if its value was changed.
7. Start Flutter Web on port `5000` only after the API and tunnel are ready.

If the tunnel or webhook endpoint is unavailable, status refresh uses the Mux
management API to reconcile a known Direct Upload or asset. Webhook signature
verification, timestamp tolerance, ownership checks, and persisted event-ID
idempotency remain mandatory. Never log the signing secret, raw signature,
upload URL, signed playback URL, or token.

The tunnel provides development reachability only. It is not a production
availability or monitoring solution.
