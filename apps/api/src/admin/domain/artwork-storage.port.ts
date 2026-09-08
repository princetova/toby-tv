export const ARTWORK_STORAGE = Symbol('ARTWORK_STORAGE');

export type ArtworkMimeType = 'image/jpeg' | 'image/png' | 'image/webp';

export interface ArtworkUploadAuthorization {
  readonly storageKey: string;
  readonly uploadUrl: string;
  readonly expiresAt: Date;
  readonly requiredHeaders: Readonly<Record<string, string>>;
}

export interface StoredArtworkObject {
  readonly etag?: string;
  readonly storageKey: string;
  readonly contentType: string;
  readonly fileSizeBytes: number;
  readonly bytes: Uint8Array;
}

export interface ArtworkStorage {
  createUploadAuthorization(input: {
    enforceContentLength?: boolean;
    storageKey: string;
    mimeType: ArtworkMimeType;
    fileSizeBytes: number;
    expiresAt: Date;
  }): Promise<ArtworkUploadAuthorization>;
  inspect(storageKey: string): Promise<StoredArtworkObject>;
  publicReference(storageKey: string, version: number): string;
}
