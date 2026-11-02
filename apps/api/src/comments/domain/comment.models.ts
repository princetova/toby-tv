export type CommentSort = 'NEWEST' | 'TOP';
export type CommentTarget =
  | { readonly kind: 'MOVIE'; readonly titleId: string }
  | { readonly kind: 'EPISODE'; readonly episodeId: string };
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
  readonly titleId: string | null;
  readonly episodeId: string | null;
  readonly parentCommentId: string | null;
  readonly body: string;
  readonly media: CommentMediaPresentation | null;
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

export interface CommentMediaInput {
  readonly type: "GIF" | "STICKER";
  readonly provider: "TENOR" | "TOBY_TV";
  readonly mediaId: string;
}

export interface CommentMediaPresentation {
  readonly type: "GIF" | "STICKER";
  readonly source: "TENOR" | "TOBY_TV";
  readonly mediaId: string;
  readonly previewRef: string;
  readonly mediaRef: string;
  readonly width: number;
  readonly height: number;
  readonly altText?: string;
}

export interface CommentPage {
  readonly items: readonly ViewerComment[];
  readonly hasMore: boolean;
  readonly totalCount?: number;
}

export interface ViewerProfileContext {
  readonly profileId: string;
}

export interface CommentRecordTarget {
  readonly id: string;
  readonly target: CommentTarget;
  readonly profileId: string;
  readonly parentCommentId: string | null;
  readonly moderationState: CommentModerationState;
  readonly hasMedia?: boolean;
}
