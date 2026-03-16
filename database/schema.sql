-- Ember database schema for Supabase
-- Run this in the Supabase SQL Editor

-- Enable pgvector extension (must be enabled first in Extensions dashboard)
create extension if not exists vector;

-- ============================================================
-- Recordings table
-- ============================================================
create table if not exists recordings (
  id uuid primary key default gen_random_uuid(),
  audio_url text not null,
  transcript text,
  duration_sec int,
  location_hint text,
  created_at timestamptz default now(),
  processed_at timestamptz
);

-- ============================================================
-- Insight cards table (core)
-- ============================================================
create table if not exists insight_cards (
  id uuid primary key default gen_random_uuid(),
  content text not null,
  embedding vector(1536),
  tags text[],
  source_recording_id uuid references recordings(id) on delete set null,
  created_at timestamptz default now(),
  last_surfaced_at timestamptz,
  surface_count int default 0
);

-- Index for vector similarity search (cosine distance)
create index if not exists insight_cards_embedding_idx
  on insight_cards
  using ivfflat (embedding vector_cosine_ops)
  with (lists = 100);

-- Index for tag filtering
create index if not exists insight_cards_tags_idx
  on insight_cards using gin(tags);

-- ============================================================
-- Vector similarity search function
-- ============================================================
create or replace function match_cards(
  query_embedding vector(1536),
  match_threshold float default 0.7,
  match_count int default 5
)
returns table(id uuid, content text, tags text[], similarity float)
language sql stable as $$
  select
    id,
    content,
    tags,
    1 - (embedding <=> query_embedding) as similarity
  from insight_cards
  where 1 - (embedding <=> query_embedding) > match_threshold
  order by similarity desc
  limit match_count;
$$;

-- ============================================================
-- Supabase Storage bucket for audio files
-- ============================================================
-- Run this separately or via the Supabase dashboard:
-- insert into storage.buckets (id, name, public)
-- values ('ember-audio', 'ember-audio', true)
-- on conflict do nothing;

-- ============================================================
-- Row Level Security (optional - enable for production)
-- ============================================================
-- alter table recordings enable row level security;
-- alter table insight_cards enable row level security;
