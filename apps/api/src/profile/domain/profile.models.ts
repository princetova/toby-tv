export interface ViewingProfile {
  readonly id: string;
  readonly publicProfileId: string;
  readonly name: string;
  readonly avatarKey: string | null;
  readonly bio: string | null;
}

export interface PublicViewingProfileRecord {
  readonly publicProfileId: string;
  readonly displayName: string;
  readonly avatarRef: string | null;
  readonly bio: string | null;
  readonly ownerFirebaseUid: string;
}

export interface PublicViewingProfile {
  readonly publicProfileId: string;
  readonly displayName: string;
  readonly avatarRef: string | null;
  readonly bio: string | null;
  readonly isViewer: boolean;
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
  readonly bio?: string | null;
}
