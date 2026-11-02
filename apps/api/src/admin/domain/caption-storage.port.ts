import type {
  ArtworkUploadAuthorization,
  StoredArtworkObject,
} from './artwork-storage.port.js';

export const CAPTION_STORAGE = Symbol('CAPTION_STORAGE');

export type CaptionMimeType = 'text/vtt' | 'application/x-subrip';

export interface CaptionStorage {
  createUploadAuthorization(input: {
    enforceContentLength?: boolean;
    storageKey: string;
    mimeType: CaptionMimeType;
    fileSizeBytes: number;
    expiresAt: Date;
  }): Promise<ArtworkUploadAuthorization>;
  inspect(storageKey: string): Promise<StoredArtworkObject>;
  createReadAuthorization(storageKey: string, expiresAt: Date): Promise<string>;
}
