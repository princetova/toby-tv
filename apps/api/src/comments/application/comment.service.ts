import { Inject, Injectable } from "@nestjs/common";

import type { FirebaseIdentity } from "../../auth/domain/auth.models.js";
import { ApiHttpException } from "../../common/http/api-http.exception.js";
import type {
  CommentReportReason,
  CommentSort,
  CommentTarget,
  ViewerProfileContext,
} from "../domain/comment.models.js";
import {
  COMMENT_REPOSITORY,
  type CommentRepository,
} from "../domain/comment.ports.js";

export interface CommentPageRequest {
  readonly limit: number;
  readonly cursor?: string;
}

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

@Injectable()
export class CommentService {
  constructor(
    @Inject(COMMENT_REPOSITORY)
    private readonly repository: CommentRepository,
  ) {}

  async list(
    identity: FirebaseIdentity,
    titleId: string,
    input: CommentPageRequest & { readonly sort: CommentSort },
  ) {
    const viewer = await this.viewer(identity);
    await this.assertVisibleMovie(titleId);
    const page = await this.repository.listTopLevel({
      titleId,
      viewerProfileId: viewer.profileId,
      sort: input.sort,
      limit: input.limit,
      ...(input.cursor
        ? {
            afterId: this.decodeCursor(
              input.cursor,
              input.sort,
              `title:${titleId}`,
            ),
          }
        : {}),
    });
    return {
      items: page.items,
      nextCursor: this.nextCursor(page, input.sort, `title:${titleId}`),
      totalCount: page.totalCount ?? 0,
    };
  }

  async listReplies(
    identity: FirebaseIdentity,
    commentId: string,
    input: CommentPageRequest,
  ) {
    const viewer = await this.viewer(identity);
    const target = await this.target(commentId);
    if (target.moderationState === "MODERATED") this.commentUnavailable();
    const rootId = target.parentCommentId ?? target.id;
    const page = await this.repository.listReplies({
      parentCommentId: rootId,
      viewerProfileId: viewer.profileId,
      limit: input.limit,
      ...(input.cursor
        ? {
            afterId: this.decodeCursor(
              input.cursor,
              "NEWEST",
              `replies:${rootId}`,
            ),
          }
        : {}),
    });
    return {
      items: page.items,
      nextCursor: this.nextCursor(page, "NEWEST", `replies:${rootId}`),
    };
  }

  async create(identity: FirebaseIdentity, titleId: string, body: string) {
    const viewer = await this.viewer(identity);
    await this.assertVisibleMovie(titleId);
    return this.repository.create({
      titleId,
      profileId: viewer.profileId,
      parentCommentId: null,
      body: this.body(body),
    });
  }

  async reply(identity: FirebaseIdentity, commentId: string, body: string) {
    const viewer = await this.viewer(identity);
    const target = await this.target(commentId);
    if (target.moderationState !== "VISIBLE") this.commentUnavailable();
    return this.repository.create({
      titleId: target.titleId,
      profileId: viewer.profileId,
      parentCommentId: target.parentCommentId ?? target.id,
      body: this.body(body),
    });
  }

  async edit(identity: FirebaseIdentity, commentId: string, body: string) {
    const viewer = await this.viewer(identity);
    const target = await this.target(commentId);
    this.assertOwner(target, viewer);
    if (target.moderationState !== "VISIBLE") this.commentUnavailable();
    const updated = await this.repository.update({
      commentId,
      viewerProfileId: viewer.profileId,
      body: this.body(body),
      editedAt: new Date(),
    });
    if (!updated) this.commentUnavailable();
    return updated;
  }

  async remove(identity: FirebaseIdentity, commentId: string) {
    const viewer = await this.viewer(identity);
    const target = await this.target(commentId);
    this.assertOwner(target, viewer);
    const deleted = await this.repository.softDelete({
      commentId,
      viewerProfileId: viewer.profileId,
    });
    if (!deleted) this.commentUnavailable();
    return deleted;
  }

  async like(identity: FirebaseIdentity, commentId: string, liked: boolean) {
    const viewer = await this.viewer(identity);
    const target = await this.target(commentId);
    if (target.moderationState !== "VISIBLE") this.commentUnavailable();
    const updated = await this.repository.setLike({
      commentId,
      viewerProfileId: viewer.profileId,
      liked,
    });
    if (!updated) this.commentUnavailable();
    return updated;
  }

  async report(
    identity: FirebaseIdentity,
    commentId: string,
    reason: CommentReportReason,
  ) {
    const viewer = await this.viewer(identity);
    const target = await this.target(commentId);
    if (target.moderationState !== "VISIBLE") this.commentUnavailable();
    if (target.profileId === viewer.profileId) {
      throw new ApiHttpException(
        "COMMENT_REPORT_NOT_ALLOWED",
        "This comment cannot be reported.",
        400,
      );
    }
    await this.repository.report({
      commentId,
      reportingProfileId: viewer.profileId,
      reason,
    });
    return { reported: true };
  }

  private async viewer(
    identity: FirebaseIdentity,
  ): Promise<ViewerProfileContext> {
    this.assertVerified(identity);
    const viewer = await this.repository.findViewer(identity.uid);
    if (!viewer) {
      throw new ApiHttpException(
        "VIEWING_PROFILE_REQUIRED",
        "A viewing profile is required.",
        403,
      );
    }
    return viewer;
  }

  private async target(commentId: string): Promise<CommentTarget> {
    const target = await this.repository.findVisibleTarget(
      commentId,
      new Date(),
    );
    if (!target) this.commentUnavailable();
    return target;
  }

  private async assertVisibleMovie(titleId: string): Promise<void> {
    if (!(await this.repository.isVisibleMovie(titleId, new Date()))) {
      throw new ApiHttpException(
        "CONTENT_NOT_AVAILABLE",
        "This title is not available.",
        404,
      );
    }
  }

  private assertVerified(identity: FirebaseIdentity): void {
    if (!identity.emailVerified) {
      throw new ApiHttpException(
        "EMAIL_NOT_VERIFIED",
        "Verify your email before continuing.",
        403,
      );
    }
  }

  private assertOwner(
    target: CommentTarget,
    viewer: ViewerProfileContext,
  ): void {
    if (target.profileId !== viewer.profileId) {
      throw new ApiHttpException(
        "COMMENT_FORBIDDEN",
        "You do not have permission to change this comment.",
        403,
      );
    }
  }

  private body(value: string): string {
    const body = value.trim();
    if (body.length === 0 || body.length > 2000) {
      throw new ApiHttpException(
        "COMMENT_BODY_INVALID",
        "Enter a comment between 1 and 2000 characters.",
        400,
      );
    }
    return body;
  }

  private nextCursor(
    page: {
      readonly items: readonly { readonly id: string }[];
      readonly hasMore: boolean;
    },
    sort: CommentSort,
    scope: string,
  ): string | null {
    const last = page.items.at(-1);
    return page.hasMore && last
      ? Buffer.from(
          JSON.stringify({ id: last.id, sort, scope }),
          "utf8",
        ).toString("base64url")
      : null;
  }

  private decodeCursor(
    value: string,
    sort: CommentSort,
    scope: string,
  ): string {
    try {
      const decoded = JSON.parse(
        Buffer.from(value, "base64url").toString("utf8"),
      ) as { id?: unknown; sort?: unknown; scope?: unknown };
      if (
        typeof decoded.id !== "string" ||
        !uuidPattern.test(decoded.id) ||
        decoded.sort !== sort ||
        decoded.scope !== scope
      ) {
        throw new Error("INVALID_CURSOR");
      }
      return decoded.id;
    } catch {
      throw new ApiHttpException(
        "INVALID_COMMENT_CURSOR",
        "The comment cursor is invalid.",
        400,
      );
    }
  }

  private commentUnavailable(): never {
    throw new ApiHttpException(
      "COMMENT_NOT_AVAILABLE",
      "This comment is not available.",
      404,
    );
  }
}
