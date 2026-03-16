import { Router, Request, Response } from 'express';
import multer from 'multer';
import path from 'path';
import fs from 'fs';
import { supabase } from '../db/supabase';
import { transcribeAudio } from '../services/whisper';
import { extractInsightCards } from '../services/claude';
import { generateEmbeddingsBatch } from '../services/embeddings';

const router = Router();

const upload = multer({
  dest: '/tmp/ember-uploads/',
  limits: { fileSize: 50 * 1024 * 1024 }, // 50MB
  fileFilter: (_req, file, cb) => {
    const allowed = ['.m4a', '.mp3', '.mp4', '.wav', '.webm', '.ogg'];
    const ext = path.extname(file.originalname).toLowerCase();
    if (allowed.includes(ext) || file.mimetype.startsWith('audio/')) {
      cb(null, true);
    } else {
      cb(new Error('Only audio files are allowed'));
    }
  },
});

// POST /api/v1/recordings
router.post('/', upload.single('audio'), async (req: Request, res: Response) => {
  const file = req.file;
  if (!file) {
    res.status(400).json({ error: 'No audio file provided' });
    return;
  }

  const locationHint = req.body.location_hint as string | undefined;

  try {
    // Upload to Supabase Storage
    const fileBuffer = fs.readFileSync(file.path);
    const storageKey = `recordings/${Date.now()}-${file.originalname || 'audio.m4a'}`;

    const { error: uploadError } = await supabase.storage
      .from('ember-audio')
      .upload(storageKey, fileBuffer, {
        contentType: file.mimetype || 'audio/m4a',
        upsert: false,
      });

    if (uploadError) {
      console.error('Supabase Storage upload error:', uploadError);
      res.status(500).json({ error: 'Failed to upload audio file' });
      return;
    }

    const { data: urlData } = supabase.storage.from('ember-audio').getPublicUrl(storageKey);
    const audioUrl = urlData.publicUrl;

    // Insert recording record
    const { data: recording, error: dbError } = await supabase
      .from('recordings')
      .insert({
        audio_url: audioUrl,
        duration_sec: req.body.duration_sec ? parseInt(req.body.duration_sec) : null,
        location_hint: locationHint || null,
        processed_at: null,
      })
      .select()
      .single();

    if (dbError || !recording) {
      console.error('DB insert error:', dbError);
      res.status(500).json({ error: 'Failed to save recording' });
      return;
    }

    // Respond immediately, process async
    res.status(202).json({ recording_id: recording.id, status: 'processing' });

    // Async pipeline
    processRecording(recording.id, file.path).catch((err) => {
      console.error(`Pipeline error for recording ${recording.id}:`, err);
    });
  } catch (err) {
    console.error('Upload handler error:', err);
    if (!res.headersSent) {
      res.status(500).json({ error: 'Internal server error' });
    }
  }
});

async function processRecording(recordingId: string, audioFilePath: string): Promise<void> {
  try {
    // 1. Transcribe
    console.log(`[${recordingId}] Transcribing...`);
    const transcript = await transcribeAudio(audioFilePath);

    await supabase.from('recordings').update({ transcript }).eq('id', recordingId);

    // 2. Extract insight cards
    console.log(`[${recordingId}] Extracting cards...`);
    const cards = await extractInsightCards(transcript);

    if (cards.length === 0) {
      console.log(`[${recordingId}] No cards extracted.`);
    } else {
      // 3. Generate embeddings in batch
      console.log(`[${recordingId}] Generating embeddings for ${cards.length} cards...`);
      const embeddings = await generateEmbeddingsBatch(cards.map((c) => c.content));

      // 4. Batch insert cards
      const cardRows = cards.map((card, i) => ({
        content: card.content,
        tags: card.tags,
        embedding: JSON.stringify(embeddings[i]),
        source_recording_id: recordingId,
      }));

      const { error: cardsError } = await supabase.from('insight_cards').insert(cardRows);

      if (cardsError) {
        console.error(`[${recordingId}] Failed to insert cards:`, cardsError);
      }
    }

    // 5. Mark recording as processed
    await supabase
      .from('recordings')
      .update({ processed_at: new Date().toISOString() })
      .eq('id', recordingId);

    console.log(`[${recordingId}] Done. ${cards.length} cards created.`);
  } finally {
    // Clean up temp file
    try {
      fs.unlinkSync(audioFilePath);
    } catch {}
  }
}

// GET /api/v1/recordings/:id/status
router.get('/:id/status', async (req: Request, res: Response) => {
  const { id } = req.params;

  const { data, error } = await supabase
    .from('recordings')
    .select('id, processed_at, transcript')
    .eq('id', id)
    .single();

  if (error || !data) {
    res.status(404).json({ error: 'Recording not found' });
    return;
  }

  res.json({
    recording_id: data.id,
    status: data.processed_at ? 'done' : 'processing',
    processed_at: data.processed_at,
  });
});

export default router;
