import { seededMoodVibeIds } from '../../mood-vibes/domain/seeded-mood-vibe-identities.js';

export const blindBoxMoods = [
  'CHILL',
  'FUNNY',
  'SCARY',
  'MIND_BENDING',
  'ROMANTIC',
  'INTENSE',
  'SURPRISE',
] as const;

export type BlindBoxMood = (typeof blindBoxMoods)[number];

export const blindBoxMoodVibeIds: Readonly<
  Record<BlindBoxMood, readonly string[]>
> = {
  CHILL: [
    seededMoodVibeIds.comfortWatch,
    seededMoodVibeIds.easyWatch,
    seededMoodVibeIds.rainyNight,
  ],
  FUNNY: [seededMoodVibeIds.needALaugh],
  SCARY: [seededMoodVibeIds.keepMeAwake],
  MIND_BENDING: [
    seededMoodVibeIds.mindBending,
    seededMoodVibeIds.weirdAndUnpredictable,
  ],
  ROMANTIC: [seededMoodVibeIds.dateNight],
  INTENSE: [seededMoodVibeIds.adrenaline],
  SURPRISE: [],
};

export interface BlindBoxPickPresentation {
  readonly mood: BlindBoxMood;
  readonly item: {
    readonly id: string;
    readonly kind: 'MOVIE';
    readonly title: string;
    readonly slug: string;
    readonly synopsis: string;
    readonly releaseYear: number;
    readonly maturityRating: string;
    readonly runtimeMinutes: number | null;
    readonly posterRef: string | null;
    readonly backdropRef: string | null;
    readonly artworkExpiresAt: Date | null;
    readonly posterArtworkExpiresAt: Date | null;
    readonly backdropArtworkExpiresAt: Date | null;
    readonly playbackAvailable: true;
    readonly licenceName: string | null;
    readonly attributionText: string | null;
    readonly rightsSourceUrl: string | null;
    readonly availableFrom: Date | null;
    readonly availableUntil: Date | null;
    readonly genres: readonly { readonly name: string; readonly slug: string }[];
  } | null;
}
