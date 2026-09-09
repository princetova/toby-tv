export interface MicroReviewTagPresentation {
  readonly id: string;
  readonly emoji: string;
  readonly label: string;
  readonly enabled: boolean;
  readonly displayOrder: number;
}

export interface MicroReviewAggregate extends MicroReviewTagPresentation {
  readonly voteCount: number;
  readonly percentage: number | null;
}

export interface MovieMicroReviewSummary {
  readonly reviewerCount: number;
  readonly showPercentages: boolean;
  readonly eligible: boolean;
  readonly activeTags: readonly MicroReviewTagPresentation[];
  readonly selectedTagIds: readonly string[];
  readonly topTags: readonly MicroReviewAggregate[];
}
