import { describe, expect, it } from 'vitest';

import type { AppConfig } from '../src/config/app-config.js';
import { LegalController } from '../src/legal/legal.controller.js';

const controller = new LegalController({
  firebase: {
    projectId: 'toby-tv-development',
    webApiKey: 'public-firebase-web-client-key',
  },
} as AppConfig);

describe('public legal resources', () => {
  it('publishes privacy wording that reflects the implemented data flows', () => {
    const html = controller.privacy();
    for (const value of [
      'Firebase Authentication',
      'viewing progress',
      'private messages',
      'Mux',
      'moderation',
      'account-deletion',
    ]) {
      expect(html).toContain(value);
    }
  });

  it('publishes Terms with UGC, reporting, blocking, and deletion rules', () => {
    const html = controller.terms();
    expect(html).toContain('Comments, messages, reactions, images, and reports');
    expect(html).toContain('report comments and block viewers');
    expect(html).toContain('Administrator accounts require a safe role-transfer');
  });

  it('requires Firebase authentication and explicit confirmation for browser deletion', () => {
    const html = controller.accountDeletion();
    expect(html).toContain('signInWithPassword');
    expect(html).toContain("authorization':'Bearer ");
    expect(html).toContain("confirmation:'DELETE'");
    expect(html).not.toContain('firebase-viewer');
    expect(html).not.toContain('profile-id');
    expect(html).not.toContain('storageKey');
  });
});
