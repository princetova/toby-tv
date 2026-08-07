import { Injectable } from '@nestjs/common';
import { Prisma } from '../../generated/prisma/client.js';

import { PrismaService } from '../../prisma/prisma.service.js';
import type {
  CreateViewingProfileInput,
  UpdateViewingProfileInput,
  ViewingProfile,
} from '../domain/profile.models.js';
import type { ViewingProfileRepository } from '../domain/profile.ports.js';

@Injectable()
export class PrismaViewingProfileRepository
  implements ViewingProfileRepository
{
  constructor(private readonly prisma: PrismaService) {}

  async findByFirebaseUid(firebaseUid: string): Promise<ViewingProfile | null> {
    return this.prisma.viewingProfile.findFirst({
      where: { user: { firebaseUid, status: 'ACTIVE' } },
      select: { id: true, name: true, avatarKey: true },
    });
  }

  async create(input: CreateViewingProfileInput): Promise<ViewingProfile> {
    const user = await this.prisma.user.findUnique({
      where: { firebaseUid: input.firebaseUid },
      select: { id: true, status: true },
    });
    if (!user) throw new Error('ACCOUNT_NOT_FOUND');
    if (user.status !== 'ACTIVE') throw new Error('ACCOUNT_NOT_AVAILABLE');
    try {
      return await this.prisma.viewingProfile.create({
        data: {
          userId: user.id,
          name: input.name,
          avatarKey: input.avatarKey,
        },
        select: { id: true, name: true, avatarKey: true },
      });
    } catch (error) {
      if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002') {
        throw new Error('PROFILE_ALREADY_EXISTS');
      }
      throw error;
    }
  }

  async update(input: UpdateViewingProfileInput): Promise<ViewingProfile | null> {
    const existing = await this.prisma.viewingProfile.findFirst({
      where: { user: { firebaseUid: input.firebaseUid, status: 'ACTIVE' } },
      select: { id: true },
    });
    if (!existing) return null;
    return this.prisma.viewingProfile.update({
      where: { id: existing.id },
      data: {
        ...(input.name === undefined ? {} : { name: input.name }),
        ...(input.avatarKey === undefined ? {} : { avatarKey: input.avatarKey }),
      },
      select: { id: true, name: true, avatarKey: true },
    });
  }
}
