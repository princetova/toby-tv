import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { describe, expect, it } from 'vitest';

import {
  LoginDto,
  RegisterDto,
} from '../src/auth/presentation/auth.dto.js';

function registrationWith(password: string): RegisterDto {
  return plainToInstance(RegisterDto, {
    displayName: 'Toby Viewer',
    email: 'viewer@example.com',
    password,
    acceptsTerms: true,
  });
}

describe('RegisterDto', () => {
  it('normalizes before counting Unicode code points', async () => {
    const tooShort = await validate(registrationWith('e\u0301'.repeat(8)));
    expect(tooShort.some((error) => error.property === 'password')).toBe(true);

    const input = registrationWith('e\u0301'.repeat(15));
    expect(input.password).toBe('é'.repeat(15));
    expect(await validate(input)).toHaveLength(0);
  });

  it('permits spaces and does not trim passwords', async () => {
    const input = registrationWith(' '.repeat(15));
    expect(input.password).toBe(' '.repeat(15));
    expect(await validate(input)).toHaveLength(0);
  });

  it('normalizes login passwords with the same policy', async () => {
    const input = plainToInstance(LoginDto, {
      email: 'viewer@example.com',
      password: `a sufficiently long cafe\u0301 password`,
    });
    expect(input.password).toBe('a sufficiently long café password');
    expect(await validate(input)).toHaveLength(0);
  });
});
