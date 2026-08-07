export interface ViewingProfile {
  readonly id: string;
  readonly name: string;
  readonly avatarKey: string | null;
}

export interface CreateViewingProfileInput {
  readonly firebaseUid: string;
  readonly name: string;
  readonly avatarKey: string | null;
}

export interface UpdateViewingProfileInput {
  readonly firebaseUid: string;
  readonly name?: string;
  readonly avatarKey?: string | null;
}
