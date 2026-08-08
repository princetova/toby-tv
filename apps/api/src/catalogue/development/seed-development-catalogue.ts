import 'dotenv/config';

import { pathToFileURL } from 'node:url';

import { PrismaPg } from '@prisma/adapter-pg';

import { PrismaClient } from '../../generated/prisma/client.js';
import { requireDevelopmentCatalogueSeed } from './catalogue-seed.guard.js';

const ids = {
  drama: '10000000-0000-4000-8000-000000000001',
  mystery: '10000000-0000-4000-8000-000000000002',
  scienceFiction: '10000000-0000-4000-8000-000000000003',
  animation: '10000000-0000-4000-8000-000000000004',
  lumenDrift: '20000000-0000-4000-8000-000000000001',
  quietCircuit: '20000000-0000-4000-8000-000000000002',
  atlasStation: '20000000-0000-4000-8000-000000000003',
  bigBuckBunny: '20000000-0000-4000-8000-000000000004',
  atlasSeasonOne: '30000000-0000-4000-8000-000000000001',
  atlasSeasonTwo: '30000000-0000-4000-8000-000000000002',
} as const;

export async function seedDevelopmentCatalogue(
  environment: NodeJS.ProcessEnv = process.env,
): Promise<void> {
  const databaseUrl = requireDevelopmentCatalogueSeed(environment);
  const prisma = new PrismaClient({
    adapter: new PrismaPg({ connectionString: databaseUrl }),
  });
  const now = new Date();
  const availableFrom = new Date('2026-01-01T00:00:00.000Z');
  const availableUntil = new Date('2028-01-01T00:00:00.000Z');
  try {
    await prisma.$transaction([
      prisma.catalogueGenre.createMany({
        skipDuplicates: true,
        data: [
          { id: ids.drama, name: 'Drama', slug: 'drama' },
          { id: ids.mystery, name: 'Mystery', slug: 'mystery' },
          {
            id: ids.scienceFiction,
            name: 'Science Fiction',
            slug: 'science-fiction',
          },
          { id: ids.animation, name: 'Animation', slug: 'animation' },
        ],
      }),
      prisma.catalogueTitle.createMany({
        skipDuplicates: true,
        data: [
          {
            id: ids.lumenDrift,
            kind: 'MOVIE',
            title: 'Lumen Drift',
            slug: 'lumen-drift',
            synopsis:
              'A survey pilot follows a silent ribbon of light beyond the mapped edge of a fictional solar system.',
            releaseYear: 2026,
            maturityRating: 'PG',
            runtimeMinutes: 104,
            posterRef: 'abstract://catalogue/lumen-drift/poster',
            backdropRef: 'abstract://catalogue/lumen-drift/backdrop',
            publicationState: 'PUBLISHED',
            availableFrom,
            availableUntil,
            publishedAt: now,
            updatedAt: now,
          },
          {
            id: ids.quietCircuit,
            kind: 'MOVIE',
            title: 'The Quiet Circuit',
            slug: 'the-quiet-circuit',
            synopsis:
              'Two engineers decode a pattern hidden in a city that has forgotten how to make noise.',
            releaseYear: 2025,
            maturityRating: '12',
            runtimeMinutes: 96,
            posterRef: 'abstract://catalogue/quiet-circuit/poster',
            backdropRef: 'abstract://catalogue/quiet-circuit/backdrop',
            publicationState: 'PUBLISHED',
            availableFrom,
            availableUntil,
            publishedAt: now,
            updatedAt: now,
          },
          {
            id: ids.atlasStation,
            kind: 'SERIES',
            title: 'Atlas Station',
            slug: 'atlas-station',
            synopsis:
              'A small orbital archive safeguards the imagined memories of worlds that never existed.',
            releaseYear: 2026,
            maturityRating: 'PG',
            runtimeMinutes: null,
            posterRef: 'abstract://catalogue/atlas-station/poster',
            backdropRef: 'abstract://catalogue/atlas-station/backdrop',
            publicationState: 'PUBLISHED',
            availableFrom,
            availableUntil,
            publishedAt: now,
            updatedAt: now,
          },
        ],
      }),
      prisma.catalogueTitleGenre.createMany({
        skipDuplicates: true,
        data: [
          { titleId: ids.lumenDrift, genreId: ids.scienceFiction },
          { titleId: ids.lumenDrift, genreId: ids.drama },
          { titleId: ids.quietCircuit, genreId: ids.mystery },
          { titleId: ids.atlasStation, genreId: ids.scienceFiction },
          { titleId: ids.atlasStation, genreId: ids.drama },
        ],
      }),
      prisma.catalogueSeason.createMany({
        skipDuplicates: true,
        data: [
          {
            id: ids.atlasSeasonOne,
            seriesId: ids.atlasStation,
            seasonNumber: 1,
            title: 'First Orbit',
            synopsis: 'The archive receives a message with no recorded origin.',
            posterRef: 'abstract://catalogue/atlas-station/season-1',
            publicationState: 'PUBLISHED',
            availableFrom,
            availableUntil,
            publishedAt: now,
            updatedAt: now,
          },
          {
            id: ids.atlasSeasonTwo,
            seriesId: ids.atlasStation,
            seasonNumber: 2,
            title: 'Second Orbit',
            synopsis: 'A new route changes what the crew believes is real.',
            posterRef: 'abstract://catalogue/atlas-station/season-2',
            publicationState: 'PUBLISHED',
            availableFrom: new Date('2027-01-01T00:00:00.000Z'),
            availableUntil,
            publishedAt: now,
            updatedAt: now,
          },
        ],
      }),
      prisma.catalogueEpisode.createMany({
        skipDuplicates: true,
        data: [1, 2, 3].map((episodeNumber) => ({
          id: `40000000-0000-4000-8000-00000000000${episodeNumber}`,
          seasonId: ids.atlasSeasonOne,
          episodeNumber,
          title: ['The Unsent Map', 'A Borrowed Horizon', 'Signal Garden'][
            episodeNumber - 1
          ]!,
          synopsis:
            'The Atlas Station crew follows another clue through the fictional archive.',
          runtimeMinutes: 44 + episodeNumber,
          artworkRef: `abstract://catalogue/atlas-station/s1e${episodeNumber}`,
          publicationState: 'PUBLISHED' as const,
          availableFrom,
          availableUntil,
          publishedAt: now,
          updatedAt: now,
        })),
      }),
    ]);
    const existingBigBuckBunny = await prisma.catalogueTitle.findUnique({
      where: { slug: 'big-buck-bunny' },
      select: { id: true },
    });
    if (!existingBigBuckBunny) {
      await prisma.catalogueTitle.create({
        data: {
          id: ids.bigBuckBunny,
          kind: 'MOVIE',
          title: 'Big Buck Bunny',
          slug: 'big-buck-bunny',
          synopsis:
            'Big Buck Bunny is a 2008 open animated short created by the Blender Foundation.',
          releaseYear: 2008,
          maturityRating: 'G',
          runtimeMinutes: 10,
          posterRef:
            'https://image.mux.com/O5EdQFELKI1GDL5p3GUPzcB8A9cR003GZVf6Eegoh3R8/thumbnail.jpg',
          backdropRef:
            'https://image.mux.com/O5EdQFELKI1GDL5p3GUPzcB8A9cR003GZVf6Eegoh3R8/thumbnail.jpg',
          playbackProvider: 'MUX',
          playbackRef: 'O5EdQFELKI1GDL5p3GUPzcB8A9cR003GZVf6Eegoh3R8',
          licenceName: 'Creative Commons Attribution 3.0',
          attributionText:
            'Big Buck Bunny\n© 2008 Blender Foundation | www.bigbuckbunny.org\nLicensed under CC BY 3.0',
          rightsSourceUrl: 'https://www.bigbuckbunny.org/',
          publicationState: 'PUBLISHED',
          availableFrom,
          availableUntil,
          publishedAt: now,
          updatedAt: now,
          genres: {
            create: { genre: { connect: { slug: 'animation' } } },
          },
        },
      });
    }
  } finally {
    await prisma.$disconnect();
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  await seedDevelopmentCatalogue();
}
