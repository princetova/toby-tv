import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';

import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { describe, expect, it, vi } from 'vitest';

import type { FirebaseIdentity } from '../src/auth/domain/auth.models.js';
import { AccessTokenGuard } from '../src/auth/presentation/access-token.guard.js';
import type { S3ArtworkStorage } from '../src/admin/infrastructure/s3-artwork.storage.js';
import {
  CreateMessageImageUploadDto,
  MessageImageController,
} from '../src/messaging/message-image.controller.js';
import {
  MessageImageService,
  PRIVATE_MESSAGE_IMAGE_MAX_BYTES,
} from '../src/messaging/message-image.service.js';
import type { MessageProfile, MessageStore } from '../src/messaging/message.models.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';
import type { ProfileBlockService } from '../src/profile-blocks/profile-block.service.js';

const identity = (uid: string): FirebaseIdentity => ({
  uid,
  email: `${uid}@example.test`,
  emailVerified: true,
});

function png(width = 1200, height = 900) {
  const bytes = new Uint8Array(32);
  bytes.set([137, 80, 78, 71, 13, 10, 26, 10]);
  bytes.set([0, 0, 0, 13, 73, 72, 68, 82], 8);
  const view = new DataView(bytes.buffer);
  view.setUint32(16, width);
  view.setUint32(20, height);
  return bytes;
}

interface UploadRow {
  id: string;
  senderProfileId: string;
  recipientProfileId: string;
  temporaryStorageKey: string;
  approvedStorageKey: string | null;
  approvedRef: string | null;
  mimeType: string;
  fileSizeBytes: number;
  width: number | null;
  height: number | null;
  createdAt: Date;
  expiresAt: Date;
  approvedAt: Date | null;
  cancelledAt: Date | null;
  usedAt: Date | null;
  messageId: string | null;
}

function fixture(options: { permitted?: boolean; bytes?: Uint8Array } = {}) {
  const a: MessageProfile = {
    id: randomUUID(),
    publicId: randomUUID(),
    name: 'A',
    avatarKey: null,
    active: true,
  };
  const b: MessageProfile = {
    id: randomUUID(),
    publicId: randomUUID(),
    name: 'B',
    avatarKey: null,
    active: true,
  };
  const uploads = new Map<string, UploadRow>();
  const messages = {
    viewer: vi.fn(async (uid: string) => (uid === 'a' ? a : uid === 'b' ? b : null)),
    publicProfile: vi.fn(async (publicId: string) =>
      [a, b].find((profile) => profile.publicId === publicId) ?? null,
    ),
  } as unknown as MessageStore;
  const blocks = {
    canProfilesMessage: vi.fn(async () => options.permitted ?? true),
  } as unknown as ProfileBlockService;
  const prisma = {
    privateMessageImageUpload: {
      create: vi.fn(async ({ data }: { data: Omit<UploadRow, 'approvedStorageKey' | 'approvedRef' | 'width' | 'height' | 'createdAt' | 'approvedAt' | 'cancelledAt' | 'usedAt' | 'messageId'> }) => {
        const row: UploadRow = {
          ...data,
          approvedStorageKey: null,
          approvedRef: null,
          width: null,
          height: null,
          createdAt: new Date(),
          approvedAt: null,
          cancelledAt: null,
          usedAt: null,
          messageId: null,
        };
        uploads.set(row.id, row);
        return row;
      }),
      findFirst: vi.fn(async ({ where }: { where: { id: string; senderProfileId: string } }) => {
        const row = uploads.get(where.id);
        return row?.senderProfileId === where.senderProfileId ? row : null;
      }),
      updateMany: vi.fn(async ({ where, data }: { where: { id: string; senderProfileId: string; approvedAt?: null; cancelledAt?: null; usedAt?: null }; data: Partial<UploadRow> }) => {
        const row = uploads.get(where.id);
        if (!row || row.senderProfileId !== where.senderProfileId) return { count: 0 };
        if (where.approvedAt === null && row.approvedAt !== null) return { count: 0 };
        if (where.cancelledAt === null && row.cancelledAt !== null) return { count: 0 };
        if (where.usedAt === null && row.usedAt !== null) return { count: 0 };
        Object.assign(row, data);
        return { count: 1 };
      }),
    },
  } as unknown as PrismaService;
  const storage = {
    createUploadAuthorization: vi.fn(async ({ storageKey }: { storageKey: string }) => ({
      storageKey,
      uploadUrl: `https://upload.example.test/${randomUUID()}`,
      requiredHeaders: { 'content-type': 'image/png' },
      expiresAt: new Date(Date.now() + 60_000),
    })),
    inspect: vi.fn(async (storageKey: string) => ({
      storageKey,
      contentType: 'image/png',
      fileSizeBytes: 32,
      etag: 'opaque-etag',
      bytes: options.bytes ?? png(),
    })),
    copyVerifiedImage: vi.fn(async () => {}),
    publicReference: vi.fn(
      (key: string) => `https://cdn.example.test/${key}?v=1`,
    ),
  } as unknown as S3ArtworkStorage;
  return {
    a,
    b,
    uploads,
    messages,
    blocks,
    prisma,
    storage,
    service: new MessageImageService(messages, blocks, prisma, storage),
  };
}

async function createUpload(f: ReturnType<typeof fixture>) {
  return f.service.create(identity('a'), {
    recipientPublicProfileId: f.b.publicId,
    mimeType: 'image/png',
    fileSizeBytes: 32,
  });
}

describe('private message image uploads', () => {
  it('creates a short-lived owner/recipient-scoped direct upload authorization', async () => {
    const f = fixture();
    const result = await createUpload(f);
    expect(result).toMatchObject({
      uploadUrl: expect.stringMatching(/^https:/),
      requiredHeaders: { 'content-type': 'image/png' },
    });
    const row = f.uploads.get(result.uploadId)!;
    expect(row).toMatchObject({
      senderProfileId: f.a.id,
      recipientProfileId: f.b.id,
      mimeType: 'image/png',
      fileSizeBytes: 32,
    });
    expect(row.temporaryStorageKey).toMatch(
      /^social\/messages\/images\/pending\/[0-9a-f-]+\.png$/,
    );
    expect(row.expiresAt.getTime() - Date.now()).toBeLessThanOrEqual(10 * 60 * 1000);
  });

  it('rejects unconnected, self, invalid type and oversized session requests', async () => {
    const blocked = fixture({ permitted: false });
    await expect(createUpload(blocked)).rejects.toMatchObject({ status: 403 });
    const f = fixture();
    await expect(
      f.service.create(identity('a'), {
        recipientPublicProfileId: f.a.publicId,
        mimeType: 'image/png',
        fileSizeBytes: 32,
      }),
    ).rejects.toMatchObject({ status: 404 });
    await expect(
      f.service.create(identity('a'), {
        recipientPublicProfileId: f.b.publicId,
        mimeType: 'image/jpeg',
        fileSizeBytes: 32,
      }),
    ).rejects.toMatchObject({ status: 400 });
    await expect(
      f.service.create(identity('a'), {
        recipientPublicProfileId: f.b.publicId,
        mimeType: 'image/png',
        fileSizeBytes: PRIVATE_MESSAGE_IMAGE_MAX_BYTES + 1,
      }),
    ).rejects.toMatchObject({ status: 400 });
  });

  it('verifies signature/type/size/dimensions then promotes to an opaque delivery key', async () => {
    const f = fixture();
    const upload = await createUpload(f);
    const approved = await f.service.complete(identity('a'), upload.uploadId);
    expect(approved).toEqual({
      uploadId: upload.uploadId,
      width: 1200,
      height: 900,
      mimeType: 'image/png',
    });
    expect(f.storage.copyVerifiedImage).toHaveBeenCalledWith(
      expect.stringMatching(/\/pending\//),
      expect.stringMatching(/^social\/messages\/images\/[0-9a-f-]+\.png$/),
      'opaque-etag',
    );
    const row = f.uploads.get(upload.uploadId)!;
    expect(row.approvedRef).toMatch(/^https:\/\/cdn\.example\.test\//);
    expect(JSON.stringify(approved)).not.toMatch(/storageKey|uploadUrl|credential/i);
  });

  it('rejects non-image bytes, wrong owner, expired sessions and a block before completion', async () => {
    const invalid = fixture({ bytes: new Uint8Array([77, 90, 0, 1]) });
    const invalidUpload = await createUpload(invalid);
    await expect(
      invalid.service.complete(identity('a'), invalidUpload.uploadId),
    ).rejects.toMatchObject({ status: 422 });

    const f = fixture();
    const upload = await createUpload(f);
    await expect(
      f.service.complete(identity('b'), upload.uploadId),
    ).rejects.toMatchObject({ status: 404 });
    f.uploads.get(upload.uploadId)!.expiresAt = new Date(0);
    await expect(
      f.service.complete(identity('a'), upload.uploadId),
    ).rejects.toMatchObject({ status: 404 });

    const raced = fixture();
    const racedUpload = await createUpload(raced);
    vi.mocked(raced.blocks.canProfilesMessage).mockResolvedValue(false);
    await expect(
      raced.service.complete(identity('a'), racedUpload.uploadId),
    ).rejects.toMatchObject({ status: 403 });
  });

  it('cancels idempotently and never approves a cancelled session', async () => {
    const f = fixture();
    const upload = await createUpload(f);
    await expect(
      f.service.cancel(identity('a'), upload.uploadId),
    ).resolves.toEqual({ cancelled: true });
    await expect(
      f.service.cancel(identity('a'), upload.uploadId),
    ).resolves.toEqual({ cancelled: true });
    await expect(
      f.service.complete(identity('a'), upload.uploadId),
    ).rejects.toMatchObject({ status: 404 });
  });

  it('guards/throttles upload endpoints and rejects caller-controlled storage fields', async () => {
    expect(Reflect.getMetadata('__guards__', MessageImageController)).toContain(
      AccessTokenGuard,
    );
    expect(
      Reflect.getMetadata(
        'THROTTLER:LIMITdefault',
        MessageImageController.prototype.create,
      ),
    ).toBe(6);
    const dto = plainToInstance(CreateMessageImageUploadDto, {
      recipientPublicProfileId: randomUUID(),
      mimeType: 'image/png',
      fileSizeBytes: 100,
      senderProfileId: randomUUID(),
      storageKey: 'social/messages/images/chosen-by-client.png',
      uploadUrl: 'https://malicious.example/upload',
    });
    expect(
      await validate(dto, { whitelist: true, forbidNonWhitelisted: true }),
    ).toHaveLength(3);
  });

  it('uses an additive migration with ownership FKs, expiry indexes and IMAGE integrity', () => {
    const sql = readFileSync(
      'prisma/migrations/20260912000100_private_image_messages/migration.sql',
      'utf8',
    );
    expect(sql).toContain('private_message_image_uploads');
    expect(sql).toContain('sender_profile_id');
    expect(sql).toContain('recipient_profile_id');
    expect(sql).toContain('"type" = \'IMAGE\'');
    expect(sql.match(/FOREIGN KEY/g)).toHaveLength(3);
    expect(sql.match(/CREATE (?:UNIQUE )?INDEX/g)!.length).toBeGreaterThanOrEqual(6);
    expect(sql).not.toMatch(
      /^(?:DROP TABLE|TRUNCATE|DELETE FROM|DROP COLUMN|ALTER COLUMN|UPDATE )/im,
    );
  });
});
