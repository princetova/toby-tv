import type { CaptionTrackStatus } from '../../generated/prisma/enums.js';

export const subtitleLanguages = {
  en: 'English',
  fr: 'French',
  es: 'Spanish',
  pt: 'Portuguese',
  ar: 'Arabic',
  de: 'German',
} as const;

export type SubtitleLanguageCode = keyof typeof subtitleLanguages;

export interface SafeCaptionTrack {
  readonly id: string;
  readonly mediaAssetId: string;
  readonly languageCode: SubtitleLanguageCode;
  readonly displayLabel: string;
  readonly status: CaptionTrackStatus;
  readonly replacementStatus: CaptionTrackStatus | null;
  readonly createdAt: Date;
  readonly updatedAt: Date;
}

export interface CaptionUploadSession {
  readonly captionTrack: SafeCaptionTrack;
  readonly uploadUrl: string;
  readonly expiresAt: Date;
  readonly requiredHeaders: Readonly<Record<string, string>>;
}
