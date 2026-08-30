import { afterEach, describe, expect, it, vi } from 'vitest';

import { HttpMuxIngestionGateway } from '../src/admin/infrastructure/mux-ingestion.gateway.js';
import type { AppConfig } from '../src/config/app-config.js';

const config = {
  mux: {
    tokenId: 'test-token-id',
    tokenSecret: 'test-token-secret',
    directUploadCorsOrigin: 'http://localhost:5000',
    directUploadTimeoutSeconds: 900,
  },
} as unknown as AppConfig;

afterEach(() => vi.unstubAllGlobals());

describe('HttpMuxIngestionGateway', () => {
  it('creates a signed-policy Direct Upload and returns only upload coordinates', async () => {
    const fetchMock = vi.fn().mockResolvedValue({
      ok: true,
      status: 201,
      json: async () => ({ data: { id: 'upload-safe-id', url: 'https://upload.example.test/signed-temporary-url' } }),
    });
    vi.stubGlobal('fetch', fetchMock);
    const gateway = new HttpMuxIngestionGateway(config);

    const result = await gateway.createDirectUpload({ passthrough: '10000000-0000-4000-8000-000000000001' });

    expect(result).toMatchObject({
      uploadId: 'upload-safe-id',
      uploadUrl: 'https://upload.example.test/signed-temporary-url',
    });
    const [, request] = fetchMock.mock.calls[0] as [string, RequestInit];
    const body = JSON.parse(String(request.body)) as Record<string, unknown>;
    expect(body).toMatchObject({
      cors_origin: 'http://localhost:5000',
      timeout: 900,
      new_asset_settings: {
        passthrough: '10000000-0000-4000-8000-000000000001',
        playback_policies: ['signed'],
      },
    });
    expect(JSON.stringify(body)).not.toContain('public');
  });

  it('cancels a waiting Direct Upload without any asset deletion call', async () => {
    const fetchMock = vi.fn().mockResolvedValue({ ok: true, status: 200 });
    vi.stubGlobal('fetch', fetchMock);
    const gateway = new HttpMuxIngestionGateway(config);

    await gateway.cancelDirectUpload('upload-safe-id');

    expect(fetchMock).toHaveBeenCalledTimes(1);
    expect(fetchMock.mock.calls[0]?.[0]).toContain('/uploads/upload-safe-id/cancel');
    expect(fetchMock.mock.calls[0]?.[1]).toMatchObject({ method: 'PUT' });
  });

  it('retrieves authoritative Direct Upload status without returning its URL', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn().mockResolvedValue({
        ok: true,
        status: 200,
        json: async () => ({
          data: {
            id: 'upload-safe-id',
            status: 'asset_created',
            asset_id: 'asset-safe-id',
            url: 'https://must-not-be-returned.example.test/private',
          },
        }),
      }),
    );
    const gateway = new HttpMuxIngestionGateway(config);

    await expect(gateway.getDirectUpload('upload-safe-id')).resolves.toEqual({
      state: 'asset_created',
      assetId: 'asset-safe-id',
    });
  });

  it('returns signed asset playback coordinates for reconciliation', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn().mockResolvedValue({
        ok: true,
        status: 200,
        json: async () => ({
          data: {
            id: 'asset-safe-id',
            status: 'ready',
            playback_ids: [
              { id: 'public-not-selected', policy: 'public' },
              { id: 'signed-safe-id', policy: 'signed' },
            ],
          },
        }),
      }),
    );
    const gateway = new HttpMuxIngestionGateway(config);

    await expect(gateway.getAsset('asset-safe-id')).resolves.toEqual({
      state: 'ready',
      assetId: 'asset-safe-id',
      playbackIds: [
        { id: 'public-not-selected', policy: 'public' },
        { id: 'signed-safe-id', policy: 'signed' },
      ],
    });
  });
});
