export const PUSH_NOTIFICATION_GATEWAY = Symbol('PUSH_NOTIFICATION_GATEWAY');

export interface PushNotificationMessage {
  readonly notificationId: string;
  readonly type: string;
  readonly title: string;
  readonly body: string;
  readonly tokens: readonly string[];
}

export interface PushNotificationResult {
  readonly deliveredCount: number;
  readonly invalidTokens: readonly string[];
  readonly retryableFailure: boolean;
  readonly errorCode?: string;
}

export interface PushNotificationGateway {
  send(message: PushNotificationMessage): Promise<PushNotificationResult>;
}
