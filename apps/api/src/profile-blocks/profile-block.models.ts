export interface BlockProfile {
  id: string;
  publicId: string;
  name: string;
  avatarKey: string | null;
  active: boolean;
}

export interface BlockedProfileRecord {
  createdAt: Date;
  blocked: BlockProfile;
}

export interface BlockPagePosition {
  createdAt: Date;
  blockedProfileId: string;
}

export const PROFILE_BLOCK_STORE = Symbol('PROFILE_BLOCK_STORE');

export interface ProfileBlockStore {
  viewer(firebaseUid: string): Promise<BlockProfile | null>;
  publicProfile(publicId: string): Promise<BlockProfile | null>;
  profileByPublicId(publicId: string): Promise<BlockProfile | null>;
  pairBlocked(profileA: string, profileB: string): Promise<boolean>;
  block(blockerId: string, blockedId: string, now: Date): Promise<void>;
  unblock(blockerId: string, blockedId: string): Promise<void>;
  blocked(
    blockerId: string,
    limit: number,
    after?: BlockPagePosition,
  ): Promise<BlockedProfileRecord[]>;
  canProfilesMessage(profileA: string, profileB: string): Promise<boolean>;
}
