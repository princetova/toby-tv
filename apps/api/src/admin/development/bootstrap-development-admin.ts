import 'dotenv/config';

import { pathToFileURL } from 'node:url';
import { PrismaPg } from '@prisma/adapter-pg';

import { PrismaClient } from '../../generated/prisma/client.js';
import { requireDevelopmentAdminBootstrap } from './admin-bootstrap.guard.js';

interface AdminBootstrapTransaction {
  readonly administrator: {
    count(): Promise<number>;
    create(input: {
      data: { userId: string; role: 'SUPER_ADMIN' };
      select: { id: true };
    }): Promise<{ id: string }>;
  };
  readonly user: {
    findFirst(input: {
      where: {
        firebaseUid: string;
        status: 'ACTIVE';
        emailVerifiedAt: { not: null };
      };
      select: { id: true };
    }): Promise<{ id: string } | null>;
  };
  readonly adminAuditEvent: {
    create(input: {
      data: {
        actorAdminId: string;
        action: string;
        entityType: string;
        entityId: string;
        details: { source: string };
      };
    }): Promise<unknown>;
  };
}

interface AdminBootstrapPrisma {
  $transaction<T>(callback: (transaction: AdminBootstrapTransaction) => Promise<T>): Promise<T>;
}

export async function createDevelopmentAdministrator(
  prisma: AdminBootstrapPrisma,
  firebaseUid: string,
): Promise<void> {
  await prisma.$transaction(async (tx) => {
    if (await tx.administrator.count() !== 0) {
      throw new Error('An administrator already exists; bootstrap is disabled.');
    }
    const user = await tx.user.findFirst({
      where: {
        firebaseUid,
        status: 'ACTIVE',
        emailVerifiedAt: { not: null },
      },
      select: { id: true },
    });
    if (!user) throw new Error('The verified development account was not found.');
    const administrator = await tx.administrator.create({
      data: { userId: user.id, role: 'SUPER_ADMIN' },
      select: { id: true },
    });
    await tx.adminAuditEvent.create({
      data: {
        actorAdminId: administrator.id,
        action: 'DEVELOPMENT_ADMIN_BOOTSTRAPPED',
        entityType: 'USER',
        entityId: user.id,
        details: { source: 'explicit-development-bootstrap' },
      },
    });
  });
}

export async function bootstrapDevelopmentAdministrator(
  environment: NodeJS.ProcessEnv = process.env,
): Promise<void> {
  const input = requireDevelopmentAdminBootstrap(environment);
  const prisma = new PrismaClient({
    adapter: new PrismaPg({ connectionString: input.directDatabaseUrl }),
  });
  try {
    await createDevelopmentAdministrator(prisma, input.firebaseUid);
    console.log('Development administrator bootstrap completed.');
  } finally {
    await prisma.$disconnect();
  }
}

const invokedDirectly =
  process.argv[1] !== undefined &&
  import.meta.url === pathToFileURL(process.argv[1]).href;
if (invokedDirectly) {
  await bootstrapDevelopmentAdministrator();
}
