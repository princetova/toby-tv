import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Query,
  UseGuards,
  UseInterceptors,
} from "@nestjs/common";
import { seconds, Throttle } from "@nestjs/throttler";

import { AccessTokenGuard } from "../../auth/presentation/access-token.guard.js";
import { NoStoreInterceptor } from "../../common/http/no-store.interceptor.js";
import { AdminService } from "../application/admin.service.js";
import { ArtworkService } from "../application/artwork.service.js";
import type { AdminIdentity } from "../domain/admin.models.js";
import {
  AdminCatalogueQueryDto,
  AdminArtworkParamsDto,
  CompleteArtworkUploadDto,
  CreateArtworkUploadSessionDto,
  CreateCatalogueTitleDto,
  AdminEvidenceIdDto,
  AdminTitleIdDto,
  ReviewDecisionDto,
  UpdateCatalogueMetadataDto,
  UpdateComingSoonDto,
  UpsertRightsEvidenceDto,
} from "./admin.dto.js";
import { AdminGuard } from "./admin.guard.js";
import { CurrentAdmin } from "./current-admin.decorator.js";

@Controller("admin")
@UseGuards(AccessTokenGuard, AdminGuard)
@UseInterceptors(NoStoreInterceptor)
@Throttle({ default: { limit: 30, ttl: seconds(60) } })
export class AdminController {
  constructor(
    private readonly adminService: AdminService,
    private readonly artworkService: ArtworkService,
  ) {}

  @Get("dashboard")
  dashboard(@CurrentAdmin() actor: AdminIdentity) {
    return this.adminService.dashboard(actor);
  }

  @Get("catalogue")
  list(
    @CurrentAdmin() actor: AdminIdentity,
    @Query() query: AdminCatalogueQueryDto,
  ) {
    return this.adminService.list(actor, query);
  }

  @Post("catalogue")
  createTitle(
    @CurrentAdmin() actor: AdminIdentity,
    @Body() input: CreateCatalogueTitleDto,
  ) {
    return this.adminService.createTitle(actor, input);
  }

  @Get("catalogue/:titleId")
  detail(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
  ) {
    return this.adminService.detail(actor, params.titleId);
  }

  @Patch("catalogue/:titleId")
  updateMetadata(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
    @Body() input: UpdateCatalogueMetadataDto,
  ) {
    return this.adminService.updateMetadata(actor, params.titleId, input);
  }

  @Patch("catalogue/:titleId/coming-soon")
  updateComingSoon(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
    @Body() input: UpdateComingSoonDto,
  ) {
    return this.adminService.updateComingSoon(actor, params.titleId, input);
  }

  @Post("catalogue/:titleId/rights-evidence")
  createEvidence(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
    @Body() input: UpsertRightsEvidenceDto,
  ) {
    return this.adminService.createEvidence(actor, params.titleId, input);
  }

  @Patch("rights-evidence/:evidenceId")
  updateEvidence(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminEvidenceIdDto,
    @Body() input: UpsertRightsEvidenceDto,
  ) {
    return this.adminService.updateEvidence(actor, params.evidenceId, input);
  }

  @Post("catalogue/:titleId/submit-review")
  submit(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
  ) {
    return this.adminService.submit(actor, params.titleId);
  }

  @Post("catalogue/:titleId/approve")
  approve(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
    @Body() input: ReviewDecisionDto,
  ) {
    return this.adminService.approve(actor, params.titleId, input);
  }

  @Post("catalogue/:titleId/reject")
  reject(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
    @Body() input: ReviewDecisionDto,
  ) {
    return this.adminService.reject(actor, params.titleId, input);
  }

  @Post("catalogue/:titleId/publish")
  publish(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
  ) {
    return this.adminService.publish(actor, params.titleId);
  }

  @Post("catalogue/:titleId/unpublish")
  unpublish(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
  ) {
    return this.adminService.unpublish(actor, params.titleId);
  }

  @Post("catalogue/:titleId/archive")
  archive(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
  ) {
    return this.adminService.archive(actor, params.titleId);
  }
  @Post("catalogue/:titleId/restore")
  restore(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
  ) {
    return this.adminService.restore(actor, params.titleId);
  }

  @Get("catalogue/:titleId/audit")
  audit(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
  ) {
    return this.adminService.auditHistory(actor, params.titleId);
  }

  @Post("catalogue/:titleId/artwork/:type/upload-session")
  createArtworkUploadSession(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminArtworkParamsDto,
    @Body() input: CreateArtworkUploadSessionDto,
  ) {
    return this.artworkService.createUploadSession(
      actor,
      params.titleId,
      params.type,
      input,
    );
  }

  @Post("catalogue/:titleId/artwork/:type/complete")
  completeArtworkUpload(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminArtworkParamsDto,
    @Body() input: CompleteArtworkUploadDto,
  ) {
    return this.artworkService.completeUpload(
      actor,
      params.titleId,
      params.type,
      input.storageKey,
    );
  }

  @Delete("catalogue/:titleId/artwork/:type")
  removeArtwork(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminArtworkParamsDto,
  ) {
    return this.artworkService.remove(actor, params.titleId, params.type);
  }
}
