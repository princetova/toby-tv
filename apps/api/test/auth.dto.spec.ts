import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { describe, expect, it } from 'vitest';

import { SyncProfileDto } from '../src/auth/presentation/auth.dto.js';

describe('SyncProfileDto', () => {
  it('accepts a trimmed profile and marketing preference', async () => {
    const input = plainToInstance(SyncProfileDto, {
      displayName: '  Toby Viewer  ',
      acceptsTerms: true,
      marketingOptIn: true,
    });

    expect(input.displayName).toBe('Toby Viewer');
    expect(await validate(input)).toHaveLength(0);
  });

  it('requires explicit terms acceptance', async () => {
    const input = plainToInstance(SyncProfileDto, {
      displayName: 'Toby Viewer',
      acceptsTerms: false,
    });

    expect((await validate(input)).some((error) => error.property === 'acceptsTerms')).toBe(true);
  });
});
