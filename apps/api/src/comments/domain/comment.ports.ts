import type {
  CommentMediaPresentation,
  CommentPage,
  CommentReportReason,
  CommentSort,
  CommentTarget,
  CommentRecordTarget,
  ViewerComment,
  ViewerProfileContext,
} from "./comment.models.js";

export const COMMENT_REPOSITORY = Symbol("COMMENT_REPOSITORY");

export interface ListCommentsInput {
  readonly target: CommentTarget;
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
  isVisibleEpisode(episodeId: string, now: Date): Promise<boolean>;
  findVisibleTarget(
    commentId: string,
    now: Date,
  ): Promise<CommentRecordTarget | null>;
  listTopLevel(input: ListCommentsInput): Promise<CommentPage>;
  listReplies(input: ListRepliesInput): Promise<CommentPage>;
  create(input: {
    readonly target: CommentTarget;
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
    readonly target?: CommentTarget;
    readonly notificationRecipientProfileId?: string;
  }): Promise<ViewerComment | null>;
  report(input: {
    readonly commentId: string;
    readonly reportingProfileId: string;
    readonly reason: CommentReportReason;
  }): Promise<void>;
}
