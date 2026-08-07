CREATE TABLE "viewing_profiles" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "name" VARCHAR(80) NOT NULL,
    "avatar_key" VARCHAR(64),
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,

    CONSTRAINT "viewing_profiles_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "viewing_profiles_user_id_key"
ON "viewing_profiles"("user_id");

ALTER TABLE "viewing_profiles"
ADD CONSTRAINT "viewing_profiles_user_id_fkey"
FOREIGN KEY ("user_id") REFERENCES "users"("id")
ON DELETE CASCADE ON UPDATE CASCADE;
