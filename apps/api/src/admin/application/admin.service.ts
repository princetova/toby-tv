import { Injectable } from '@nestjs/common';

import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { Prisma, type PublicationState } from '../../generated/prisma/client.js';
import { PrismaService } from '../../prisma/prisma.service.js';
import {
  type AdminCapability,
  type AdminIdentity,
  hasAdminCapability,
  mayPublish,
  maySubmitForReview,
  mayUnpublish,
} from '../domain/admin.models.js';
import type {
  AdminCatalogueQueryDto,
  ReviewDecisionDto,
  UpdateCatalogueMetadataDto,
  UpsertRightsEvidenceDto,
} from '../presentation/admin.dto.js';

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

@Injectable()
export class AdminService {
  constructor(private readonly prisma: PrismaService) {}

  async dashboard(actor: AdminIdentity) {
    this.require(actor, 'VIEW_ADMIN');
    const now = new Date();
    const [total, drafts, inReview, published, expiringRights] = await this.prisma.$transaction([
      this.prisma.catalogueTitle.count(),
      this.prisma.catalogueTitle.count({ where: { publicationState: 'DRAFT' } }),
      this.prisma.catalogueTitle.count({ where: { publicationState: 'IN_REVIEW' } }),
      this.prisma.catalogueTitle.count({ where: { publicationState: 'PUBLISHED' } }),
      this.prisma.rightsEvidence.count({
        where: {
          reviewStatus: 'APPROVED',
          validUntil: { gt: now, lte: new Date(now.getTime() + 30 * 86_400_000) },
        },
      }),
    ]);
    return { administrator: { role: actor.role }, counts: { total, drafts, inReview, published, expiringRights } };
  }

  async list(actor: AdminIdentity, query: AdminCatalogueQueryDto) {
    this.require(actor, 'VIEW_ADMIN');
    return this.prisma.catalogueTitle.findMany({
      where: {
        ...(query.query ? { title: { contains: query.query, mode: 'insensitive' as const } } : {}),
        ...(query.kind ? { kind: query.kind } : {}),
        ...(query.state ? { publicationState: query.state } : {}),
      },
      orderBy: [{ updatedAt: 'desc' }, { id: 'asc' }],
      take: 100,
      select: {
        id: true, kind: true, title: true, slug: true, releaseYear: true,
        publicationState: true, availableFrom: true, availableUntil: true, updatedAt: true,
        rightsEvidence: { orderBy: { updatedAt: 'desc' }, take: 1, select: { reviewStatus: true, validUntil: true } },
      },
    });
  }

  async detail(actor: AdminIdentity, titleId: string) {
    this.require(actor, 'VIEW_ADMIN');
    const title = await this.prisma.catalogueTitle.findUnique({
      where: { id: titleId },
      include: { rightsEvidence: { orderBy: { createdAt: 'desc' }, select: evidenceSelect } },
    });
    if (!title) this.notFound();
    return title;
  }

  async updateMetadata(actor: AdminIdentity, titleId: string, input: UpdateCatalogueMetadataDto) {
    this.require(actor, 'EDIT_CATALOGUE');
    const availableFrom = input.availableFrom ? new Date(input.availableFrom) : undefined;
    const availableUntil = input.availableUntil ? new Date(input.availableUntil) : undefined;
    if (availableFrom && availableUntil && availableUntil <= availableFrom) this.invalidWindow();
    return this.mutateWithAudit(actor, titleId, 'CATALOGUE_METADATA_UPDATED', async (tx) => {
      const title = await tx.catalogueTitle.findUnique({ where: { id: titleId }, select: { id: true } });
      if (!title) this.notFound();
      return tx.catalogueTitle.update({
        where: { id: titleId },
        data: { ...input, availableFrom, availableUntil },
        select: { id: true, title: true, publicationState: true, updatedAt: true },
      });
    }, { fields: Object.keys(input) });
  }

  async createEvidence(actor: AdminIdentity, titleId: string, input: UpsertRightsEvidenceDto) {
    this.require(actor, 'EDIT_RIGHTS');
    const window = this.evidenceWindow(input);
    return this.mutateWithAudit(actor, titleId, 'RIGHTS_EVIDENCE_CREATED', async (tx) => {
      const title = await tx.catalogueTitle.findUnique({ where: { id: titleId }, select: { id: true } });
      if (!title) this.notFound();
      return tx.rightsEvidence.create({
        data: { titleId, createdById: actor.id, ...input, ...window },
        select: evidenceSelect,
      });
    }, { evidenceReferenceRecorded: true });
  }

  async updateEvidence(actor: AdminIdentity, evidenceId: string, input: UpsertRightsEvidenceDto) {
    this.require(actor, 'EDIT_RIGHTS');
    const window = this.evidenceWindow(input);
    return this.prisma.$transaction(async (tx) => {
      const evidence = await tx.rightsEvidence.findUnique({ where: { id: evidenceId }, select: { titleId: true, reviewStatus: true } });
      if (!evidence) this.notFound();
      if (!['DRAFT', 'REJECTED'].includes(evidence.reviewStatus)) this.conflict('Evidence under review or approved cannot be edited.');
      const updated = await tx.rightsEvidence.update({
        where: { id: evidenceId },
        data: { ...input, ...window, reviewStatus: 'DRAFT', reviewedById: null, reviewedAt: null },
        select: evidenceSelect,
      });
      await this.audit(tx, actor, evidence.titleId, 'RIGHTS_EVIDENCE_UPDATED', { evidenceId });
      return updated;
    });
  }

  async submit(actor: AdminIdentity, titleId: string) {
    this.require(actor, 'EDIT_RIGHTS');
    return this.mutateWithAudit(actor, titleId, 'CATALOGUE_SUBMITTED_FOR_REVIEW', async (tx) => {
      const title = await tx.catalogueTitle.findUnique({ where: { id: titleId }, select: { publicationState: true } });
      if (!title) this.notFound();
      if (!maySubmitForReview(title.publicationState)) this.conflict('The title cannot be submitted from its current state.');
      const pending = await tx.rightsEvidence.count({ where: { titleId, reviewStatus: { in: ['DRAFT', 'REJECTED'] } } });
      if (pending === 0) this.conflict('Rights evidence is required before review.');
      await tx.rightsEvidence.updateMany({ where: { titleId, reviewStatus: { in: ['DRAFT', 'REJECTED'] } }, data: { reviewStatus: 'SUBMITTED' } });
      return tx.catalogueTitle.update({ where: { id: titleId }, data: { publicationState: 'IN_REVIEW' }, select: { id: true, publicationState: true } });
    });
  }

  async approve(actor: AdminIdentity, titleId: string, input: ReviewDecisionDto) {
    this.require(actor, 'REVIEW_RIGHTS');
    return this.review(actor, titleId, input, true);
  }

  async reject(actor: AdminIdentity, titleId: string, input: ReviewDecisionDto) {
    this.require(actor, 'REVIEW_RIGHTS');
    return this.review(actor, titleId, input, false);
  }

  async publish(actor: AdminIdentity, titleId: string) {
    this.require(actor, 'PUBLISH_CATALOGUE');
    const now = new Date();
    return this.mutateWithAudit(actor, titleId, 'CATALOGUE_PUBLISHED', async (tx) => {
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
          availableFrom: true,
          availableUntil: true,
          playbackProvider: true,
          protectedPlaybackRef: true,
        },
      });
      if (!title) this.notFound();
      if (!mayPublish(title.publicationState)) this.conflict('Only an approved title can be published.');
      if (title.playbackProvider !== 'MUX' || !title.protectedPlaybackRef) {
        this.conflict('Ready secure media is required before publication.');
      }
      if (!title.availableFrom) {
        this.conflict('An availability start date is required before publication.');
      }
      if (title.availableUntil && (title.availableUntil <= title.availableFrom || title.availableUntil <= now)) {
        this.conflict('The catalogue availability window is invalid or expired.');
      }
      if (
        !title.title.trim() ||
        !title.synopsis.trim() ||
        !title.maturityRating.trim() ||
        title.releaseYear < 1888 ||
        (title.kind === 'MOVIE' && (!title.runtimeMinutes || title.runtimeMinutes <= 0))
      ) {
        this.conflict('Required catalogue metadata is incomplete.');
      }
      const validRights = await tx.rightsEvidence.count({ where: { titleId, reviewStatus: 'APPROVED', validFrom: { lte: now }, OR: [{ validUntil: null }, { validUntil: { gt: now } }] } });
      if (validRights === 0) this.conflict('Currently valid approved rights evidence is required.');
      return tx.catalogueTitle.update({ where: { id: titleId }, data: { publicationState: 'PUBLISHED', publishedAt: now }, select: { id: true, publicationState: true, publishedAt: true } });
    });
  }

  async unpublish(actor: AdminIdentity, titleId: string) {
    this.require(actor, 'PUBLISH_CATALOGUE');
    return this.transition(actor, titleId, 'UNPUBLISHED', 'CATALOGUE_UNPUBLISHED', mayUnpublish);
  }

  async archive(actor: AdminIdentity, titleId: string) {
    this.require(actor, 'PUBLISH_CATALOGUE');
    return this.transition(actor, titleId, 'ARCHIVED', 'CATALOGUE_ARCHIVED', (state) => state !== 'PUBLISHED' && state !== 'ARCHIVED');
  }

  async auditHistory(actor: AdminIdentity, titleId: string) {
    this.require(actor, 'VIEW_ADMIN');
    return this.prisma.adminAuditEvent.findMany({
      where: { entityType: 'CATALOGUE_TITLE', entityId: titleId },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: 200,
      select: { id: true, action: true, details: true, createdAt: true, actor: { select: { role: true, user: { select: { displayName: true } } } } },
    });
  }

  private async review(actor: AdminIdentity, titleId: string, input: ReviewDecisionDto, approved: boolean) {
    return this.mutateWithAudit(actor, titleId, approved ? 'RIGHTS_APPROVED' : 'RIGHTS_REJECTED', async (tx) => {
      const title = await tx.catalogueTitle.findUnique({ where: { id: titleId }, select: { publicationState: true } });
      if (!title) this.notFound();
      if (title.publicationState !== 'IN_REVIEW') this.conflict('The title is not awaiting review.');
      const evidence = await tx.rightsEvidence.findFirst({ where: { id: input.evidenceId, titleId, reviewStatus: 'SUBMITTED' }, select: { id: true } });
      if (!evidence) this.notFound();
      const now = new Date();
      await tx.rightsEvidence.update({ where: { id: evidence.id }, data: { reviewStatus: approved ? 'APPROVED' : 'REJECTED', reviewedById: actor.id, reviewedAt: now } });
      return tx.catalogueTitle.update({ where: { id: titleId }, data: { publicationState: approved ? 'APPROVED' : 'DRAFT' }, select: { id: true, publicationState: true } });
    }, { evidenceId: input.evidenceId, ...(input.reason ? { reason: input.reason } : {}) });
  }

  private async transition(actor: AdminIdentity, titleId: string, state: PublicationState, action: string, allowed: (state: PublicationState) => boolean) {
    return this.mutateWithAudit(actor, titleId, action, async (tx) => {
      const title = await tx.catalogueTitle.findUnique({ where: { id: titleId }, select: { publicationState: true } });
      if (!title) this.notFound();
      if (!allowed(title.publicationState)) this.conflict('The title cannot transition from its current state.');
      return tx.catalogueTitle.update({ where: { id: titleId }, data: { publicationState: state }, select: { id: true, publicationState: true } });
    });
  }

  private evidenceWindow(input: UpsertRightsEvidenceDto) {
    const validFrom = new Date(input.validFrom);
    const validUntil = input.validUntil ? new Date(input.validUntil) : null;
    if (validUntil && validUntil <= validFrom) this.invalidWindow();
    return { validFrom, validUntil };
  }

  private async mutateWithAudit<T>(actor: AdminIdentity, titleId: string, action: string, mutation: (tx: Prisma.TransactionClient) => Promise<T>, details: Prisma.InputJsonObject = {}) {
    return this.prisma.$transaction(async (tx) => {
      const result = await mutation(tx);
      await this.audit(tx, actor, titleId, action, details);
      return result;
    });
  }

  private audit(tx: Prisma.TransactionClient, actor: AdminIdentity, titleId: string, action: string, details: Prisma.InputJsonObject = {}) {
    return tx.adminAuditEvent.create({ data: { actorAdminId: actor.id, action, entityType: 'CATALOGUE_TITLE', entityId: titleId, details } });
  }

  private require(actor: AdminIdentity, capability: AdminCapability): void {
    if (!hasAdminCapability(actor.role, capability)) {
      throw new ApiHttpException('FORBIDDEN', 'You do not have permission to perform this action.', 403);
    }
  }
  private notFound(): never { throw new ApiHttpException('NOT_FOUND', 'The requested resource was not found.', 404); }
  private conflict(message: string): never { throw new ApiHttpException('INVALID_STATE', message, 409); }
  private invalidWindow(): never { throw new ApiHttpException('INVALID_WINDOW', 'The end date must be later than the start date.', 400); }
}
