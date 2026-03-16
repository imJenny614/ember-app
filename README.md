# Ember

> 捕捉线下灵感对话，自动拆解成原子知识卡片，通过锁屏 Widget 在意想不到的时刻重新呈现。

不是会议记录工具。不替代用户思考。只做一个好的"扰动者"。

---

## Tech Stack

| Layer | Technology |
|-------|-----------|
| iOS | Swift + SwiftUI, WidgetKit, AVFoundation (iOS 17+) |
| Backend | Node.js + Express + TypeScript |
| Database | Supabase (PostgreSQL + pgvector) |
| Storage | Supabase Storage |
| Transcription | OpenAI Whisper API (`whisper-1`) |
| AI Extraction | Anthropic Claude (`claude-sonnet-4-20250514`) |
| Embeddings | OpenAI (`text-embedding-3-small`) |

---

## Project Structure

```
ember/
├── backend/                    # Node.js backend
│   ├── src/
│   │   ├── index.ts            # Express server entry
│   │   ├── routes/
│   │   │   ├── recordings.ts   # POST /api/v1/recordings
│   │   │   └── cards.ts        # GET /api/v1/cards, /random, /:id
│   │   ├── services/
│   │   │   ├── whisper.ts      # Audio transcription
│   │   │   ├── claude.ts       # Insight card extraction
│   │   │   └── embeddings.ts   # Vector generation
│   │   └── db/
│   │       └── supabase.ts     # Supabase client
│   ├── package.json
│   ├── tsconfig.json
│   └── .env.example
├── ios/
│   └── Ember/
│       ├── Ember.xcodeproj/
│       └── Ember/
│           ├── App/
│           │   └── EmberApp.swift
│           ├── Views/
│           │   ├── HomeView.swift
│           │   ├── RecordingView.swift
│           │   ├── CardListView.swift
│           │   └── CardDetailView.swift
│           ├── Models/
│           │   ├── InsightCard.swift
│           │   └── Recording.swift
│           ├── Services/
│           │   ├── AudioRecorder.swift
│           │   └── APIClient.swift
│           └── Widget/
│               └── EmberWidget.swift
├── database/
│   └── schema.sql              # Supabase SQL setup
└── README.md
```

---

## Setup

### 1. Database (Supabase)

1. Create a new project at [supabase.com](https://supabase.com)
2. Enable the **pgvector** extension: Dashboard → Extensions → search "vector" → enable
3. Create a storage bucket named `ember-audio` (set to public)
4. Run the SQL in `database/schema.sql` via the SQL Editor

### 2. Backend

```bash
cd backend
cp .env.example .env
# Fill in your keys:
#   SUPABASE_URL
#   SUPABASE_SERVICE_ROLE_KEY
#   OPENAI_API_KEY
#   ANTHROPIC_API_KEY

npm install
npm run dev        # Development with hot reload
# or
npm run build && npm start   # Production
```

**Test the pipeline with curl:**
```bash
# Upload a test audio file
curl -X POST http://localhost:3000/api/v1/recordings \
  -F "audio=@test.m4a"

# Check status
curl http://localhost:3000/api/v1/recordings/<recording_id>/status

# List cards
curl http://localhost:3000/api/v1/cards

# Random card (for widget)
curl http://localhost:3000/api/v1/cards/random
```

### 3. iOS App

1. Open `ios/Ember/Ember.xcodeproj` in Xcode 15+
2. In `APIClient.swift`, update `baseURL` to point to your backend
3. Set your development team in project signing settings
4. Build & run on iOS 17+ device or simulator

**Microphone permission** is declared in the build settings (`NSMicrophoneUsageDescription`). No manual `Info.plist` edits needed.

---

## API Reference

### `POST /api/v1/recordings`

Upload an audio file for processing.

**Request:** `multipart/form-data`
- `audio` (file) — `.m4a` audio file
- `duration_sec` (optional int)
- `location_hint` (optional string)

**Response:** `202 Accepted`
```json
{ "recording_id": "uuid", "status": "processing" }
```

Processing runs asynchronously: Whisper → Claude → embeddings → DB insert.

---

### `GET /api/v1/recordings/:id/status`

**Response:**
```json
{ "recording_id": "uuid", "status": "done|processing", "processed_at": "..." }
```

---

### `GET /api/v1/cards`

List all cards, newest first.

**Query params:** `?tag=xxx`

**Response:**
```json
{ "cards": [{ "id": "...", "content": "...", "tags": [...], "created_at": "..." }] }
```

---

### `GET /api/v1/cards/random`

Return one random card not surfaced in the last 7 days. Updates `last_surfaced_at` and `surface_count`.

---

### `GET /api/v1/cards/:id`

Get a single card by ID.

---

## Architecture Notes

### Processing Pipeline

```
iOS upload (.m4a)
  → Supabase Storage  (audio_url saved)
  → Whisper API       (transcript)
  → Claude API        (insight_cards[] JSON)
  → OpenAI Embeddings (vector per card, batch)
  → insight_cards table insert
  → recordings.processed_at updated
```

The pipeline runs fully asynchronously after the `/recordings` endpoint returns `202`.

### Widget

- Uses `StaticConfiguration` with `TimelineProvider`
- Fetches `/api/v1/cards/random` directly from the widget extension
- Timeline refreshes every 24 hours
- Supports `.systemSmall` and `.accessoryRectangular` (lock screen) families

---

## Deployment (Railway / Fly.io)

**Railway:**
```bash
# In /backend directory
railway init
railway up
```

**Environment variables** to set in your hosting dashboard:
- `SUPABASE_URL`
- `SUPABASE_SERVICE_ROLE_KEY`
- `OPENAI_API_KEY`
- `ANTHROPIC_API_KEY`
- `PORT` (Railway sets this automatically)

After deploying, update the `baseURL` in `APIClient.swift` and `EmberWidget.swift` to your production URL.
