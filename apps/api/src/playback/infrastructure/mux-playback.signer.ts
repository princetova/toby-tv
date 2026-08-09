import { createPrivateKey, sign, type KeyObject } from 'node:crypto';

import { Inject, Injectable } from '@nestjs/common';

import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import type {
  PlaybackSession,
  SignMuxPlaybackInput,
} from '../domain/playback.models.js';
import type { MuxPlaybackSigner } from '../domain/playback.ports.js';

function encode(value: object): string {
  return Buffer.from(JSON.stringify(value), 'utf8').toString('base64url');
}

@Injectable()
export class Rs256MuxPlaybackSigner implements MuxPlaybackSigner {
  private readonly keyId: string;
  private readonly privateKey: KeyObject;

  constructor(@Inject(APP_CONFIG) config: AppConfig) {
    this.keyId = config.mux.signingKeyId;
    this.privateKey = createPrivateKey(
      Buffer.from(config.mux.signingPrivateKeyBase64, 'base64'),
    );
    if (this.privateKey.asymmetricKeyType !== 'rsa') {
      throw new Error('MUX_SIGNING_PRIVATE_KEY_BASE64 must contain an RSA key');
    }
  }

  async createSession(
    input: SignMuxPlaybackInput,
  ): Promise<PlaybackSession> {
    const expiresAtSeconds =
      Math.floor(input.now.getTime() / 1000) + input.ttlSeconds;
    const header = encode({ alg: 'RS256', typ: 'JWT', kid: this.keyId });
    const payload = encode({
      sub: input.playbackId,
      aud: 'v',
      exp: expiresAtSeconds,
      kid: this.keyId,
    });
    const unsignedToken = `${header}.${payload}`;
    const signature = sign(
      'RSA-SHA256',
      Buffer.from(unsignedToken, 'utf8'),
      this.privateKey,
    ).toString('base64url');
    const token = `${unsignedToken}.${signature}`;
    const playbackUrl = new URL(
      `https://stream.mux.com/${encodeURIComponent(input.playbackId)}.m3u8`,
    );
    playbackUrl.searchParams.set('token', token);
    return {
      playbackUrl: playbackUrl.toString(),
      expiresAt: new Date(expiresAtSeconds * 1000).toISOString(),
    };
  }
}
