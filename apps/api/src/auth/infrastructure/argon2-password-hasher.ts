import { Injectable } from '@nestjs/common';
import * as argon2 from 'argon2';
import type { HashOptions } from 'argon2';

import type { PasswordHasher } from '../domain/auth.ports.js';

@Injectable()
export class Argon2PasswordHasher implements PasswordHasher {
  private readonly dummyHash = argon2.hash(
    'TOBY TV timing equalization value; never a user credential.',
    this.options,
  );

  private get options(): HashOptions & { raw?: false } {
    return {
      type: argon2.argon2id,
      memoryCost: 19_456,
      timeCost: 2,
      parallelism: 1,
    };
  }

  hash(password: string): Promise<string> {
    return argon2.hash(password, this.options);
  }

  async verify(password: string, encodedHash?: string): Promise<boolean> {
    const hash = encodedHash ?? (await this.dummyHash);
    try {
      const matches = await argon2.verify(hash, password);
      return encodedHash ? matches : false;
    } catch {
      return false;
    }
  }
}
