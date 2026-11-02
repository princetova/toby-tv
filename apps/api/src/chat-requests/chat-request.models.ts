export type RequestStatus = 'PENDING' | 'ACCEPTED' | 'DECLINED' | 'CANCELLED';
export type RelationshipState =
  | 'SELF'
  | 'NONE'
  | 'OUTGOING_PENDING'
  | 'INCOMING_PENDING'
  | 'CONNECTED'
  | 'RESTRICTED';
export interface SocialProfile {
  id: string;
  publicId: string;
  name: string;
  avatarKey: string | null;
}
export interface RequestRecord {
  requestId: string;
  senderId: string;
  recipientId: string;
  status: RequestStatus;
  createdAt: Date;
  updatedAt: Date;
}
export interface IncomingRecord extends RequestRecord {
  sender: SocialProfile;
}
export interface PagePosition {
  createdAt: Date;
  requestId: string;
}
export const CHAT_REQUEST_STORE = Symbol('CHAT_REQUEST_STORE');
export interface ChatRequestStore {
  viewer(uid: string): Promise<SocialProfile | null>;
  publicProfile(publicId: string): Promise<SocialProfile | null>;
  profile(id: string): Promise<SocialProfile | null>;
  pair(a: string, b: string): Promise<RequestRecord | null>;
  request(requestId: string): Promise<RequestRecord | null>;
  pairBlocked(profileA: string, profileB: string): Promise<boolean>;
  create(senderId: string, recipientId: string, now: Date): Promise<boolean>;
  restart(
    previous: RequestRecord,
    senderId: string,
    recipientId: string,
    now: Date,
  ): Promise<boolean>;
  transition(
    requestId: string,
    status: Exclude<RequestStatus, 'PENDING'>,
    now: Date,
  ): Promise<boolean>;
  incoming(
    recipientId: string,
    limit: number,
    after?: PagePosition,
  ): Promise<IncomingRecord[]>;
}
