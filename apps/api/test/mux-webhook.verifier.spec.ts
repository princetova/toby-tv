import { createHmac } from 'node:crypto';

import { describe, expect, it } from 'vitest';

import { MuxWebhookVerifier } from '../src/admin/infrastructure/mux-webhook.verifier.js';
import type { AppConfig } from '../src/config/app-config.js';

const config = {
  mux: {
    webhookSigningSecret: 'unit-test-webhook-secret',
    webhookToleranceSeconds: 300,
  },
} as unknown as AppConfig;

function signature(raw: Buffer, timestamp: number): string {
  const digest = createHmac('sha256', config.mux.webhookSigningSecret)
    .update(`${timestamp}.`)
    .update(raw)
    .digest('hex');
  return `t=${timestamp},v1=${digest}`;
}

describe('MuxWebhookVerifier', () => {
  it('accepts an authentic v1 signature inside the tolerance window', () => {
    const verifier = new MuxWebhookVerifier(config);
    const raw = Buffer.from('{"id":"evt_test","type":"video.asset.ready"}');
    const now = Date.UTC(2026, 7, 12, 12, 0, 0);
    const timestamp = Math.floor(now / 1000);
    expect(() => verifier.verify(raw, signature(raw, timestamp), now)).not.toThrow();
  });

  it.each([undefined, '', 't=123', 't=123,v1=not-hex'])('rejects missing or malformed signatures', (header) => {
    const verifier = new MuxWebhookVerifier(config);
    expect(() => verifier.verify(Buffer.from('{}'), header, Date.now())).toThrow();
  });

  it('rejects signatures outside the configured replay window', () => {
    const verifier = new MuxWebhookVerifier(config);
    const raw = Buffer.from('{}');
    const now = Date.UTC(2026, 7, 12, 12, 0, 0);
    const oldTimestamp = Math.floor((now - 301_000) / 1000);
    expect(() => verifier.verify(raw, signature(raw, oldTimestamp), now)).toThrow();
  });

  it('rejects a valid-looking signature calculated over different bytes', () => {
    const verifier = new MuxWebhookVerifier(config);
    const now = Date.UTC(2026, 7, 12, 12, 0, 0);
    const timestamp = Math.floor(now / 1000);
    expect(() => verifier.verify(Buffer.from('{"changed":true}'), signature(Buffer.from('{}'), timestamp), now)).toThrow();
  });
});
