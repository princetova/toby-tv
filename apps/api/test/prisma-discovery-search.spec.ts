import { describe, expect, it } from 'vitest';

import {
  catalogueSearchFilter,
  catalogueSearchTerms,
} from '../src/discovery/infrastructure/prisma-discovery.repository.js';

describe('Prisma discovery search matching', () => {
  it('normalizes spaces, hyphens, and underscores into stable title terms', () => {
    expect(catalogueSearchTerms('  John_Wick - Chapter 4  ')).toEqual([
      'John',
      'Wick',
      'Chapter',
      '4',
    ]);
    expect(catalogueSearchTerms('John wick')).toEqual(['John', 'wick']);
    expect(catalogueSearchTerms('john wick')).toEqual(['john', 'wick']);
    expect(catalogueSearchTerms('John_Wick')).toEqual(['John', 'Wick']);
    expect(catalogueSearchTerms('john-wick')).toEqual(['john', 'wick']);
    expect(catalogueSearchTerms('John')).toEqual(['John']);
    expect(catalogueSearchTerms('wick')).toEqual(['wick']);
  });

  it('requires every query term while allowing title or genre matches', () => {
    const filter = catalogueSearchFilter('John wick');
    const clauses = filter.AND as Array<{ OR: unknown[] }>;

    expect(clauses).toHaveLength(2);
    expect(clauses[0]?.OR).toContainEqual({
      title: { contains: 'John', mode: 'insensitive' },
    });
    expect(clauses[1]?.OR).toContainEqual({
      title: { contains: 'wick', mode: 'insensitive' },
    });
    expect(clauses[0]?.OR).toHaveLength(2);
  });
});
