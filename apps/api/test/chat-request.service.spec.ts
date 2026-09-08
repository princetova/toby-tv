import { randomUUID } from "node:crypto";
import { readFileSync } from "node:fs";
import { describe, expect, it, vi } from "vitest";
import { validate } from "class-validator";
import type { FirebaseIdentity } from "../src/auth/domain/auth.models.js";
import { AccessTokenGuard } from "../src/auth/presentation/access-token.guard.js";
import {
  ChatRequestService,
  REQUEST_COOLDOWN_MS,
} from "../src/chat-requests/chat-request.service.js";
import {
  ChatRequestController,
  IncomingRequestsDto,
  SendChatRequestDto,
} from "../src/chat-requests/chat-request.controller.js";
import { PrismaChatRequestStore } from "../src/chat-requests/prisma-chat-request.store.js";
import type { PrismaService } from "../src/prisma/prisma.service.js";
import type {
  ChatRequestStore,
  RequestRecord,
  SocialProfile,
  PagePosition,
  RequestStatus,
} from "../src/chat-requests/chat-request.models.js";

class MemoryStore implements ChatRequestStore {
  profiles = ["a", "b", "c"].map((name) => ({
    id: randomUUID(),
    publicId: randomUUID(),
    name,
    avatarKey: null,
  }));
  rows: RequestRecord[] = [];
  blocks = new Set<string>();
  creates = 0;
  blockPair(a: string, b: string) {
    this.blocks.add([a, b].sort().join(':'));
  }
  async pairBlocked(a: string, b: string) {
    return this.blocks.has([a, b].sort().join(':'));
  }
  async viewer(uid: string) {
    return this.profiles.find((p) => p.name === uid) ?? null;
  }
  async publicProfile(id: string) {
    return this.profiles.find((p) => p.publicId === id) ?? null;
  }
  async profile(id: string) {
    return this.profiles.find((p) => p.id === id) ?? null;
  }
  async pair(a: string, b: string) {
    return (
      this.rows.find(
        (r) =>
          [r.senderId, r.recipientId].includes(a) &&
          [r.senderId, r.recipientId].includes(b),
      ) ?? null
    );
  }
  async request(id: string) {
    return this.rows.find((r) => r.requestId === id) ?? null;
  }
  async create(senderId: string, recipientId: string, now: Date) {
    this.creates++;
    if (
      this.rows.some(
        (r) =>
          [r.senderId, r.recipientId].includes(senderId) &&
          [r.senderId, r.recipientId].includes(recipientId),
      )
    )
      return false;
    this.rows.push({
      requestId: randomUUID(),
      senderId,
      recipientId,
      status: "PENDING",
      createdAt: now,
      updatedAt: now,
    });
    return true;
  }
  async restart(
    row: RequestRecord,
    senderId: string,
    recipientId: string,
    now: Date,
  ) {
    const index = this.rows.findIndex(
      (r) =>
        r.requestId === row.requestId &&
        ["DECLINED", "CANCELLED"].includes(r.status),
    );
    if (index < 0) return false;
    this.rows[index] = {
      requestId: randomUUID(),
      senderId,
      recipientId,
      status: "PENDING",
      createdAt: now,
      updatedAt: now,
    };
    return true;
  }
  async transition(
    id: string,
    status: Exclude<RequestStatus, "PENDING">,
    now: Date,
  ) {
    const index = this.rows.findIndex(
      (r) => r.requestId === id && r.status === "PENDING",
    );
    if (index < 0) return false;
    this.rows[index] = { ...this.rows[index]!, status, updatedAt: now };
    return true;
  }
  async incoming(id: string, limit: number, after?: PagePosition) {
    return this.rows
      .filter(
        (r) =>
          r.recipientId === id &&
          r.status === "PENDING" &&
          (!after ||
            r.createdAt < after.createdAt ||
            (+r.createdAt === +after.createdAt &&
              r.requestId < after.requestId)),
      )
      .sort(
        (a, b) =>
          +b.createdAt - +a.createdAt || b.requestId.localeCompare(a.requestId),
      )
      .slice(0, limit + 1)
      .map((r) => ({
        ...r,
        sender: this.profiles.find((p) => p.id === r.senderId)!,
      }));
  }
}
const identity = (uid: string): FirebaseIdentity => ({
  uid,
  email: "fixture@example.test",
  emailVerified: true,
});
function fixture() {
  const store = new MemoryStore();
  const service = new ChatRequestService(store, {
    canProfilesMessage: async (profileA: string, profileB: string) => {
      const row = await store.pair(profileA, profileB);
      return row?.status === "ACCEPTED" && !(await store.pairBlocked(profileA, profileB));
    },
  } as never);
  const [a, b, c] = store.profiles as [
    SocialProfile,
    SocialProfile,
    SocialProfile,
  ];
  return { store, service, a, b, c };
}

describe("Chat requests core", () => {
  it("sends, exposes direction and deduplicates pending sends", async () => {
    const { store, service, b } = fixture();
    const first = await service.send(identity("a"), b.publicId);
    expect(first.state).toBe("OUTGOING_PENDING");
    expect(await service.send(identity("a"), b.publicId)).toEqual(first);
    expect(store.rows).toHaveLength(1);
    expect(store.creates).toBe(1);
  });
  it("simultaneous cross requests produce one pending pair, never auto-accept", async () => {
    const { store, service, a, b } = fixture();
    const results = await Promise.all([
      service.send(identity("a"), b.publicId),
      service.send(identity("b"), a.publicId),
    ]);
    expect(results.map((r) => r.state).sort()).toEqual([
      "INCOMING_PENDING",
      "OUTGOING_PENDING",
    ]);
    expect(store.rows).toHaveLength(1);
  });
  it("rejects self requests and returns SELF lookup", async () => {
    const { service, a } = fixture();
    await expect(service.send(identity("a"), a.publicId)).rejects.toMatchObject(
      { status: 400 },
    );
    expect((await service.relationship(identity("a"), a.publicId)).state).toBe(
      "SELF",
    );
  });
  it("requires verified active server-resolved profile", async () => {
    const { service, b } = fixture();
    await expect(
      service.send(identity("missing"), b.publicId),
    ).rejects.toMatchObject({ status: 403 });
    await expect(
      service.send({ ...identity("a"), emailVerified: false }, b.publicId),
    ).rejects.toMatchObject({ status: 403 });
  });
  it("rejects missing or malformed recipients", async () => {
    const { service } = fixture();
    for (const id of [randomUUID(), "not-an-id"])
      await expect(service.send(identity("a"), id)).rejects.toMatchObject({
        status: 404,
      });
  });
  it("accepts atomically; duplicate accept is safe; connected cannot resend", async () => {
    const { service, store, a, b } = fixture();
    const sent = await service.send(identity("a"), b.publicId);
    const accepted = await Promise.all([
      service.act(identity("b"), sent.requestId!, "accept"),
      service.act(identity("b"), sent.requestId!, "accept"),
    ]);
    expect(accepted.every((r) => r.state === "CONNECTED")).toBe(true);
    expect(await service.hasAcceptedConnection(identity("a"), b.publicId)).toBe(
      true,
    );
    expect(await service.hasAcceptedConnection(identity("b"), a.publicId)).toBe(
      true,
    );
    expect(store.rows).toHaveLength(1);
    await expect(service.send(identity("a"), b.publicId)).rejects.toMatchObject(
      { status: 409 },
    );
  });
  it("uses a non-directional restricted state and rejects sends across either block direction", async () => {
    const { service, store, a, b } = fixture();
    store.blockPair(a.id, b.id);
    expect((await service.relationship(identity("a"), b.publicId)).state).toBe(
      "RESTRICTED",
    );
    expect((await service.relationship(identity("b"), a.publicId)).state).toBe(
      "RESTRICTED",
    );
    await expect(service.send(identity("a"), b.publicId)).rejects.toMatchObject(
      { status: 404 },
    );
    await expect(service.send(identity("b"), a.publicId)).rejects.toMatchObject(
      { status: 404 },
    );
  });
  it("a stale accept cannot restore a blocked pending pair", async () => {
    const { service, store, a, b } = fixture();
    const sent = await service.send(identity("a"), b.publicId);
    store.blockPair(a.id, b.id);
    await expect(
      service.act(identity("b"), sent.requestId!, "accept"),
    ).rejects.toMatchObject({ status: 409 });
    expect(await service.canProfilesMessage(identity("a"), b.publicId)).toBe(
      false,
    );
  });
  for (const action of ["accept", "decline", "cancel"] as const) {
    it(`rejects unauthorized ${action}`, async () => {
      const { service, b } = fixture();
      const sent = await service.send(identity("a"), b.publicId);
      await expect(
        service.act(identity("c"), sent.requestId!, action),
      ).rejects.toMatchObject({ status: 404 });
      await expect(
        service.act(
          identity(action === "cancel" ? "b" : "a"),
          sent.requestId!,
          action,
        ),
      ).rejects.toMatchObject({ status: 404 });
    });
  }
  for (const action of ["decline", "cancel"] as const) {
    it(`${action} removes pending and preserves the correct resend rule`, async () => {
      const { service, b } = fixture();
      const sent = await service.send(identity("a"), b.publicId);
      const actor = identity(action === "cancel" ? "a" : "b");
      expect((await service.act(actor, sent.requestId!, action)).state).toBe(
        "NONE",
      );
      expect((await service.act(actor, sent.requestId!, action)).state).toBe(
        "NONE",
      );
      expect(
        (await service.incoming(identity("b"), { limit: 20 })).items,
      ).toHaveLength(0);
      await expect(
        service.act(identity("b"), sent.requestId!, "accept"),
      ).rejects.toMatchObject({ status: 409 });
      if (action === "decline") {
        await expect(
          service.send(identity("a"), b.publicId),
        ).rejects.toMatchObject({ status: 429 });
      } else {
        expect((await service.send(identity("a"), b.publicId)).state).toBe(
          "OUTGOING_PENDING",
        );
      }
    });
  }
  it("resend rotates request ID so a stale accept cannot act on the new cycle", async () => {
    const { service, store, b } = fixture();
    const sent = await service.send(identity("a"), b.publicId);
    await service.act(identity("a"), sent.requestId!, "cancel");
    const [again, duplicate] = await Promise.all([
      service.send(identity("a"), b.publicId),
      service.send(identity("a"), b.publicId),
    ]);
    expect(duplicate.requestId).toBe(again.requestId);
    expect(again.state).toBe("OUTGOING_PENDING");
    expect(again.requestId).not.toBe(sent.requestId);
    await expect(
      service.act(identity("b"), sent.requestId!, "accept"),
    ).rejects.toMatchObject({ status: 404 });
    await expect(
      service.act(identity("a"), sent.requestId!, "cancel"),
    ).rejects.toMatchObject({ status: 404 });
    expect(store.rows).toHaveLength(1);
  });
  it("declined cooldown expires normally", async () => {
    const { service, store, b } = fixture();
    const sent = await service.send(identity("a"), b.publicId);
    await service.act(identity("b"), sent.requestId!, "decline");
    store.rows[0]!.updatedAt = new Date(Date.now() - REQUEST_COOLDOWN_MS - 1);
    expect((await service.send(identity("a"), b.publicId)).state).toBe(
      "OUTGOING_PENDING",
    );
  });
  it("accept versus decline has only one winning transition", async () => {
    const { service, store, b } = fixture();
    const sent = await service.send(identity("a"), b.publicId);
    const results = await Promise.allSettled([
      service.act(identity("b"), sent.requestId!, "accept"),
      service.act(identity("b"), sent.requestId!, "decline"),
    ]);
    expect(results.filter((r) => r.status === "fulfilled")).toHaveLength(1);
    expect(["ACCEPTED", "DECLINED"]).toContain(store.rows[0]!.status);
  });
  it("incoming uses stable newest cursor, bounded pages and current safe sender fields", async () => {
    const { service, store, b } = fixture();
    await service.send(identity("a"), b.publicId);
    await service.send(identity("c"), b.publicId);
    store.profiles[0]!.name = "Updated name";
    const first = await service.incoming(identity("b"), { limit: 1 });
    const second = await service.incoming(identity("b"), {
      limit: 1,
      cursor: first.nextCursor!,
    });
    expect([...first.items, ...second.items]).toHaveLength(2);
    expect(first.items[0]!.requestId).not.toBe(second.items[0]!.requestId);
    expect(second.nextCursor).toBeNull();
    const sender = [...first.items, ...second.items].find(
      (r) => r.sender.displayName === "Updated name",
    )!.sender;
    expect(Object.keys(sender).sort()).toEqual([
      "avatarRef",
      "displayName",
      "publicProfileId",
    ]);
    expect(JSON.stringify(first)).not.toMatch(
      /firebase|email|senderId|recipientId|userId/,
    );
    await expect(
      service.incoming(identity("c"), { limit: 1, cursor: first.nextCursor! }),
    ).rejects.toMatchObject({ status: 400 });
  });
  it("invalid page/cursor is rejected", async () => {
    const { service } = fixture();
    await expect(
      service.incoming(identity("a"), { limit: 51 }),
    ).rejects.toMatchObject({ status: 400 });
    await expect(
      service.incoming(identity("a"), { limit: 20, cursor: "bad" }),
    ).rejects.toMatchObject({ status: 400 });
  });
  it("inactive participants cannot be accepted or used as a connection", async () => {
    const { service, store, b } = fixture();
    const sent = await service.send(identity("a"), b.publicId);
    store.profiles = store.profiles.filter((p) => p.name !== "a");
    await expect(
      service.act(identity("b"), sent.requestId!, "accept"),
    ).rejects.toMatchObject({ status: 404 });
  });
  it("guards, throttle metadata and strict DTO reject spoofed ownership", async () => {
    expect(Reflect.getMetadata("__guards__", ChatRequestController)).toContain(
      AccessTokenGuard,
    );
    expect(
      Reflect.getMetadata(
        "THROTTLER:LIMITdefault",
        ChatRequestController.prototype.send,
      ),
    ).toBe(5);
    const dto = Object.assign(new SendChatRequestDto(), {
      recipientPublicProfileId: randomUUID(),
      senderId: randomUUID(),
      status: "ACCEPTED",
    });
    expect(
      (await validate(dto, { whitelist: true, forbidNonWhitelisted: true }))
        .length,
    ).toBe(2);
    expect(
      (await validate(Object.assign(new IncomingRequestsDto(), { limit: 51 })))
        .length,
    ).toBe(1);
  });
  it("repository performs a bounded joined sender select and pending compare-and-swap", async () => {
    const findMany = vi.fn().mockResolvedValue([]),
      updateMany = vi.fn().mockResolvedValue({ count: 1 });
    const transaction = {
      $executeRaw: vi.fn().mockResolvedValue(1),
      profileBlock: { count: vi.fn().mockResolvedValue(0) },
      chatRequest: {
        findUnique: vi.fn().mockResolvedValue({
          id: randomUUID(),
          senderId: randomUUID(),
          recipientId: randomUUID(),
        }),
        updateMany,
      },
      notification: {
        updateMany: vi.fn().mockResolvedValue({ count: 1 }),
        create: vi.fn().mockResolvedValue({ id: randomUUID() }),
      },
    };
    const store = new PrismaChatRequestStore({
      chatRequest: { findMany },
      $transaction: (operation: (value: typeof transaction) => unknown) =>
        operation(transaction),
    } as unknown as PrismaService);
    await store.incoming("owner", 20);
    expect(findMany).toHaveBeenCalledOnce();
    expect(findMany.mock.calls[0]![0]).toMatchObject({
      where: {
        recipientId: "owner",
        status: "PENDING",
        sender: { user: { status: "ACTIVE" } },
      },
      take: 21,
      select: {
        sender: { select: { publicId: true, name: true, avatarKey: true } },
      },
    });
    const transitionRequestId = randomUUID();
    await store.transition(transitionRequestId, "ACCEPTED", new Date());
    expect(transaction.$executeRaw).toHaveBeenCalledOnce();
    expect(updateMany.mock.calls[0]![0].where).toEqual({
      requestId: transitionRequestId,
      status: "PENDING",
    });
  });
  it("migration enforces canonical unordered pair, FKs and indexed unique relationship", () => {
    const sql = readFileSync(
      "prisma/migrations/20260903000200_chat_requests_core/migration.sql",
      "utf8",
    );
    expect(sql).toContain('LEAST("sender_id", "recipient_id")');
    expect(sql).toContain('GREATEST("sender_id", "recipient_id")');
    expect(sql).toContain(
      'CREATE UNIQUE INDEX "chat_requests_pair_low_pair_high_key"',
    );
    expect(sql.match(/FOREIGN KEY/g)).toHaveLength(2);
    expect(sql).not.toMatch(/DROP TABLE|TRUNCATE|DELETE FROM|DROP COLUMN/i);
  });
});
