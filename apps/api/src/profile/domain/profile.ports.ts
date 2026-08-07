import type {
  CreateViewingProfileInput,
  UpdateViewingProfileInput,
  ViewingProfile,
} from './profile.models.js';

export const VIEWING_PROFILE_REPOSITORY = Symbol('VIEWING_PROFILE_REPOSITORY');

export interface ViewingProfileRepository {
  findByFirebaseUid(firebaseUid: string): Promise<ViewingProfile | null>;
  create(input: CreateViewingProfileInput): Promise<ViewingProfile>;
  update(input: UpdateViewingProfileInput): Promise<ViewingProfile | null>;
}
