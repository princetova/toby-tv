import type {
  CommentMediaPresentation,
  CommentPage,
  CommentReportReason,
  CommentSort,
  CommentTarget,
  ViewerComment,
  ViewerProfileContext,
} from "./comment.models.js";

export const COMMENT_REPOSITORY = Symbol("COMMENT_REPOSITORY");

export interface ListCommentsInput {
  readonly titleId: string;
  readonly viewerProfileId: string;
  readonly sort: CommentSort;
  readonly limit: number;
  readonly afterId?: string;
}

export interface ListRepliesInput {
  readonly parentCommentId: string;
  readonly viewerProfileId: string;
  readonly limit: number;
  readonly afterId?: string;
}

export interface CommentRepository {
  findViewer(firebaseUid: string): Promise<ViewerProfileContext | null>;
  isVisibleMovie(titleId: string, now: Date): Promise<boolean>;
  findVisibleTarget(
    commentId: string,
    now: Date,
  ): Promise<CommentTarget | null>;
  listTopLevel(input: ListCommentsInput): Promise<CommentPage>;
  listReplies(input: ListRepliesInput): Promise<CommentPage>;
  create(input: {
    readonly titleId: string;
    readonly profileId: string;
    readonly parentCommentId: string | null;
    readonly body: string;
    readonly media?: CommentMediaPresentation | null;
    readonly notificationRecipientProfileId?: string;
  }): Promise<ViewerComment>;
  update(input: {
    readonly commentId: string;
    readonly viewerProfileId: string;
    readonly body: string;
    readonly removeMedia: boolean;
    readonly editedAt: Date;
  }): Promise<ViewerComment | null>;
  softDelete(input: {
    readonly commentId: string;
    readonly viewerProfileId: string;
  }): Promise<ViewerComment | null>;
  setLike(input: {
    readonly commentId: string;
    readonly viewerProfileId: string;
    readonly liked: boolean;
    readonly titleId?: string;
    readonly notificationRecipientProfileId?: string;
  }): Promise<ViewerComment | null>;
  report(input: {
    readonly commentId: string;
    readonly reportingProfileId: string;
    readonly reason: CommentReportReason;
  }): Promise<void>;
}
