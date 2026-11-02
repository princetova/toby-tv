import { Logger } from '@nestjs/common';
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

afterEach(() => {
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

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

  it('creates a Mux subtitle track with only canonical server metadata', async () => {
    const fetchMock = vi.fn().mockResolvedValue({
      ok: true,
      status: 201,
      json: async () => ({
        data: {
          id: 'mux-track-safe',
          type: 'text',
          text_type: 'subtitles',
          status: 'preparing',
          language_code: 'fr',
          name: 'French',
          passthrough: '50000000-0000-4000-8000-000000000001',
        },
      }),
    });
    vi.stubGlobal('fetch', fetchMock);
    const gateway = new HttpMuxIngestionGateway(config);

    await expect(
      gateway.createTextTrack('asset-safe-id', {
        sourceUrl: 'https://storage.example.test/bounded-signed-read',
        languageCode: 'fr',
        name: 'French',
        passthrough: '50000000-0000-4000-8000-000000000001',
      }),
    ).resolves.toEqual({
      id: 'mux-track-safe',
      state: 'preparing',
      languageCode: 'fr',
      name: 'French',
      passthrough: '50000000-0000-4000-8000-000000000001',
    });
    const [url, request] = fetchMock.mock.calls[0] as [string, RequestInit];
    expect(url).toContain('/assets/asset-safe-id/tracks');
    expect(JSON.parse(String(request.body))).toEqual({
      url: 'https://storage.example.test/bounded-signed-read',
      type: 'text',
      text_type: 'subtitles',
      language_code: 'fr',
      name: 'French',
      passthrough: '50000000-0000-4000-8000-000000000001',
    });
    expect(String(request.body)).not.toContain('test-token-secret');
  });

  it('logs safe Mux creation diagnostics without signed URL query values', async () => {
    const warn = vi.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
    vi.stubGlobal(
      'fetch',
      vi.fn().mockResolvedValue({
        ok: false,
        status: 400,
        headers: new Headers({ 'mux-request-id': 'mux-request-safe' }),
        json: async () => ({
          error: {
            type: 'invalid_parameters',
            code: 'track_name_not_unique',
            message:
              'A text track named English already exists. https://storage.example.test/subtitles/new.srt?X-Amz-Signature=secret-value',
          },
        }),
      }),
    );
    const gateway = new HttpMuxIngestionGateway(config);

    await expect(
      gateway.createTextTrack('asset-safe-id', {
        sourceUrl: 'https://storage.example.test/signed-read?X-Amz-Signature=secret-value',
        languageCode: 'en',
        name: 'English',
        passthrough: 'caption-safe',
      }),
    ).rejects.toThrow('MUX_TEXT_TRACK_CREATE_FAILED');

    const message = String(warn.mock.calls[0]?.[0]);
    expect(message).toContain('status=400');
    expect(message).toContain('type=invalid_parameters');
    expect(message).toContain('code=track_name_not_unique');
    expect(message).toContain('requestId=mux-request-safe');
    expect(message).toContain('https://storage.example.test/subtitles/new.srt?[redacted]');
    expect(message).not.toContain('secret-value');
  });

  it('renames a ready replacement track to the canonical display name', async () => {
    const fetchMock = vi.fn().mockResolvedValue({
      ok: true,
      status: 200,
      json: async () => ({
        data: {
          id: 'mux-track-safe',
          type: 'text',
          text_type: 'subtitles',
          status: 'ready',
          language_code: 'en',
          name: 'English',
          passthrough: 'caption-safe',
        },
      }),
    });
    vi.stubGlobal('fetch', fetchMock);
    const gateway = new HttpMuxIngestionGateway(config);

    await expect(
      gateway.updateTextTrack('asset-safe-id', 'mux-track-safe', { name: 'English' }),
    ).resolves.toMatchObject({ id: 'mux-track-safe', name: 'English' });

    expect(fetchMock).toHaveBeenCalledWith(
      expect.stringContaining('/assets/asset-safe-id/tracks/mux-track-safe'),
      expect.objectContaining({ method: 'PATCH', body: JSON.stringify({ name: 'English' }) }),
    );
  });

  it('lists only valid subtitle text tracks from an asset response', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn().mockResolvedValue({
        ok: true,
        status: 200,
        json: async () => ({
          data: {
            tracks: [
              {
                id: 'mux-track-safe',
                type: 'text',
                text_type: 'subtitles',
                status: 'ready',
                language_code: 'ar',
                name: 'Arabic',
                passthrough: 'caption-safe',
              },
              { id: 'audio-track', type: 'audio', status: 'ready' },
            ],
          },
        }),
      }),
    );
    const gateway = new HttpMuxIngestionGateway(config);

    await expect(gateway.getTextTracks('asset-safe-id')).resolves.toEqual([
      {
        id: 'mux-track-safe',
        state: 'ready',
        languageCode: 'ar',
        name: 'Arabic',
        passthrough: 'caption-safe',
      },
    ]);
  });

  it('deletes only the requested Mux subtitle track', async () => {
    const fetchMock = vi.fn().mockResolvedValue({ ok: true, status: 204 });
    vi.stubGlobal('fetch', fetchMock);
    const gateway = new HttpMuxIngestionGateway(config);

    await gateway.deleteTextTrack('asset-safe-id', 'caption-track-safe');

    expect(fetchMock).toHaveBeenCalledWith(
      expect.stringContaining('/assets/asset-safe-id/tracks/caption-track-safe'),
      expect.objectContaining({ method: 'DELETE' }),
    );
  });

  it.each(['480p', '720p'] as const)(
    'creates the exact %s static rendition',
    async (resolution) => {
      const fetchMock = vi.fn().mockResolvedValue({ ok: true, status: 201 });
      vi.stubGlobal('fetch', fetchMock);
      const gateway = new HttpMuxIngestionGateway(config);

      await gateway.createStaticRendition('asset-safe-id', resolution);

      expect(fetchMock).toHaveBeenCalledTimes(1);
      const [, request] = fetchMock.mock.calls[0] as [string, RequestInit];
      expect(JSON.parse(String(request.body))).toEqual({ resolution });
    },
  );

  it('parses current array static-rendition statuses', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn().mockResolvedValue({
        ok: true,
        status: 200,
        json: async () => ({
          data: {
            static_renditions: [
              {
                id: 'rendition-480',
                resolution: '480p',
                status: 'ready',
                name: '480p.mp4',
              },
              {
                id: 'rendition-720',
                resolution: '720p',
                status: 'skipped',
                name: '720p.mp4',
              },
            ],
          },
        }),
      }),
    );
    const gateway = new HttpMuxIngestionGateway(config);

    await expect(gateway.getStaticRenditions('asset-safe-id')).resolves.toEqual(
      [
        {
          id: 'rendition-480',
          resolution: '480p',
          state: 'ready',
          name: '480p.mp4',
        },
        {
          id: 'rendition-720',
          resolution: '720p',
          state: 'skipped',
          name: '720p.mp4',
        },
      ],
    );
  });

  it(
    'parses files static renditions by resolution, not resolution tier',
    async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          status: 200,
          json: async () => ({
            data: {
              static_renditions: {
                files: [
                  {
                    id: 'rendition-360',
                    resolution: '360p',
                    resolution_tier: '720p',
                    status: 'ready',
                    name: '360p.mp4',
                  },
                  {
                    id: 'rendition-480',
                    resolution: '480p',
                    status: 'preparing',
                    name: '480p.mp4',
                  },
                  {
                    id: 'rendition-720',
                    resolution: '720p',
                    status: 'errored',
                    name: '720p.mp4',
                  },
                ],
              },
            },
          }),
        }),
      );
      const gateway = new HttpMuxIngestionGateway(config);

      await expect(
        gateway.getStaticRenditions('asset-safe-id'),
      ).resolves.toEqual([
        {
          id: 'rendition-360',
          resolution: '360p',
          state: 'ready',
          name: '360p.mp4',
        },
        {
          id: 'rendition-480',
          resolution: '480p',
          state: 'preparing',
          name: '480p.mp4',
        },
        {
          id: 'rendition-720',
          resolution: '720p',
          state: 'errored',
          name: '720p.mp4',
        },
      ]);
    },
  );
});
