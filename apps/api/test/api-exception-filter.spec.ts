import { describe, expect, it, vi } from 'vitest';

import { ApiExceptionFilter } from '../src/common/http/api-exception.filter.js';

describe('ApiExceptionFilter observability safety', () => {
  it('does not log query strings, exception stacks, or secret-bearing values', () => {
    const error = vi.spyOn(console, 'error').mockImplementation(() => {});
    const filter = new ApiExceptionFilter();
    const response = { status: vi.fn().mockReturnThis(), json: vi.fn() };
    const request = {
      method: 'GET',
      path: '/api/v1/playback/sessions',
      url: '/api/v1/playback/sessions?token=secret-value',
      id: 'request-123',
    };
    const host = {
      switchToHttp: () => ({
        getRequest: () => request,
        getResponse: () => response,
      }),
    };

    filter.catch(new Error('private-signing-key-and-jwt'), host as never);

    const output = error.mock.calls.flat().join(' ');
    expect(output).not.toContain('secret-value');
    expect(output).not.toContain('private-signing-key-and-jwt');
    expect(output).not.toContain('playback/sessions?');
    error.mockRestore();
  });
});
