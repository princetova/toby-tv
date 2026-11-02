import {
  applicationDefault,
  getApps,
  initializeApp,
  type App,
} from 'firebase-admin/app';

import type { AppConfig } from '../../config/app-config.js';

const firebaseAdminAppName = 'toby-tv-api';

export function firebaseAdminApp(config: AppConfig): App {
  return (
    getApps().find((candidate) => candidate.name === firebaseAdminAppName) ??
    initializeApp(
      {
        credential: applicationDefault(),
        projectId: config.firebase.projectId,
      },
      firebaseAdminAppName,
    )
  );
}
