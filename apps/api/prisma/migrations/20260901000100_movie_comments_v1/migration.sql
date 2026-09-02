-- Additive Movie Comments V1 foundation. No existing rows are changed.
CREATE TYPE "CommentModerationState" AS ENUM ('VISIBLE', 'DELETED', 'MODERATED');
CREATE TYPE "CommentReportReason" AS ENUM ('SPAM', 'HARASSMENT', 'HATE_ABUSE', 'SEXUAL_INAPPROPRIATE', 'OTHER');
CREATE TYPE "CommentReportState" AS ENUM ('PENDING', 'REVIEWED', 'DISMISSED');

CREATE TABLE "comments" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "title_id" UUID NOT NULL,
    "profile_id" UUID NOT NULL,
    "parent_comment_id" UUID,
    "body" TEXT NOT NULL,
    "moderation_state" "CommentModerationState" NOT NULL DEFAULT 'VISIBLE',
    "edited_at" TIMESTAMPTZ(3),
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,
    CONSTRAINT "comments_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "comment_likes" (
    "comment_id" UUID NOT NULL,
    "profile_id" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "comment_likes_pkey" PRIMARY KEY ("comment_id", "profile_id")
);

CREATE TABLE "comment_reports" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "comment_id" UUID NOT NULL,
    "reporting_profile_id" UUID NOT NULL,
    "reason" "CommentReportReason" NOT NULL,
    "state" "CommentReportState" NOT NULL DEFAULT 'PENDING',
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "reviewed_at" TIMESTAMPTZ(3),
    CONSTRAINT "comment_reports_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "comments_title_id_parent_comment_id_moderation_state_created_at_id_idx"
ON "comments"("title_id", "parent_comment_id", "moderation_state", "created_at" DESC, "id");
CREATE INDEX "comments_parent_comment_id_moderation_state_created_at_id_idx"
ON "comments"("parent_comment_id", "moderation_state", "created_at" DESC, "id");
CREATE INDEX "comments_profile_id_created_at_id_idx"
ON "comments"("profile_id", "created_at" DESC, "id");
CREATE INDEX "comment_likes_profile_id_created_at_idx"
ON "comment_likes"("profile_id", "created_at" DESC);
CREATE UNIQUE INDEX "comment_reports_comment_id_reporting_profile_id_key"
ON "comment_reports"("comment_id", "reporting_profile_id");
CREATE INDEX "comment_reports_state_created_at_id_idx"
ON "comment_reports"("state", "created_at" DESC, "id");
CREATE INDEX "comment_reports_comment_id_state_idx"
ON "comment_reports"("comment_id", "state");

ALTER TABLE "comments" ADD CONSTRAINT "comments_title_id_fkey"
FOREIGN KEY ("title_id") REFERENCES "catalogue_titles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "comments" ADD CONSTRAINT "comments_profile_id_fkey"
FOREIGN KEY ("profile_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "comments" ADD CONSTRAINT "comments_parent_comment_id_fkey"
FOREIGN KEY ("parent_comment_id") REFERENCES "comments"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "comment_likes" ADD CONSTRAINT "comment_likes_comment_id_fkey"
FOREIGN KEY ("comment_id") REFERENCES "comments"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "comment_likes" ADD CONSTRAINT "comment_likes_profile_id_fkey"
FOREIGN KEY ("profile_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "comment_reports" ADD CONSTRAINT "comment_reports_comment_id_fkey"
FOREIGN KEY ("comment_id") REFERENCES "comments"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "comment_reports" ADD CONSTRAINT "comment_reports_reporting_profile_id_fkey"
FOREIGN KEY ("reporting_profile_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
