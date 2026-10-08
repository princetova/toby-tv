import { createPrivateKey, sign, type KeyObject } from "node:crypto";

import { Inject, Injectable } from "@nestjs/common";

import { APP_CONFIG, type AppConfig } from "../../config/app-config.js";
import type {
  MuxDownloadSession,
  MuxArtworkSession,
  MuxThumbnailSession,
  PlaybackSession,
  SignMuxArtworkInput,
  SignMuxDownloadInput,
  SignMuxPlaybackInput,
  SignMuxThumbnailInput,
} from "../domain/playback.models.js";
import type { MuxPlaybackSigner } from "../domain/playback.ports.js";

function encode(value: object): string {
  return Buffer.from(JSON.stringify(value), "utf8").toString("base64url");
}

@Injectable()
export class Rs256MuxPlaybackSigner implements MuxPlaybackSigner {
  private readonly keyId: string;
  private readonly privateKey: KeyObject;

  constructor(@Inject(APP_CONFIG) config: AppConfig) {
    this.keyId = config.mux.signingKeyId;
    this.privateKey = createPrivateKey(
      Buffer.from(config.mux.signingPrivateKeyBase64, "base64"),
    );
    if (this.privateKey.asymmetricKeyType !== "rsa") {
      throw new Error("MUX_SIGNING_PRIVATE_KEY_BASE64 must contain an RSA key");
    }
  }

  async createSession(input: SignMuxPlaybackInput): Promise<PlaybackSession> {
    const { token, expiresAtSeconds } = this.signToken(input, "v");
    const playbackUrl = new URL(
      `https://stream.mux.com/${encodeURIComponent(input.playbackId)}.m3u8`,
    );
    playbackUrl.searchParams.set("token", token);
    if (input.defaultSubtitleLanguageCode) {
      playbackUrl.searchParams.set(
        'default_subtitles_lang',
        input.defaultSubtitleLanguageCode,
      );
    }
    return {
      playbackUrl: playbackUrl.toString(),
      expiresAt: new Date(expiresAtSeconds * 1000).toISOString(),
    };
  }

  async createDownload(
    input: SignMuxDownloadInput,
  ): Promise<MuxDownloadSession> {
    if (!/^[A-Za-z0-9._-]+\.mp4$/.test(input.renditionName)) {
      throw new Error("MUX_STATIC_RENDITION_NAME_INVALID");
    }
    const { token, expiresAtSeconds } = this.signToken(input, "v");
    const downloadUrl = new URL(
      `https://stream.mux.com/${encodeURIComponent(input.playbackId)}/${encodeURIComponent(input.renditionName)}`,
    );
    downloadUrl.searchParams.set("token", token);
    return {
      downloadUrl: downloadUrl.toString(),
      expiresAt: new Date(expiresAtSeconds * 1000).toISOString(),
    };
  }

  createArtwork(input: SignMuxArtworkInput): MuxArtworkSession {
    const poster = this.createThumbnail({
      ...input,
      timeSeconds: 10,
      width: 600,
      height: 900,
      fitMode: 'smartcrop',
    });
    const backdrop = this.createThumbnail({
      ...input,
      timeSeconds: 10,
      width: 1280,
      height: 720,
      fitMode: 'smartcrop',
    });
    return {
      posterUrl: poster.thumbnailUrl,
      backdropUrl: backdrop.thumbnailUrl,
      expiresAt: poster.expiresAt,
    };
  }

  createThumbnail(input: SignMuxThumbnailInput): MuxThumbnailSession {
    const { token, expiresAtSeconds } = this.signToken(input, 't', {
      time: input.timeSeconds,
      width: input.width,
      height: input.height,
      fit_mode: input.fitMode,
    });
    const thumbnailUrl = new URL(
      `https://image.mux.com/${encodeURIComponent(input.playbackId)}/thumbnail.jpg`,
    );
    thumbnailUrl.searchParams.set('token', token);
    return {
      thumbnailUrl: thumbnailUrl.toString(),
      expiresAt: new Date(expiresAtSeconds * 1000),
    };
  }

  private signToken(
    input: SignMuxPlaybackInput,
    audience: "v" | "t",
    imageParams?: {
      readonly time: number;
      readonly width: number;
      readonly height: number;
      readonly fit_mode: 'crop' | 'smartcrop';
    },
  ): { token: string; expiresAtSeconds: number } {
    const expiresAtSeconds =
      Math.floor(input.now.getTime() / 1000) + input.ttlSeconds;
    const header = encode({ alg: "RS256", typ: "JWT", kid: this.keyId });
    const payload = encode({
      sub: input.playbackId,
      aud: audience,
      exp: expiresAtSeconds,
      kid: this.keyId,
      ...(audience === "v" && input.maxResolution
        ? { max_resolution: input.maxResolution }
        : {}),
      ...(audience === 't' && imageParams ? imageParams : {}),
    });
    const unsignedToken = `${header}.${payload}`;
    const signature = sign(
      "RSA-SHA256",
      Buffer.from(unsignedToken, "utf8"),
      this.privateKey,
    ).toString("base64url");
    return { token: `${unsignedToken}.${signature}`, expiresAtSeconds };
  }
}
