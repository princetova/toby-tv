import type {
  CreateViewingProfileInput,
  PublicViewingProfileRecord,
  UpdateViewingProfileInput,
  ViewingProfile,
} from './profile.models.js';

export const VIEWING_PROFILE_REPOSITORY = Symbol('VIEWING_PROFILE_REPOSITORY');

export interface ViewingProfileRepository {
  findByFirebaseUid(firebaseUid: string): Promise<ViewingProfile | null>;
  findPublicById(
    publicProfileId: string,
  ): Promise<PublicViewingProfileRecord | null>;
  create(input: CreateViewingProfileInput): Promise<ViewingProfile>;
  update(input: UpdateViewingProfileInput): Promise<ViewingProfile | null>;
}
