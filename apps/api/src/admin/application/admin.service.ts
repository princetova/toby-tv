import { randomUUID } from "node:crypto";

import { Injectable } from "@nestjs/common";

import { ApiHttpException } from "../../common/http/api-http.exception.js";
import {
  Prisma,
  type PublicationState,
} from "../../generated/prisma/client.js";
import { PrismaService } from "../../prisma/prisma.service.js";
import {
  type AdminCapability,
  type AdminIdentity,
  hasAdminCapability,
  mayPublish,
  maySubmitForReview,
  mayUnpublish,
} from "../domain/admin.models.js";
import { currentReadyMovieMediaWhere } from "../domain/media-ingestion.models.js";
import type {
  AdminCatalogueQueryDto,
  CreateCatalogueTitleDto,
  ReviewDecisionDto,
  UpdateCatalogueMetadataDto,
  UpdateComingSoonDto,
  UpsertRightsEvidenceDto,
} from "../presentation/admin.dto.js";

const evidenceSelect = {
  id: true,
  licensor: true,
  licenceType: true,
  permittedTerritories: true,
  validFrom: true,
  validUntil: true,
  evidenceRef: true,
  notes: true,
  reviewStatus: true,
  reviewedAt: true,
  createdAt: true,
  updatedAt: true,
  reviewedBy: { select: { user: { select: { displayName: true } } } },
} satisfies Prisma.RightsEvidenceSelect;

const protectedMuxArtworkReference = "mux-thumbnail://protected";

@Injectable()
export class AdminService {
  constructor(private readonly prisma: PrismaService) {}

  async dashboard(actor: AdminIdentity) {
    this.require(actor, "VIEW_ADMIN");
    const now = new Date();
    const [total, drafts, inReview, published, expiringRights] =
      await this.prisma.$transaction([
        this.prisma.catalogueTitle.count(),
        this.prisma.catalogueTitle.count({
          where: { publicationState: "DRAFT" },
        }),
        this.prisma.catalogueTitle.count({
          where: { publicationState: "IN_REVIEW" },
        }),
        this.prisma.catalogueTitle.count({
          where: { publicationState: "PUBLISHED" },
        }),
        this.prisma.rightsEvidence.count({
          where: {
            reviewStatus: "APPROVED",
            validUntil: {
              gt: now,
              lte: new Date(now.getTime() + 30 * 86_400_000),
            },
          },
        }),
      ]);
    return {
      administrator: { role: actor.role },
      counts: { total, drafts, inReview, published, expiringRights },
    };
  }

  async list(actor: AdminIdentity, query: AdminCatalogueQueryDto) {
    this.require(actor, "VIEW_ADMIN");
    return this.prisma.catalogueTitle.findMany({
      where: {
        ...(query.query
          ? { title: { contains: query.query, mode: "insensitive" as const } }
          : {}),
        ...(query.kind ? { kind: query.kind } : {}),
        ...(query.state ? { publicationState: query.state } : {}),
      },
      orderBy: [{ updatedAt: "desc" }, { id: "asc" }],
      take: 100,
      select: {
        id: true,
        kind: true,
        title: true,
        slug: true,
        releaseYear: true,
        publicationState: true,
        availableFrom: true,
        availableUntil: true,
        updatedAt: true,
        rightsEvidence: {
          orderBy: { updatedAt: "desc" },
          take: 1,
          select: { reviewStatus: true, validUntil: true },
        },
      },
    });
  }

  async createTitle(actor: AdminIdentity, input: CreateCatalogueTitleDto) {
    this.require(actor, "EDIT_CATALOGUE");
    if (input.kind === "MOVIE" && !input.runtimeMinutes) {
      throw new ApiHttpException(
        "INVALID_METADATA",
        "A runtime is required for movie titles.",
        400,
      );
    }

    return this.prisma.$transaction(async (tx) => {
      const slug = await this.uniqueTitleSlug(tx, input.title);
      const genres = this.normalizeGenreNames(input.genres ?? []);
      const title = await tx.catalogueTitle.create({
        data: {
          kind: input.kind,
          title: input.title,
          slug,
          synopsis: input.synopsis,
          releaseYear: input.releaseYear,
          maturityRating: input.maturityRating,
          runtimeMinutes: input.kind === "MOVIE" ? input.runtimeMinutes : null,
          posterRef: protectedMuxArtworkReference,
          backdropRef: protectedMuxArtworkReference,
          publicationState: "DRAFT",
          availableFrom: new Date(),
        },
        select: {
          id: true,
          kind: true,
          title: true,
          slug: true,
          releaseYear: true,
          publicationState: true,
          availableFrom: true,
          createdAt: true,
        },
      });
      await this.replaceGenres(tx, title.id, genres);
      await this.audit(tx, actor, title.id, "CATALOGUE_TITLE_CREATED", {
        kind: input.kind,
        genreCount: genres.length,
      });
      return { ...title, genres };
    });
  }

  async detail(actor: AdminIdentity, titleId: string) {
    this.require(actor, "VIEW_ADMIN");
    const now = new Date();
    const title = await this.prisma.catalogueTitle.findUnique({
      where: { id: titleId },
      include: {
        customArtwork: {
          orderBy: { type: "asc" },
          select: {
            id: true,
            type: true,
            publicRef: true,
            mimeType: true,
            width: true,
            height: true,
            fileSizeBytes: true,
            version: true,
            uploadedAt: true,
          },
        },
        genres: {
          orderBy: { genre: { name: "asc" } },
          select: { genre: { select: { name: true } } },
        },
        rightsEvidence: {
          orderBy: { createdAt: "desc" },
          select: evidenceSelect,
        },
      },
    });
    if (!title) this.notFound();

    const readyMovieMediaWhere =
      title.kind === "MOVIE"
        ? currentReadyMovieMediaWhere(title.id, title.protectedPlaybackRef)
        : null;
    const [validRights, playableEpisode, readyMovieMedia] = await Promise.all([
      this.prisma.rightsEvidence.count({
        where: {
          titleId,
          reviewStatus: "APPROVED",
          validFrom: { lte: now },
          OR: [{ validUntil: null }, { validUntil: { gt: now } }],
        },
      }),
      title.kind === "SERIES"
        ? this.prisma.catalogueEpisode.findFirst({
            where: this.playableSeriesEpisodeWhere(titleId, now),
            select: { id: true },
          })
        : Promise.resolve(null),
      readyMovieMediaWhere
        ? this.prisma.mediaIngestionJob.findFirst({
            where: readyMovieMediaWhere,
            select: { id: true },
          })
        : Promise.resolve(null),
    ]);

    return {
      ...title,
      genres: title.genres.map((item) => item.genre.name),
      publicationRequirements: this.publicationRequirements(
        title,
        validRights > 0,
        playableEpisode !== null,
        readyMovieMedia !== null,
        now,
      ),
    };
  }

  async updateMetadata(
    actor: AdminIdentity,
    titleId: string,
    input: UpdateCatalogueMetadataDto,
  ) {
    this.require(actor, "EDIT_CATALOGUE");
    const { genres: inputGenres, ...metadata } = input;
    const availableFrom = metadata.availableFrom
      ? new Date(metadata.availableFrom)
      : undefined;
    const availableUntil = metadata.availableUntil
      ? new Date(metadata.availableUntil)
      : undefined;
    if (availableFrom && availableUntil && availableUntil <= availableFrom)
      this.invalidWindow();
    const genres =
      inputGenres === undefined
        ? undefined
        : this.normalizeGenreNames(inputGenres);
    return this.mutateWithAudit(
      actor,
      titleId,
      "CATALOGUE_METADATA_UPDATED",
      async (tx) => {
        const title = await tx.catalogueTitle.findUnique({
          where: { id: titleId },
          select: { id: true },
        });
        if (!title) this.notFound();
        const updated = await tx.catalogueTitle.update({
          where: { id: titleId },
          data: { ...metadata, availableFrom, availableUntil },
          select: {
            id: true,
            title: true,
            publicationState: true,
            updatedAt: true,
          },
        });
        if (genres !== undefined) await this.replaceGenres(tx, titleId, genres);
        return updated;
      },
      { fields: Object.keys(input) },
    );
  }

  async updateComingSoon(
    actor: AdminIdentity,
    titleId: string,
    input: UpdateComingSoonDto,
  ) {
    this.require(actor, "EDIT_CATALOGUE");
    const releaseAt = input.expectedReleaseAt
      ? new Date(input.expectedReleaseAt)
      : null;
    if (releaseAt && !Number.isFinite(releaseAt.getTime())) {
      throw new ApiHttpException(
        "INVALID_RELEASE_DATE",
        "Enter a valid expected release date.",
        400,
      );
    }
    const message = input.message?.trim() || null;
    return this.mutateWithAudit(
      actor,
      titleId,
      input.enabled ? "COMING_SOON_ENABLED" : "COMING_SOON_DISABLED",
      async (tx) => {
        const title = await tx.catalogueTitle.findUnique({
          where: { id: titleId },
          select: { publicationState: true },
        });
        if (!title) this.notFound();
        if (title.publicationState === "ARCHIVED") {
          this.conflict("Archived titles cannot be listed as coming soon.");
        }
        return tx.catalogueTitle.update({
          where: { id: titleId },
          data: {
            comingSoonEnabled: input.enabled,
            comingSoonReleaseAt: input.enabled ? releaseAt : null,
            comingSoonMessage: input.enabled ? message : null,
          },
          select: {
            id: true,
            comingSoonEnabled: true,
            comingSoonReleaseAt: true,
            comingSoonMessage: true,
          },
        });
      },
      { enabled: input.enabled, hasReleaseDate: releaseAt !== null },
    );
  }

  async createEvidence(
    actor: AdminIdentity,
    titleId: string,
    input: UpsertRightsEvidenceDto,
  ) {
    this.require(actor, "EDIT_RIGHTS");
    const window = this.evidenceWindow(input);
    return this.mutateWithAudit(
      actor,
      titleId,
      "RIGHTS_EVIDENCE_CREATED",
      async (tx) => {
        const title = await tx.catalogueTitle.findUnique({
          where: { id: titleId },
          select: { id: true },
        });
        if (!title) this.notFound();
        // A browser retry after an interrupted response must not create a
        // second copy of the same still-editable evidence record. Keep older
        // review history intact; only an equivalent DRAFT is rejected.
        const equivalentDraft = await tx.rightsEvidence.findFirst({
          where: {
            titleId,
            evidenceRef: input.evidenceRef,
            reviewStatus: "DRAFT",
          },
          select: { id: true },
        });
        if (equivalentDraft)
          this.conflict("An equivalent draft rights evidence record already exists.");
        return tx.rightsEvidence.create({
          data: { titleId, createdById: actor.id, ...input, ...window },
          select: evidenceSelect,
        });
      },
      { evidenceReferenceRecorded: true },
    );
  }

  async updateEvidence(
    actor: AdminIdentity,
    evidenceId: string,
    input: UpsertRightsEvidenceDto,
  ) {
    this.require(actor, "EDIT_RIGHTS");
    const window = this.evidenceWindow(input);
    return this.prisma.$transaction(async (tx) => {
      const evidence = await tx.rightsEvidence.findUnique({
        where: { id: evidenceId },
        select: { titleId: true, reviewStatus: true },
      });
      if (!evidence) this.notFound();
      if (!["DRAFT", "REJECTED"].includes(evidence.reviewStatus))
        this.conflict("Evidence under review or approved cannot be edited.");
      const updated = await tx.rightsEvidence.update({
        where: { id: evidenceId },
        data: {
          ...input,
          ...window,
          reviewStatus: "DRAFT",
          reviewedById: null,
          reviewedAt: null,
        },
        select: evidenceSelect,
      });
      await this.audit(tx, actor, evidence.titleId, "RIGHTS_EVIDENCE_UPDATED", {
        evidenceId,
      });
      return updated;
    });
  }

  async submit(actor: AdminIdentity, titleId: string) {
    this.require(actor, "EDIT_RIGHTS");
    return this.mutateWithAudit(
      actor,
      titleId,
      "CATALOGUE_SUBMITTED_FOR_REVIEW",
      async (tx) => {
        const title = await tx.catalogueTitle.findUnique({
          where: { id: titleId },
          select: { publicationState: true },
        });
        if (!title) this.notFound();
        if (!maySubmitForReview(title.publicationState))
          this.conflict(
            "The title cannot be submitted from its current state.",
          );
        const pending = await tx.rightsEvidence.count({
          where: { titleId, reviewStatus: { in: ["DRAFT", "REJECTED"] } },
        });
        if (pending === 0)
          this.conflict("Rights evidence is required before review.");
        await tx.rightsEvidence.updateMany({
          where: { titleId, reviewStatus: { in: ["DRAFT", "REJECTED"] } },
          data: { reviewStatus: "SUBMITTED" },
        });
        return tx.catalogueTitle.update({
          where: { id: titleId },
          data: { publicationState: "IN_REVIEW" },
          select: { id: true, publicationState: true },
        });
      },
    );
  }

  async approve(
    actor: AdminIdentity,
    titleId: string,
    input: ReviewDecisionDto,
  ) {
    this.require(actor, "REVIEW_RIGHTS");
    return this.review(actor, titleId, input, true);
  }

  async reject(
    actor: AdminIdentity,
    titleId: string,
    input: ReviewDecisionDto,
  ) {
    this.require(actor, "REVIEW_RIGHTS");
    return this.review(actor, titleId, input, false);
  }

  async publish(actor: AdminIdentity, titleId: string) {
    this.require(actor, "PUBLISH_CATALOGUE");
    const now = new Date();
    return this.mutateWithAudit(
      actor,
      titleId,
      "CATALOGUE_PUBLISHED",
      async (tx) => {
        const title = await tx.catalogueTitle.findUnique({
          where: { id: titleId },
          select: {
            kind: true,
            title: true,
            synopsis: true,
            releaseYear: true,
            maturityRating: true,
            runtimeMinutes: true,
            publicationState: true,
            comingSoonEnabled: true,
            availableFrom: true,
            availableUntil: true,
            playbackProvider: true,
            protectedPlaybackRef: true,
          },
        });
        if (!title) this.notFound();
        if (!mayPublish(title.publicationState))
          this.conflict("Only an approved title can be published.");
        if (
          title.kind === "MOVIE" &&
          (title.playbackProvider !== "MUX" || !title.protectedPlaybackRef)
        ) {
          this.conflict("Ready secure media is required before publication.");
        }
        if (!title.availableFrom) {
          this.conflict(
            "An availability start date is required before publication.",
          );
        }
        if (
          title.availableUntil &&
          (title.availableUntil <= title.availableFrom ||
            title.availableUntil <= now)
        ) {
          this.conflict(
            "The catalogue availability window is invalid or expired.",
          );
        }
        if (
          !title.title.trim() ||
          !title.synopsis.trim() ||
          !title.maturityRating.trim() ||
          title.releaseYear < 1888 ||
          (title.kind === "MOVIE" &&
            (!title.runtimeMinutes || title.runtimeMinutes <= 0))
        ) {
          this.conflict("Required catalogue metadata is incomplete.");
        }
        const validRights = await tx.rightsEvidence.count({
          where: {
            titleId,
            reviewStatus: "APPROVED",
            validFrom: { lte: now },
            OR: [{ validUntil: null }, { validUntil: { gt: now } }],
          },
        });
        if (validRights === 0)
          this.conflict(
            "Currently valid approved rights evidence is required.",
          );
        if (title.kind === "SERIES") {
          const playableEpisode = await tx.catalogueEpisode.findFirst({
            where: this.playableSeriesEpisodeWhere(titleId, now),
            select: { id: true },
          });
          if (!playableEpisode) {
            this.conflict(
              "A published season with a playable published episode is required.",
            );
          }
        }
        const published = await tx.catalogueTitle.update({
          where: { id: titleId },
          data: { publicationState: "PUBLISHED", publishedAt: now },
          select: { id: true, publicationState: true, publishedAt: true },
        });
        if (title.comingSoonEnabled) {
          await this.createComingSoonReleaseNotifications(
            tx,
            titleId,
            title.title,
          );
        }
        return published;
      },
    );
  }

  async unpublish(actor: AdminIdentity, titleId: string) {
    this.require(actor, "PUBLISH_CATALOGUE");
    return this.transition(
      actor,
      titleId,
      "UNPUBLISHED",
      "CATALOGUE_UNPUBLISHED",
      mayUnpublish,
    );
  }

  async archive(actor: AdminIdentity, titleId: string) {
    this.require(actor, "PUBLISH_CATALOGUE");
    return this.transition(
      actor,
      titleId,
      "ARCHIVED",
      "CATALOGUE_ARCHIVED",
      (state) => state !== "PUBLISHED" && state !== "ARCHIVED",
    );
  }
  async restore(actor: AdminIdentity, titleId: string) {
    this.require(actor, "PUBLISH_CATALOGUE");

    return this.mutateWithAudit(
      actor,
      titleId,
      "CATALOGUE_RESTORED",
      async (tx) => {
        const title = await tx.catalogueTitle.findUnique({
          where: { id: titleId },
          select: { publicationState: true },
        });

        if (!title) this.notFound();

        if (title.publicationState !== "ARCHIVED") {
          this.conflict("Only an archived title can be restored.");
        }

        const approvedRights = await tx.rightsEvidence.count({
          where: {
            titleId,
            reviewStatus: "APPROVED",
          },
        });

        if (approvedRights === 0) {
          this.conflict(
            "Approved rights evidence is required before restoring this title.",
          );
        }

        return tx.catalogueTitle.update({
          where: { id: titleId },
          data: { publicationState: "APPROVED" },
          select: {
            id: true,
            publicationState: true,
          },
        });
      },
    );
  }
  async auditHistory(actor: AdminIdentity, titleId: string) {
    this.require(actor, "VIEW_ADMIN");
    return this.prisma.adminAuditEvent.findMany({
      where: { entityType: "CATALOGUE_TITLE", entityId: titleId },
      orderBy: [{ createdAt: "desc" }, { id: "desc" }],
      take: 200,
      select: {
        id: true,
        action: true,
        details: true,
        createdAt: true,
        actor: {
          select: { role: true, user: { select: { displayName: true } } },
        },
      },
    });
  }

  private async review(
    actor: AdminIdentity,
    titleId: string,
    input: ReviewDecisionDto,
    approved: boolean,
  ) {
    return this.mutateWithAudit(
      actor,
      titleId,
      approved ? "RIGHTS_APPROVED" : "RIGHTS_REJECTED",
      async (tx) => {
        const title = await tx.catalogueTitle.findUnique({
          where: { id: titleId },
          select: { publicationState: true },
        });
        if (!title) this.notFound();
        if (title.publicationState !== "IN_REVIEW")
          this.conflict("The title is not awaiting review.");
        const evidence = await tx.rightsEvidence.findFirst({
          where: { id: input.evidenceId, titleId, reviewStatus: "SUBMITTED" },
          select: { id: true },
        });
        if (!evidence) this.notFound();
        const now = new Date();
        await tx.rightsEvidence.update({
          where: { id: evidence.id },
          data: {
            reviewStatus: approved ? "APPROVED" : "REJECTED",
            reviewedById: actor.id,
            reviewedAt: now,
          },
        });
        return tx.catalogueTitle.update({
          where: { id: titleId },
          data: { publicationState: approved ? "APPROVED" : "DRAFT" },
          select: { id: true, publicationState: true },
        });
      },
      {
        evidenceId: input.evidenceId,
        ...(input.reason ? { reason: input.reason } : {}),
      },
    );
  }

  private async transition(
    actor: AdminIdentity,
    titleId: string,
    state: PublicationState,
    action: string,
    allowed: (state: PublicationState) => boolean,
  ) {
    return this.mutateWithAudit(actor, titleId, action, async (tx) => {
      const title = await tx.catalogueTitle.findUnique({
        where: { id: titleId },
        select: { publicationState: true },
      });
      if (!title) this.notFound();
      if (!allowed(title.publicationState))
        this.conflict("The title cannot transition from its current state.");
      return tx.catalogueTitle.update({
        where: { id: titleId },
        data: { publicationState: state },
        select: { id: true, publicationState: true },
      });
    });
  }

  private async uniqueTitleSlug(
    tx: Prisma.TransactionClient,
    title: string,
  ): Promise<string> {
    const base = this.slugify(title).slice(0, 180) || "title";
    const existing = await tx.catalogueTitle.findUnique({
      where: { slug: base },
      select: { id: true },
    });
    if (!existing) return base;
    return `${base}-${randomUUID().slice(0, 8)}`;
  }

  private normalizeGenreNames(values: readonly string[]): string[] {
    const genres = new Map<string, string>();
    for (const value of values) {
      const name = value.trim().replace(/\s+/g, " ");
      if (!name) continue;
      const slug = this.slugify(name).slice(0, 80);
      if (!slug) continue;
      if (!genres.has(slug)) genres.set(slug, name);
    }
    return [...genres.values()];
  }

  private async replaceGenres(
    tx: Prisma.TransactionClient,
    titleId: string,
    genreNames: readonly string[],
  ): Promise<void> {
    await tx.catalogueTitleGenre.deleteMany({ where: { titleId } });
    if (genreNames.length === 0) return;

    const genreIds: string[] = [];
    for (const name of genreNames) {
      const slug = this.slugify(name).slice(0, 80);
      const genre = await tx.catalogueGenre.upsert({
        where: { slug },
        create: { name, slug },
        update: {},
        select: { id: true },
      });
      genreIds.push(genre.id);
    }
    await tx.catalogueTitleGenre.createMany({
      data: genreIds.map((genreId) => ({ titleId, genreId })),
      skipDuplicates: true,
    });
  }

  private slugify(value: string): string {
    return value
      .normalize("NFKD")
      .replace(/[\u0300-\u036f]/g, "")
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, "-")
      .replace(/^-+|-+$/g, "");
  }

  private evidenceWindow(input: UpsertRightsEvidenceDto) {
    const validFrom = new Date(input.validFrom);
    const validUntil = input.validUntil ? new Date(input.validUntil) : null;
    if (validUntil && validUntil <= validFrom) this.invalidWindow();
    return { validFrom, validUntil };
  }

  private playableSeriesEpisodeWhere(
    titleId: string,
    now: Date,
  ): Prisma.CatalogueEpisodeWhereInput {
    return {
      publicationState: "PUBLISHED",
      playbackProvider: "MUX",
      protectedPlaybackRef: { not: null },
      // A protected playback reference is only authoritative after the
      // corresponding episode ingestion job reaches READY.
      mediaIngestionJobs: {
        some: { state: "READY", protectedPlaybackRef: { not: null } },
      },
      AND: [
        {
          OR: [
            { availableFrom: null },
            { availableFrom: { lte: now } },
          ],
        },
        {
          OR: [
            { availableUntil: null },
            { availableUntil: { gt: now } },
          ],
        },
      ],
      season: {
        seriesId: titleId,
        publicationState: "PUBLISHED",
        AND: [
          {
            OR: [
              { availableFrom: null },
              { availableFrom: { lte: now } },
            ],
          },
          {
            OR: [
              { availableUntil: null },
              { availableUntil: { gt: now } },
            ],
          },
        ],
      },
    };
  }

  private publicationRequirements(
    title: {
      kind: "MOVIE" | "SERIES";
      title: string;
      synopsis: string;
      releaseYear: number;
      maturityRating: string;
      runtimeMinutes: number | null;
      publicationState: PublicationState;
      availableFrom: Date | null;
      availableUntil: Date | null;
      playbackProvider: "MUX" | null;
      protectedPlaybackRef: string | null;
    },
    approvedRights: boolean,
    hasPlayablePublishedEpisode: boolean,
    hasCurrentReadyMovieMedia: boolean,
    now: Date,
  ) {
    const metadataComplete = Boolean(
      title.title.trim() &&
          title.synopsis.trim() &&
          title.maturityRating.trim() &&
          title.releaseYear >= 1888 &&
          (title.kind !== "MOVIE" ||
            (title.runtimeMinutes != null && title.runtimeMinutes > 0)),
    );
    const availabilityValid = Boolean(
      title.availableFrom &&
          (!title.availableUntil ||
            (title.availableUntil > title.availableFrom &&
              title.availableUntil > now)),
    );
    const mediaReady =
      title.kind === "MOVIE"
        ? hasCurrentReadyMovieMedia
        : hasPlayablePublishedEpisode;
    // A published title already passed the approval gate. Keep this display
    // requirement aligned with the lifecycle while leaving publish transitions
    // themselves governed by their existing state rules.
    const approved =
      title.publicationState === "APPROVED" ||
      title.publicationState === "PUBLISHED";
    const blockers = [
      ...(!metadataComplete ? ["Complete the required title metadata."] : []),
      ...(!availabilityValid
        ? ["Set a current, valid availability window."]
        : []),
      ...(!approvedRights ? ["Approve currently valid rights evidence."] : []),
      ...(!mediaReady
        ? [
            title.kind === "SERIES"
              ? "Publish a season with a playable published episode."
              : "Wait for secure movie media to become ready.",
          ]
        : []),
      ...(!approved ? [this.approvalBlocker(title.publicationState)] : []),
    ];
    return {
      metadataComplete,
      availabilityValid,
      approvedRights,
      mediaReady,
      approved,
      blockers,
    };
  }

  private approvalBlocker(state: PublicationState): string {
    switch (state) {
      case "DRAFT":
        return "Submit rights evidence for review.";
      case "IN_REVIEW":
        return "Wait for a rights reviewer to approve the title.";
      case "PUBLISHED":
        return "This title is already published.";
      case "UNPUBLISHED":
        return "Submit the title for review again before publishing.";
      case "ARCHIVED":
        return "Restore the title before publishing.";
      default:
        return "Approve the title before publishing.";
    }
  }

  /**
   * Publish and consume each active reminder in the existing transaction. A
   * failed publication cannot leak a notification, while the unique key keeps
   * a retry from creating a duplicate row.
   */
  private async createComingSoonReleaseNotifications(
    tx: Prisma.TransactionClient,
    titleId: string,
    title: string,
  ): Promise<void> {
    const reminders = await tx.comingSoonReminder.findMany({
      where: {
        titleId,
        profile: {
          user: {
            status: "ACTIVE",
            emailVerifiedAt: { not: null },
          },
        },
      },
      select: { profileId: true },
    });
    const heading = this.notificationText(`${title} is now available`, 120);
    const body = this.notificationText(
      `You asked us to remind you. ${title} is now available on TOBY TV.`,
      300,
    );
    if (reminders.length > 0) {
      await tx.notification.createMany({
        data: reminders.map((reminder) => ({
          recipientProfileId: reminder.profileId,
          type: "TITLE_RELEASED" as const,
          title: heading,
          body,
          titleId,
          deduplicationKey: `title-released:${titleId}:${reminder.profileId}`,
        })),
        skipDuplicates: true,
      });
    }
    await tx.comingSoonReminder.deleteMany({ where: { titleId } });
  }

  private notificationText(value: string, maximumLength: number): string {
    return value.length <= maximumLength
      ? value
      : `${value.slice(0, maximumLength - 1).trimEnd()}…`;
  }

  private async mutateWithAudit<T>(
    actor: AdminIdentity,
    titleId: string,
    action: string,
    mutation: (tx: Prisma.TransactionClient) => Promise<T>,
    details: Prisma.InputJsonObject = {},
  ) {
    return this.prisma.$transaction(async (tx) => {
      const result = await mutation(tx);
      await this.audit(tx, actor, titleId, action, details);
      return result;
    });
  }

  private audit(
    tx: Prisma.TransactionClient,
    actor: AdminIdentity,
    titleId: string,
    action: string,
    details: Prisma.InputJsonObject = {},
  ) {
    return tx.adminAuditEvent.create({
      data: {
        actorAdminId: actor.id,
        action,
        entityType: "CATALOGUE_TITLE",
        entityId: titleId,
        details,
      },
    });
  }

  private require(actor: AdminIdentity, capability: AdminCapability): void {
    if (!hasAdminCapability(actor.role, capability)) {
      throw new ApiHttpException(
        "FORBIDDEN",
        "You do not have permission to perform this action.",
        403,
      );
    }
  }
  private notFound(): never {
    throw new ApiHttpException(
      "NOT_FOUND",
      "The requested resource was not found.",
      404,
    );
  }
  private conflict(message: string): never {
    throw new ApiHttpException("INVALID_STATE", message, 409);
  }
  private invalidWindow(): never {
    throw new ApiHttpException(
      "INVALID_WINDOW",
      "The end date must be later than the start date.",
      400,
    );
  }
}
