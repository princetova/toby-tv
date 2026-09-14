import type {
  AdministratorRole,
  PublicationState,
} from "../../generated/prisma/enums.js";

export interface AdminIdentity {
  readonly id: string;
  readonly userId: string;
  readonly role: AdministratorRole;
}

export type AdminCapability =
  | "VIEW_ADMIN"
  | "EDIT_CATALOGUE"
  | "EDIT_RIGHTS"
  | "REVIEW_RIGHTS"
  | "PUBLISH_CATALOGUE"
  | "INGEST_MEDIA"
  | "MANAGE_ARTWORK"
  | "MODERATE_COMMENTS"
  | "PUBLISH_NOTIFICATIONS"
  | "MANAGE_COMMUNITY_TAGS"
  | "MANAGE_DISCOVERY_METADATA";

const permissions: Record<AdministratorRole, ReadonlySet<AdminCapability>> = {
  SUPER_ADMIN: new Set<AdminCapability>([
    "VIEW_ADMIN",
    "EDIT_CATALOGUE",
    "EDIT_RIGHTS",
    "REVIEW_RIGHTS",
    "PUBLISH_CATALOGUE",
    "INGEST_MEDIA",
    "MANAGE_ARTWORK",
    "MODERATE_COMMENTS",
    "PUBLISH_NOTIFICATIONS",
    "MANAGE_COMMUNITY_TAGS",
    "MANAGE_DISCOVERY_METADATA",
  ]),
  CONTENT_ADMIN: new Set<AdminCapability>([
    "VIEW_ADMIN",
    "EDIT_CATALOGUE",
    "EDIT_RIGHTS",
    "PUBLISH_CATALOGUE",
    "INGEST_MEDIA",
    "MANAGE_ARTWORK",
  ]),
  RIGHTS_REVIEWER: new Set<AdminCapability>(["VIEW_ADMIN", "REVIEW_RIGHTS"]),
};

export function hasAdminCapability(
  role: AdministratorRole,
  capability: AdminCapability,
): boolean {
  return permissions[role].has(capability);
}

export function maySubmitForReview(state: PublicationState): boolean {
  return state === "DRAFT" || state === "UNPUBLISHED";
}

export function mayPublish(state: PublicationState): boolean {
  return state === "APPROVED";
}

export function mayUnpublish(state: PublicationState): boolean {
  return state === "PUBLISHED";
}
