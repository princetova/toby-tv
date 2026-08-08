CREATE TYPE "CatalogueKind" AS ENUM ('MOVIE', 'SERIES');
CREATE TYPE "PublicationState" AS ENUM ('DRAFT', 'PUBLISHED', 'ARCHIVED');

CREATE TABLE "catalogue_titles" (
    "id" UUID NOT NULL,
    "kind" "CatalogueKind" NOT NULL,
    "title" VARCHAR(200) NOT NULL,
    "slug" VARCHAR(220) NOT NULL,
    "synopsis" TEXT NOT NULL,
    "release_year" SMALLINT NOT NULL,
    "maturity_rating" VARCHAR(16) NOT NULL,
    "runtime_minutes" SMALLINT,
    "poster_ref" VARCHAR(500),
    "backdrop_ref" VARCHAR(500),
    "publication_state" "PublicationState" NOT NULL DEFAULT 'DRAFT',
    "available_from" TIMESTAMPTZ(3),
    "available_until" TIMESTAMPTZ(3),
    "published_at" TIMESTAMPTZ(3),
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,
    CONSTRAINT "catalogue_titles_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "catalogue_titles_slug_format_check" CHECK ("slug" ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
    CONSTRAINT "catalogue_titles_release_year_check" CHECK ("release_year" BETWEEN 1888 AND 2200),
    CONSTRAINT "catalogue_titles_runtime_check" CHECK (
      ("kind" = 'MOVIE' AND "runtime_minutes" > 0) OR
      ("kind" = 'SERIES' AND "runtime_minutes" IS NULL)
    ),
    CONSTRAINT "catalogue_titles_availability_check" CHECK (
      "available_until" IS NULL OR "available_from" IS NULL OR "available_until" > "available_from"
    ),
    CONSTRAINT "catalogue_titles_published_at_check" CHECK (
      "publication_state" <> 'PUBLISHED' OR "published_at" IS NOT NULL
    )
);

CREATE TABLE "catalogue_genres" (
    "id" UUID NOT NULL,
    "name" VARCHAR(80) NOT NULL,
    "slug" VARCHAR(80) NOT NULL,
    CONSTRAINT "catalogue_genres_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "catalogue_genres_slug_format_check" CHECK ("slug" ~ '^[a-z0-9]+(-[a-z0-9]+)*$')
);

CREATE TABLE "catalogue_title_genres" (
    "title_id" UUID NOT NULL,
    "genre_id" UUID NOT NULL,
    CONSTRAINT "catalogue_title_genres_pkey" PRIMARY KEY ("title_id", "genre_id")
);

CREATE TABLE "catalogue_seasons" (
    "id" UUID NOT NULL,
    "series_id" UUID NOT NULL,
    "season_number" SMALLINT NOT NULL,
    "title" VARCHAR(200) NOT NULL,
    "synopsis" TEXT,
    "poster_ref" VARCHAR(500),
    "publication_state" "PublicationState" NOT NULL DEFAULT 'DRAFT',
    "available_from" TIMESTAMPTZ(3),
    "available_until" TIMESTAMPTZ(3),
    "published_at" TIMESTAMPTZ(3),
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,
    CONSTRAINT "catalogue_seasons_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "catalogue_seasons_number_check" CHECK ("season_number" > 0),
    CONSTRAINT "catalogue_seasons_availability_check" CHECK (
      "available_until" IS NULL OR "available_from" IS NULL OR "available_until" > "available_from"
    ),
    CONSTRAINT "catalogue_seasons_published_at_check" CHECK (
      "publication_state" <> 'PUBLISHED' OR "published_at" IS NOT NULL
    )
);

CREATE TABLE "catalogue_episodes" (
    "id" UUID NOT NULL,
    "season_id" UUID NOT NULL,
    "episode_number" SMALLINT NOT NULL,
    "title" VARCHAR(200) NOT NULL,
    "synopsis" TEXT NOT NULL,
    "runtime_minutes" SMALLINT NOT NULL,
    "artwork_ref" VARCHAR(500),
    "publication_state" "PublicationState" NOT NULL DEFAULT 'DRAFT',
    "available_from" TIMESTAMPTZ(3),
    "available_until" TIMESTAMPTZ(3),
    "published_at" TIMESTAMPTZ(3),
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,
    CONSTRAINT "catalogue_episodes_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "catalogue_episodes_number_check" CHECK ("episode_number" > 0),
    CONSTRAINT "catalogue_episodes_runtime_check" CHECK ("runtime_minutes" > 0),
    CONSTRAINT "catalogue_episodes_availability_check" CHECK (
      "available_until" IS NULL OR "available_from" IS NULL OR "available_until" > "available_from"
    ),
    CONSTRAINT "catalogue_episodes_published_at_check" CHECK (
      "publication_state" <> 'PUBLISHED' OR "published_at" IS NOT NULL
    )
);

CREATE UNIQUE INDEX "catalogue_titles_slug_key" ON "catalogue_titles"("slug");
CREATE INDEX "catalogue_titles_kind_publication_state_release_year_id_idx"
  ON "catalogue_titles"("kind", "publication_state", "release_year" DESC, "id");
CREATE INDEX "catalogue_titles_publication_state_available_from_available_until_idx"
  ON "catalogue_titles"("publication_state", "available_from", "available_until");
CREATE UNIQUE INDEX "catalogue_genres_name_key" ON "catalogue_genres"("name");
CREATE UNIQUE INDEX "catalogue_genres_slug_key" ON "catalogue_genres"("slug");
CREATE INDEX "catalogue_title_genres_genre_id_title_id_idx"
  ON "catalogue_title_genres"("genre_id", "title_id");
CREATE UNIQUE INDEX "catalogue_seasons_series_id_season_number_key"
  ON "catalogue_seasons"("series_id", "season_number");
CREATE INDEX "catalogue_seasons_series_id_publication_state_season_number_idx"
  ON "catalogue_seasons"("series_id", "publication_state", "season_number");
CREATE INDEX "catalogue_seasons_publication_state_available_from_available_until_idx"
  ON "catalogue_seasons"("publication_state", "available_from", "available_until");
CREATE UNIQUE INDEX "catalogue_episodes_season_id_episode_number_key"
  ON "catalogue_episodes"("season_id", "episode_number");
CREATE INDEX "catalogue_episodes_season_id_publication_state_episode_number_idx"
  ON "catalogue_episodes"("season_id", "publication_state", "episode_number");
CREATE INDEX "catalogue_episodes_publication_state_available_from_available_until_idx"
  ON "catalogue_episodes"("publication_state", "available_from", "available_until");

ALTER TABLE "catalogue_title_genres"
ADD CONSTRAINT "catalogue_title_genres_title_id_fkey"
FOREIGN KEY ("title_id") REFERENCES "catalogue_titles"("id")
ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "catalogue_title_genres"
ADD CONSTRAINT "catalogue_title_genres_genre_id_fkey"
FOREIGN KEY ("genre_id") REFERENCES "catalogue_genres"("id")
ON DELETE RESTRICT ON UPDATE CASCADE;

ALTER TABLE "catalogue_seasons"
ADD CONSTRAINT "catalogue_seasons_series_id_fkey"
FOREIGN KEY ("series_id") REFERENCES "catalogue_titles"("id")
ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "catalogue_episodes"
ADD CONSTRAINT "catalogue_episodes_season_id_fkey"
FOREIGN KEY ("season_id") REFERENCES "catalogue_seasons"("id")
ON DELETE CASCADE ON UPDATE CASCADE;
