export type CommentSort = 'NEWEST' | 'TOP';
export type CommentModerationState = 'VISIBLE' | 'DELETED' | 'MODERATED';
export type CommentReportReason =
  | 'SPAM'
  | 'HARASSMENT'
  | 'HATE_ABUSE'
  | 'SEXUAL_INAPPROPRIATE'
  | 'OTHER';

export interface CommentAuthor {
  readonly publicProfileId: string | null;
  readonly displayName: string;
  readonly avatarRef: string | null;
}

export interface ViewerComment {
  readonly id: string;
  readonly titleId: string;
  readonly parentCommentId: string | null;
  readonly body: string;
  readonly author: CommentAuthor;
  readonly createdAt: Date;
  readonly updatedAt: Date;
  readonly edited: boolean;
  readonly deleted: boolean;
  readonly likeCount: number;
  readonly replyCount: number;
  readonly likedByViewer: boolean;
  readonly ownedByViewer: boolean;
}

export interface CommentPage {
  readonly items: readonly ViewerComment[];
  readonly hasMore: boolean;
  readonly totalCount?: number;
}

export interface ViewerProfileContext {
  readonly profileId: string;
}

export interface CommentTarget {
  readonly id: string;
  readonly titleId: string;
  readonly profileId: string;
  readonly parentCommentId: string | null;
  readonly moderationState: CommentModerationState;
}
