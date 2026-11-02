export interface ViewerMoodVibePresentation {
  readonly id: string;
  readonly emoji: string;
  readonly label: string;
  readonly description: string | null;
  readonly displayOrder: number;
}

export interface AdminMoodVibePresentation extends ViewerMoodVibePresentation {
  readonly enabled: boolean;
  readonly createdAt: Date;
  readonly updatedAt: Date;
}

export interface AdminTitleMoodVibes {
  readonly titleId: string;
  readonly vocabulary: readonly AdminMoodVibePresentation[];
  readonly selectedVibeIds: readonly string[];
}

export interface MoodVibeTitleCursor {
  readonly releaseYear: number;
  readonly id: string;
}
