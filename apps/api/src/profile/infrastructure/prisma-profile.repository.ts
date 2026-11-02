import { Injectable } from '@nestjs/common';
import { Prisma } from '../../generated/prisma/client.js';

import { PrismaService } from '../../prisma/prisma.service.js';
import type {
  CreateViewingProfileInput,
  PublicViewingProfileRecord,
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
    return this.prisma.viewingProfile
      .findFirst({
        where: { user: { firebaseUid, status: 'ACTIVE' } },
        select: {
          id: true,
          publicId: true,
          name: true,
          avatarKey: true,
          publicBio: true,
        },
      })
      .then((profile) => (profile ? mapViewingProfile(profile) : null));
  }

  async findPublicById(
    publicProfileId: string,
  ): Promise<PublicViewingProfileRecord | null> {
    const profile = await this.prisma.viewingProfile.findFirst({
      where: {
        publicId: publicProfileId,
        user: {
          status: 'ACTIVE',
          emailVerifiedAt: { not: null },
          firebaseUid: { not: null },
        },
      },
      select: {
        publicId: true,
        name: true,
        avatarKey: true,
        publicBio: true,
        user: { select: { firebaseUid: true } },
      },
    });
    if (!profile?.user.firebaseUid) return null;
    return {
      publicProfileId: profile.publicId,
      displayName: profile.name,
      avatarRef: profile.avatarKey,
      bio: profile.publicBio,
      ownerFirebaseUid: profile.user.firebaseUid,
    };
  }

  async create(input: CreateViewingProfileInput): Promise<ViewingProfile> {
    const user = await this.prisma.user.findUnique({
      where: { firebaseUid: input.firebaseUid },
      select: { id: true, status: true },
    });
    if (!user) throw new Error('ACCOUNT_NOT_FOUND');
    if (user.status !== 'ACTIVE') throw new Error('ACCOUNT_NOT_AVAILABLE');
    try {
      return await this.prisma.viewingProfile
        .create({
          data: {
            userId: user.id,
            name: input.name,
            avatarKey: input.avatarKey,
          },
          select: {
            id: true,
            publicId: true,
            name: true,
            avatarKey: true,
            publicBio: true,
          },
        })
        .then(mapViewingProfile);
    } catch (error) {
      if (
        error instanceof Prisma.PrismaClientKnownRequestError &&
        error.code === 'P2002'
      ) {
        throw new Error('PROFILE_ALREADY_EXISTS');
      }
      throw error;
    }
  }

  async update(
    input: UpdateViewingProfileInput,
  ): Promise<ViewingProfile | null> {
    const existing = await this.prisma.viewingProfile.findFirst({
      where: { user: { firebaseUid: input.firebaseUid, status: 'ACTIVE' } },
      select: { id: true },
    });
    if (!existing) return null;
    return this.prisma.viewingProfile
      .update({
        where: { id: existing.id },
        data: {
          ...(input.name === undefined ? {} : { name: input.name }),
          ...(input.avatarKey === undefined
            ? {}
            : { avatarKey: input.avatarKey }),
          ...(input.bio === undefined ? {} : { publicBio: input.bio }),
        },
        select: {
          id: true,
          publicId: true,
          name: true,
          avatarKey: true,
          publicBio: true,
        },
      })
      .then(mapViewingProfile);
  }
}

function mapViewingProfile(profile: {
  readonly id: string;
  readonly publicId: string;
  readonly name: string;
  readonly avatarKey: string | null;
  readonly publicBio: string | null;
}): ViewingProfile {
  return {
    id: profile.id,
    publicProfileId: profile.publicId,
    name: profile.name,
    avatarKey: profile.avatarKey,
    bio: profile.publicBio,
  };
}
