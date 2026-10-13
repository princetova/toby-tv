import { Inject, Injectable, Optional } from "@nestjs/common";

import type { FirebaseIdentity } from "../../auth/domain/auth.models.js";
import { ApiHttpException } from "../../common/http/api-http.exception.js";
import { SocialMediaService } from "../../social-media/application/social-media.service.js";
import type {
  CommentMediaInput,
  CommentMediaPresentation,
  CommentReportReason,
  CommentSort,
  CommentTarget,
  CommentRecordTarget,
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

type CommentContentInput =
  | string
  | { readonly body?: string; readonly media?: CommentMediaInput };
type CommentEditInput =
  | string
  | { readonly body?: string; readonly removeMedia?: boolean };

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

@Injectable()
export class CommentService {
  constructor(
    @Inject(COMMENT_REPOSITORY)
    private readonly repository: CommentRepository,
    @Optional() private readonly socialMedia?: SocialMediaService,
  ) {}

  async list(
    identity: FirebaseIdentity,
    titleId: string,
    input: CommentPageRequest & { readonly sort: CommentSort },
  ) {
    const viewer = await this.viewer(identity);
    const target: CommentTarget = { kind: 'MOVIE', titleId };
    await this.assertVisibleTarget(target);
    const page = await this.repository.listTopLevel({
      target,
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

  async listEpisode(
    identity: FirebaseIdentity,
    episodeId: string,
    input: CommentPageRequest & { readonly sort: CommentSort },
  ) {
    const viewer = await this.viewer(identity);
    const target: CommentTarget = { kind: 'EPISODE', episodeId };
    await this.assertVisibleTarget(target);
    const page = await this.repository.listTopLevel({
      target,
      viewerProfileId: viewer.profileId,
      sort: input.sort,
      limit: input.limit,
      ...(input.cursor
        ? { afterId: this.decodeCursor(input.cursor, input.sort, `episode:${episodeId}`) }
        : {}),
    });
    return {
      items: page.items,
      nextCursor: this.nextCursor(page, input.sort, `episode:${episodeId}`),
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

  async create(
    identity: FirebaseIdentity,
    titleId: string,
    input: CommentContentInput,
  ) {
    const viewer = await this.viewer(identity);
    const target: CommentTarget = { kind: 'MOVIE', titleId };
    await this.assertVisibleTarget(target);
    const content = await this.content(input);
    return this.repository.create({
      target,
      profileId: viewer.profileId,
      parentCommentId: null,
      body: content.body,
      media: content.media,
    });
  }

  async createEpisode(
    identity: FirebaseIdentity,
    episodeId: string,
    input: CommentContentInput,
  ) {
    const viewer = await this.viewer(identity);
    const target: CommentTarget = { kind: 'EPISODE', episodeId };
    await this.assertVisibleTarget(target);
    const content = await this.content(input);
    return this.repository.create({
      target,
      profileId: viewer.profileId,
      parentCommentId: null,
      body: content.body,
      media: content.media,
    });
  }

  async reply(
    identity: FirebaseIdentity,
    commentId: string,
    input: CommentContentInput,
  ) {
    const viewer = await this.viewer(identity);
    const target = await this.target(commentId);
    if (target.moderationState !== "VISIBLE") this.commentUnavailable();
    const content = await this.content(input);
    return this.repository.create({
      target: target.target,
      profileId: viewer.profileId,
      parentCommentId: target.parentCommentId ?? target.id,
      body: content.body,
      media: content.media,
      notificationRecipientProfileId: target.profileId,
    });
  }

  async edit(
    identity: FirebaseIdentity,
    commentId: string,
    input: CommentEditInput,
  ) {
    const viewer = await this.viewer(identity);
    const target = await this.target(commentId);
    this.assertOwner(target, viewer);
    if (target.moderationState !== "VISIBLE") this.commentUnavailable();
    const edit = typeof input === "string" ? { body: input } : input;
    const removeMedia = edit.removeMedia === true;
    const updated = await this.repository.update({
      commentId,
      viewerProfileId: viewer.profileId,
      body: this.body(
        edit.body ?? "",
        Boolean(target.hasMedia) && !removeMedia,
      ),
      removeMedia,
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
      target: target.target,
      notificationRecipientProfileId: target.profileId,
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

  private async target(commentId: string): Promise<CommentRecordTarget> {
    const target = await this.repository.findVisibleTarget(
      commentId,
      new Date(),
    );
    if (!target) this.commentUnavailable();
    return target;
  }

  private async assertVisibleTarget(target: CommentTarget): Promise<void> {
    const visible = target.kind === 'MOVIE'
      ? await this.repository.isVisibleMovie(target.titleId, new Date())
      : await this.repository.isVisibleEpisode(target.episodeId, new Date());
    if (!visible) {
      throw new ApiHttpException(
        "CONTENT_NOT_AVAILABLE",
        "This content is not available.",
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
    target: CommentRecordTarget,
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

  private async content(input: CommentContentInput): Promise<{
    body: string;
    media: CommentMediaPresentation | null;
  }> {
    const value = typeof input === "string" ? { body: input } : input;
    const media = value.media ? await this.resolveMedia(value.media) : null;
    return { body: this.body(value.body ?? "", media !== null), media };
  }

  private async resolveMedia(
    media: CommentMediaInput,
  ): Promise<CommentMediaPresentation> {
    if (!this.socialMedia) {
      throw new ApiHttpException(
        "SOCIAL_MEDIA_UNAVAILABLE",
        "This media item is unavailable.",
        404,
      );
    }
    return this.socialMedia.resolve({
      type: media.type,
      provider: media.provider,
      mediaId: media.mediaId,
    });
  }

  private body(value: string, allowEmpty = false): string {
    const body = value.trim();
    if ((!allowEmpty && body.length === 0) || body.length > 2000) {
      throw new ApiHttpException(
        "COMMENT_BODY_INVALID",
        "Add text or one media item. Text can be up to 2000 characters.",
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
