import type {
  FindPlayableContentInput,
  PlayableContent,
  PlaybackSession,
  MuxArtworkSession,
  SignMuxArtworkInput,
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
  createArtwork(input: SignMuxArtworkInput): MuxArtworkSession;
}
