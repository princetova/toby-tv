import type {
  FindPlayableContentInput,
  PlayableContent,
  PlaybackSession,
  MuxDownloadSession,
  MuxArtworkSession,
  MuxThumbnailSession,
  SignMuxArtworkInput,
  SignMuxThumbnailInput,
  SignMuxDownloadInput,
  SignMuxPlaybackInput,
} from './playback.models.js';

export const PLAYBACK_REPOSITORY = Symbol('PLAYBACK_REPOSITORY');
export const MUX_PLAYBACK_SIGNER = Symbol('MUX_PLAYBACK_SIGNER');

export interface PlaybackRepository {
  findPlayableContent(
    input: FindPlayableContentInput,
  ): Promise<PlayableContent | null>;
}

export interface MuxPlaybackSigner {
  createSession(input: SignMuxPlaybackInput): Promise<PlaybackSession>;
  createDownload(input: SignMuxDownloadInput): Promise<MuxDownloadSession>;
  createArtwork(input: SignMuxArtworkInput): MuxArtworkSession;
  createThumbnail(input: SignMuxThumbnailInput): MuxThumbnailSession;
}
