import { describe, expect, it, vi } from "vitest";

import type { FirebaseIdentity } from "../src/auth/domain/auth.models.js";
import { AccessTokenGuard } from "../src/auth/presentation/access-token.guard.js";
import { CommentService } from "../src/comments/application/comment.service.js";
import type {
  CommentPage,
  CommentReportReason,
  CommentSort,
  CommentTarget,
  ViewerComment,
  ViewerProfileContext,
} from "../src/comments/domain/comment.models.js";
import type {
  CommentRepository,
  ListCommentsInput,
  ListRepliesInput,
} from "../src/comments/domain/comment.ports.js";
import { CommentController } from "../src/comments/presentation/comment.controller.js";
import { ApiHttpException } from "../src/common/http/api-http.exception.js";
import { NoStoreInterceptor } from "../src/common/http/no-store.interceptor.js";
import { SocialMediaService } from "../src/social-media/application/social-media.service.js";

const movieId = "10000000-0000-4000-8000-000000000001";
const otherMovieId = "20000000-0000-4000-8000-000000000001";
const episodeId = "30000000-0000-4000-8000-000000000001";
const viewerA: FirebaseIdentity = {
  uid: "viewer-a",
  email: "a@example.com",
  emailVerified: true,
};
const viewerB: FirebaseIdentity = {
  uid: "viewer-b",
  email: "b@example.com",
  emailVerified: true,
};

describe("CommentService", () => {
  it.each([
    ["GIF", "TENOR"],
    ["STICKER", "TOBY_TV"],
  ] as const)("creates canonical %s-only comments", async (type, provider) => {
    const repository = new MemoryCommentRepository();
    const resolve = vi.fn().mockResolvedValue(media(type));
    const service = new CommentService(
      repository,
      { resolve } as unknown as SocialMediaService,
    );

    const created = await service.create(viewerA, movieId, {
      media: { type, provider, mediaId: `${type.toLowerCase()}-1` },
    });

    expect(created.body).toBe("");
    expect(created.media).toEqual(media(type));
    expect(resolve).toHaveBeenCalledWith({
      type,
      provider,
      mediaId: `${type.toLowerCase()}-1`,
    });
  });

  it("supports text plus media and reads persisted media without resolving again", async () => {
    const repository = new MemoryCommentRepository();
    const resolve = vi.fn().mockResolvedValue(media("GIF"));
    const service = new CommentService(
      repository,
      { resolve } as unknown as SocialMediaService,
    );
    await service.create(viewerA, movieId, {
      body: "Perfect reaction",
      media: { type: "GIF", provider: "TENOR", mediaId: "gif-1" },
    });

    const page = await service.list(viewerA, movieId, {
      limit: 20,
      sort: "NEWEST",
    });
    expect(page.items[0]?.body).toBe("Perfect reaction");
    expect(page.items[0]?.media?.mediaId).toBe("gif-1");
    expect(resolve).toHaveBeenCalledTimes(1);
  });

  it("creates and lists comments for a visible published episode", async () => {
    const repository = new MemoryCommentRepository();
    const service = new CommentService(repository);

    const created = await service.createEpisode(viewerA, episodeId, "Dream");
    const page = await service.listEpisode(viewerB, episodeId, {
      limit: 20,
      sort: "NEWEST",
    });

    expect(created.episodeId).toBe(episodeId);
    expect(created.titleId).toBeNull();
    expect(page.items.map((item) => item.id)).toEqual([created.id]);
    repository.visibleEpisodes.delete(episodeId);
    await expectCode(
      service.listEpisode(viewerA, episodeId, { limit: 20, sort: "NEWEST" }),
      "CONTENT_NOT_AVAILABLE",
      404,
    );
  });

  it("supports text plus a canonical sticker", async () => {
    const repository = new MemoryCommentRepository();
    const service = new CommentService(
      repository,
      {
        resolve: vi.fn().mockResolvedValue(media("STICKER")),
      } as unknown as SocialMediaService,
    );

    const created = await service.create(viewerA, movieId, {
      body: "Absolute cinema",
      media: { type: "STICKER", provider: "TOBY_TV", mediaId: "sticker-1" },
    });

    expect(created.body).toBe("Absolute cinema");
    expect(created.media?.type).toBe("STICKER");
  });

  it("rejects empty content and does not persist failed media resolution", async () => {
    const repository = new MemoryCommentRepository();
    const resolve = vi.fn().mockRejectedValue(
      new ApiHttpException(
        "SOCIAL_MEDIA_UNAVAILABLE",
        "This media item is unavailable.",
        404,
      ),
    );
    const service = new CommentService(
      repository,
      { resolve } as unknown as SocialMediaService,
    );

    await expectCode(
      service.create(viewerA, movieId, {}),
      "COMMENT_BODY_INVALID",
      400,
    );
    await expectCode(
      service.create(viewerA, movieId, {
        media: { type: "GIF", provider: "TENOR", mediaId: "invalid" },
      }),
      "SOCIAL_MEDIA_UNAVAILABLE",
      404,
    );
    expect(repository.comments).toHaveLength(0);
  });

  it("creates media replies and delete tombstones redact persisted media", async () => {
    const repository = new MemoryCommentRepository();
    const service = new CommentService(
      repository,
      {
        resolve: vi.fn().mockResolvedValue(media("STICKER")),
      } as unknown as SocialMediaService,
    );
    const root = await service.create(viewerA, movieId, "Root");
    const reply = await service.reply(viewerB, root.id, {
      media: { type: "STICKER", provider: "TOBY_TV", mediaId: "sticker-1" },
    });
    expect(reply.media?.type).toBe("STICKER");

    const deleted = await service.remove(viewerB, reply.id);
    expect(deleted.body).toBe("Comment deleted");
    expect(deleted.media).toBeNull();
  });

  it("edits text while retaining media and can explicitly remove media", async () => {
    const repository = new MemoryCommentRepository();
    const service = new CommentService(
      repository,
      {
        resolve: vi.fn().mockResolvedValue(media("GIF")),
      } as unknown as SocialMediaService,
    );
    const created = await service.create(viewerA, movieId, {
      media: { type: "GIF", provider: "TENOR", mediaId: "gif-1" },
    });

    const retained = await service.edit(viewerA, created.id, {
      body: "Added context",
    });
    expect(retained.body).toBe("Added context");
    expect(retained.media?.mediaId).toBe("gif-1");

    const removed = await service.edit(viewerA, created.id, {
      body: "Text remains",
      removeMedia: true,
    });
    expect(removed.body).toBe("Text remains");
    expect(removed.media).toBeNull();
  });

  it("creates a trimmed top-level comment for the resolved profile", async () => {
    const repository = new MemoryCommentRepository();
    const service = new CommentService(repository);

    const created = await service.create(viewerA, movieId, "  Great movie  ");

    expect(created.body).toBe("Great movie");
    expect(created.parentCommentId).toBeNull();
    expect(created.ownedByViewer).toBe(true);
    expect(created.author.publicProfileId).toBeTypeOf("string");
    expect(created.author).not.toHaveProperty("profileId");
    expect(repository.comments).toHaveLength(1);
  });

  it("creates one-level replies and flattens reply-to-reply under the root", async () => {
    const repository = new MemoryCommentRepository();
    const service = new CommentService(repository);
    const root = await service.create(viewerA, movieId, "Root");
    const firstReply = await service.reply(viewerB, root.id, "Reply");
    const nestedAttempt = await service.reply(viewerA, firstReply.id, "Nested");

    expect(firstReply.parentCommentId).toBe(root.id);
    expect(nestedAttempt.parentCommentId).toBe(root.id);
    expect(
      (await service.listReplies(viewerA, root.id, { limit: 10 })).items,
    ).toHaveLength(2);
  });

  it("rejects viewers without an active profile", async () => {
    const repository = new MemoryCommentRepository();
    repository.profiles.delete(viewerA.uid);
    await expectCode(
      new CommentService(repository).create(viewerA, movieId, "Hello"),
      "VIEWING_PROFILE_REQUIRED",
      403,
    );
  });

  it.each(["   ", "x".repeat(2001)])(
    "rejects invalid comment body %s",
    async (body) => {
      await expectCode(
        new CommentService(new MemoryCommentRepository()).create(
          viewerA,
          movieId,
          body,
        ),
        "COMMENT_BODY_INVALID",
        400,
      );
    },
  );

  it("paginates top-level comments without loading replies", async () => {
    const repository = new MemoryCommentRepository();
    const service = new CommentService(repository);
    await service.create(viewerA, movieId, "One");
    await service.create(viewerA, movieId, "Two");
    await service.create(viewerA, movieId, "Three");
    const first = await service.list(viewerA, movieId, {
      limit: 2,
      sort: "NEWEST",
    });
    const second = await service.list(viewerA, movieId, {
      limit: 2,
      sort: "NEWEST",
      cursor: first.nextCursor!,
    });

    expect(first.items).toHaveLength(2);
    expect(first.totalCount).toBe(3);
    expect(first.nextCursor).toBeTypeOf("string");
    expect(second.items).toHaveLength(1);
    expect(repository.listCalls).toBe(2);
    expect(repository.targetCalls).toBe(0);
  });

  it("passes deterministic Newest and Top ordering to the repository", async () => {
    const repository = new MemoryCommentRepository();
    const service = new CommentService(repository);
    const oldPopular = await service.create(viewerA, movieId, "Popular");
    const newest = await service.create(viewerB, movieId, "Newest");
    await service.like(viewerB, oldPopular.id, true);
    await service.like(viewerA, oldPopular.id, true);

    const newestPage = await service.list(viewerA, movieId, {
      limit: 20,
      sort: "NEWEST",
    });
    const topPage = await service.list(viewerA, movieId, {
      limit: 20,
      sort: "TOP",
    });

    expect(newestPage.items[0]?.id).toBe(newest.id);
    expect(topPage.items[0]?.id).toBe(oldPopular.id);
    expect(repository.requestedSorts).toEqual(["NEWEST", "TOP"]);
  });

  it("enforces profile ownership for edit and permits owner edit", async () => {
    const repository = new MemoryCommentRepository();
    const service = new CommentService(repository);
    const comment = await service.create(viewerA, movieId, "Original");

    await expectCode(
      service.edit(viewerB, comment.id, "Not mine"),
      "COMMENT_FORBIDDEN",
      403,
    );
    const edited = await service.edit(viewerA, comment.id, "Updated");
    expect(edited.body).toBe("Updated");
    expect(edited.edited).toBe(true);
  });

  it("enforces profile ownership for delete and preserves reply tombstones", async () => {
    const repository = new MemoryCommentRepository();
    const service = new CommentService(repository);
    const root = await service.create(viewerA, movieId, "Original");
    await service.reply(viewerB, root.id, "Reply remains");

    await expectCode(
      service.remove(viewerB, root.id),
      "COMMENT_FORBIDDEN",
      403,
    );
    const deleted = await service.remove(viewerA, root.id);
    const page = await service.list(viewerA, movieId, {
      limit: 20,
      sort: "NEWEST",
    });
    const replies = await service.listReplies(viewerA, root.id, { limit: 10 });

    expect(deleted.body).toBe("Comment deleted");
    expect(deleted.deleted).toBe(true);
    expect(deleted.author).toEqual({
      publicProfileId: null,
      displayName: "Former viewer",
      avatarRef: null,
    });
    expect(page.items[0]?.body).toBe("Comment deleted");
    expect(replies.items[0]?.body).toBe("Reply remains");
  });

  it("likes once, prevents duplicate records, and unlikes safely", async () => {
    const repository = new MemoryCommentRepository();
    const service = new CommentService(repository);
    const comment = await service.create(viewerA, movieId, "Like me");

    expect((await service.like(viewerB, comment.id, true)).likeCount).toBe(1);
    expect((await service.like(viewerB, comment.id, true)).likeCount).toBe(1);
    const unliked = await service.like(viewerB, comment.id, false);

    expect(unliked.likeCount).toBe(0);
    expect(unliked.likedByViewer).toBe(false);
  });

  it("reports another profile once and rejects self-reporting", async () => {
    const repository = new MemoryCommentRepository();
    const service = new CommentService(repository);
    const comment = await service.create(viewerA, movieId, "Report target");

    await service.report(viewerB, comment.id, "SPAM");
    await service.report(viewerB, comment.id, "HARASSMENT");
    expect(repository.reports.size).toBe(1);
    await expectCode(
      service.report(viewerA, comment.id, "OTHER"),
      "COMMENT_REPORT_NOT_ALLOWED",
      400,
    );
  });

  it("fails closed for an unavailable movie and its existing comments", async () => {
    const repository = new MemoryCommentRepository();
    const service = new CommentService(repository);
    const comment = await service.create(viewerA, movieId, "Before expiry");
    repository.visibleMovies.delete(movieId);

    await expectCode(
      service.list(viewerA, movieId, { limit: 20, sort: "NEWEST" }),
      "CONTENT_NOT_AVAILABLE",
      404,
    );
    await expectCode(
      service.like(viewerA, comment.id, true),
      "COMMENT_NOT_AVAILABLE",
      404,
    );
  });

  it("hides moderated comments and their reply threads", async () => {
    const repository = new MemoryCommentRepository();
    const service = new CommentService(repository);
    const comment = await service.create(viewerA, movieId, "Before moderation");
    repository.moderate(comment.id);

    const page = await service.list(viewerB, movieId, {
      limit: 20,
      sort: "NEWEST",
    });
    expect(page.items).toEqual([]);
    await expectCode(
      service.listReplies(viewerB, comment.id, { limit: 10 }),
      "COMMENT_NOT_AVAILABLE",
      404,
    );
  });

  it("rejects unverified identities", async () => {
    await expectCode(
      new CommentService(new MemoryCommentRepository()).list(
        { ...viewerA, emailVerified: false },
        movieId,
        { limit: 20, sort: "NEWEST" },
      ),
      "EMAIL_NOT_VERIFIED",
      403,
    );
  });

  it("rejects cursors from another sorting mode", async () => {
    const service = new CommentService(new MemoryCommentRepository());
    const created = await service.create(viewerA, movieId, "Cursor");
    const cursor = Buffer.from(
      JSON.stringify({
        id: created.id,
        sort: "TOP",
        scope: `title:${movieId}`,
      }),
      "utf8",
    ).toString("base64url");

    await expectCode(
      service.list(viewerA, movieId, {
        limit: 20,
        sort: "NEWEST",
        cursor,
      }),
      "INVALID_COMMENT_CURSOR",
      400,
    );
  });

  it("rejects cursors from another movie", async () => {
    const service = new CommentService(new MemoryCommentRepository());
    await service.create(viewerA, movieId, "First");
    await service.create(viewerA, movieId, "Second");
    const firstPage = await service.list(viewerA, movieId, {
      limit: 1,
      sort: "NEWEST",
    });

    await expectCode(
      service.list(viewerA, otherMovieId, {
        limit: 20,
        sort: "NEWEST",
        cursor: firstPage.nextCursor!,
      }),
      "INVALID_COMMENT_CURSOR",
      400,
    );
  });
});

describe("CommentController protections", () => {
  it("requires Firebase authentication and no-store responses", () => {
    const guards = Reflect.getMetadata("__guards__", CommentController);
    expect(guards).toContain(AccessTokenGuard);
    const interceptors = Reflect.getMetadata(
      "__interceptors__",
      CommentController,
    );
    expect(interceptors).toContain(NoStoreInterceptor);
  });

  it.each([
    ["create", 6, 60_000],
    ["createEpisode", 6, 60_000],
    ["reply", 10, 60_000],
    ["edit", 20, 60_000],
    ["remove", 20, 60_000],
    ["like", 30, 60_000],
    ["unlike", 30, 60_000],
    ["report", 5, 600_000],
  ] as const)(
    "rate limits %s mutations server-side",
    (method, expectedLimit, expectedTtl) => {
      const handler = CommentController.prototype[method];
      expect(Reflect.getMetadata("THROTTLER:LIMITdefault", handler)).toBe(
        expectedLimit,
      );
      expect(Reflect.getMetadata("THROTTLER:TTLdefault", handler)).toBe(
        expectedTtl,
      );
    },
  );
});

class MemoryCommentRepository implements CommentRepository {
  readonly profiles = new Map([
    [viewerA.uid, "aaaaaaaa-0000-4000-8000-000000000001"],
    [viewerB.uid, "bbbbbbbb-0000-4000-8000-000000000001"],
  ]);
  readonly visibleMovies = new Set([movieId, otherMovieId]);
  readonly visibleEpisodes = new Set([episodeId]);
  readonly comments: MutableComment[] = [];
  readonly likes = new Set<string>();
  readonly reports = new Map<string, CommentReportReason>();
  readonly requestedSorts: CommentSort[] = [];
  listCalls = 0;
  targetCalls = 0;
  private sequence = 0;

  async findViewer(firebaseUid: string): Promise<ViewerProfileContext | null> {
    const profileId = this.profiles.get(firebaseUid);
    return profileId ? { profileId } : null;
  }

  async isVisibleMovie(titleId: string): Promise<boolean> {
    return this.visibleMovies.has(titleId);
  }

  async isVisibleEpisode(value: string): Promise<boolean> {
    return this.visibleEpisodes.has(value);
  }

  async findVisibleTarget(commentId: string) {
    this.targetCalls++;
    const comment = this.comments.find((item) => item.id === commentId);
    if (
      !comment ||
      (comment.target.kind === "MOVIE"
        ? !this.visibleMovies.has(comment.target.titleId)
        : !this.visibleEpisodes.has(comment.target.episodeId))
    ) {
      return null;
    }
    return {
      id: comment.id,
      target: comment.target,
      profileId: comment.profileId,
      parentCommentId: comment.parentCommentId,
      moderationState: comment.moderationState,
      hasMedia: comment.media !== null,
    };
  }

  async listTopLevel(input: ListCommentsInput): Promise<CommentPage> {
    this.listCalls++;
    this.requestedSorts.push(input.sort);
    const items = this.comments
      .filter(
        (item) =>
          sameTarget(item.target, input.target) &&
          item.parentCommentId === null &&
          item.moderationState !== "MODERATED",
      )
      .sort((left, right) => this.compare(left, right, input.sort));
    return this.page(
      items,
      input.viewerProfileId,
      input.limit,
      input.afterId,
      true,
    );
  }

  async listReplies(input: ListRepliesInput): Promise<CommentPage> {
    const items = this.comments
      .filter(
        (item) =>
          item.parentCommentId === input.parentCommentId &&
          item.moderationState !== "MODERATED",
      )
      .sort(
        (left, right) => right.createdAt.valueOf() - left.createdAt.valueOf(),
      );
    return this.page(items, input.viewerProfileId, input.limit, input.afterId);
  }

  async create(input: {
    readonly target: CommentTarget;
    readonly profileId: string;
    readonly parentCommentId: string | null;
    readonly body: string;
    readonly media?: import("../src/comments/domain/comment.models.js").CommentMediaPresentation | null;
  }): Promise<ViewerComment> {
    const createdAt = new Date(Date.UTC(2026, 8, 1, 12, this.sequence));
    const comment: MutableComment = {
      id: `30000000-0000-4000-8000-${String(++this.sequence).padStart(12, "0")}`,
      target: input.target,
      profileId: input.profileId,
      parentCommentId: input.parentCommentId,
      body: input.body,
      media: input.media ?? null,
      moderationState: "VISIBLE",
      createdAt,
      updatedAt: createdAt,
      edited: false,
    };
    this.comments.push(comment);
    return this.map(comment, input.profileId);
  }

  async update(input: {
    readonly commentId: string;
    readonly viewerProfileId: string;
    readonly body: string;
    readonly editedAt: Date;
    readonly removeMedia: boolean;
  }): Promise<ViewerComment | null> {
    const comment = this.comments.find(
      (item) =>
        item.id === input.commentId &&
        item.profileId === input.viewerProfileId &&
        item.moderationState === "VISIBLE",
    );
    if (!comment) return null;
    comment.body = input.body;
    comment.updatedAt = input.editedAt;
    comment.edited = true;
    if (input.removeMedia) comment.media = null;
    return this.map(comment, input.viewerProfileId);
  }

  async softDelete(input: {
    readonly commentId: string;
    readonly viewerProfileId: string;
  }): Promise<ViewerComment | null> {
    const comment = this.comments.find(
      (item) =>
        item.id === input.commentId &&
        item.profileId === input.viewerProfileId &&
        item.moderationState === "VISIBLE",
    );
    if (!comment) return null;
    comment.body = "";
    comment.media = null;
    comment.moderationState = "DELETED";
    comment.edited = false;
    return this.map(comment, input.viewerProfileId);
  }

  async setLike(input: {
    readonly commentId: string;
    readonly viewerProfileId: string;
    readonly liked: boolean;
    readonly target?: CommentTarget;
  }): Promise<ViewerComment | null> {
    const comment = this.comments.find((item) => item.id === input.commentId);
    if (!comment) return null;
    const key = `${input.commentId}:${input.viewerProfileId}`;
    if (input.liked) this.likes.add(key);
    else this.likes.delete(key);
    return this.map(comment, input.viewerProfileId);
  }

  async report(input: {
    readonly commentId: string;
    readonly reportingProfileId: string;
    readonly reason: CommentReportReason;
  }): Promise<void> {
    this.reports.set(
      `${input.commentId}:${input.reportingProfileId}`,
      input.reason,
    );
  }

  moderate(commentId: string): void {
    const comment = this.comments.find((item) => item.id === commentId);
    if (comment) comment.moderationState = "MODERATED";
  }

  private page(
    all: MutableComment[],
    viewerProfileId: string,
    limit: number,
    afterId?: string,
    includeTotal = false,
  ): CommentPage {
    const start = afterId
      ? Math.max(0, all.findIndex((item) => item.id === afterId) + 1)
      : 0;
    const remaining = all.slice(start);
    return {
      items: remaining
        .slice(0, limit)
        .map((item) => this.map(item, viewerProfileId)),
      hasMore: remaining.length > limit,
      ...(includeTotal ? { totalCount: all.length } : {}),
    };
  }

  private compare(
    left: MutableComment,
    right: MutableComment,
    sort: CommentSort,
  ): number {
    if (sort === "TOP") {
      const likes = this.likeCount(right.id) - this.likeCount(left.id);
      if (likes !== 0) return likes;
      const replies = this.replyCount(right.id) - this.replyCount(left.id);
      if (replies !== 0) return replies;
    }
    return (
      right.createdAt.valueOf() - left.createdAt.valueOf() ||
      left.id.localeCompare(right.id)
    );
  }

  private map(comment: MutableComment, viewerProfileId: string): ViewerComment {
    const deleted = comment.moderationState === "DELETED";
    return {
      id: comment.id,
      titleId: comment.target.kind === "MOVIE" ? comment.target.titleId : null,
      episodeId:
        comment.target.kind === "EPISODE" ? comment.target.episodeId : null,
      parentCommentId: comment.parentCommentId,
      body: deleted ? "Comment deleted" : comment.body,
      media: deleted ? null : comment.media,
      author: {
        publicProfileId: deleted ? null : `${comment.profileId}-public`,
        displayName: deleted
          ? "Former viewer"
          : comment.profileId === this.profiles.get(viewerA.uid)
            ? "Viewer A"
            : "Viewer B",
        avatarRef: null,
      },
      createdAt: comment.createdAt,
      updatedAt: comment.updatedAt,
      edited: comment.edited,
      deleted,
      likeCount: this.likeCount(comment.id),
      replyCount: this.replyCount(comment.id),
      likedByViewer: this.likes.has(`${comment.id}:${viewerProfileId}`),
      ownedByViewer: comment.profileId === viewerProfileId,
    };
  }

  private likeCount(commentId: string): number {
    return [...this.likes].filter((key) => key.startsWith(`${commentId}:`))
      .length;
  }

  private replyCount(commentId: string): number {
    return this.comments.filter((item) => item.parentCommentId === commentId)
      .length;
  }
}

interface MutableComment {
  readonly id: string;
  readonly target: CommentTarget;
  readonly profileId: string;
  readonly parentCommentId: string | null;
  body: string;
  media: import("../src/comments/domain/comment.models.js").CommentMediaPresentation | null;
  moderationState: "VISIBLE" | "DELETED" | "MODERATED";
  readonly createdAt: Date;
  updatedAt: Date;
  edited: boolean;
}

function sameTarget(left: CommentTarget, right: CommentTarget): boolean {
  if (left.kind !== right.kind) return false;
  return left.kind === "MOVIE" && right.kind === "MOVIE"
    ? left.titleId === right.titleId
    : left.kind === "EPISODE" && right.kind === "EPISODE"
      ? left.episodeId === right.episodeId
      : false;
}

function media(type: "GIF" | "STICKER") {
  return {
    type,
    source: type === "GIF" ? ("TENOR" as const) : ("TOBY_TV" as const),
    mediaId: type === "GIF" ? "gif-1" : "sticker-1",
    previewRef: `https://cdn.example/${type.toLowerCase()}-preview`,
    mediaRef: `https://cdn.example/${type.toLowerCase()}`,
    width: 320,
    height: 180,
    altText: `${type} reaction`,
  };
}

async function expectCode(
  promise: Promise<unknown>,
  code: string,
  status: number,
): Promise<void> {
  try {
    await promise;
    throw new Error("Expected request to fail");
  } catch (error) {
    expect(error).toBeInstanceOf(ApiHttpException);
    expect((error as ApiHttpException).code).toBe(code);
    expect((error as ApiHttpException).getStatus()).toBe(status);
  }
}
