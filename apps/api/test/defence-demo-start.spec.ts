import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

import { describe, expect, it } from 'vitest';

describe('defence demo startup', () => {
  const script = readFileSync(
    resolve('..', '..', 'scripts', 'defence-demo-start.ps1'),
    'utf8',
  );

  it('fails closed instead of reusing an unknown API process', () => {
    expect(script).toContain('API port 3000 is already in use.');
    expect(script).not.toContain(
      'API port 3000 is already in use; keeping the existing process.',
    );
  });

  it('starts the built API from its private environment directory', () => {
    expect(script).toContain("Join-Path $apiDir '.env'");
    expect(script).toContain("Join-Path $apiDir 'dist\\main.js'");
    expect(script).toContain("'/k \"npm.cmd run start\"'");
    expect(script).toContain('WorkingDirectory $apiDir');
  });

  it('uses the CORS-approved Flutter API base', () => {
    expect(script).toContain(
      '--dart-define=API_BASE_URL=http://localhost:3000/api/v1/',
    );
  });
});
