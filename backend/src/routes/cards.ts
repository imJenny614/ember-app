import { Router, Request, Response } from 'express';
import { supabase } from '../db/supabase';

const router = Router();

// GET /api/v1/cards
router.get('/', async (req: Request, res: Response) => {
  const tag = req.query.tag as string | undefined;

  let query = supabase
    .from('insight_cards')
    .select('id, content, tags, source_recording_id, created_at, last_surfaced_at, surface_count')
    .order('created_at', { ascending: false });

  if (tag) {
    query = query.contains('tags', [tag]);
  }

  const { data, error } = await query;

  if (error) {
    console.error('Failed to fetch cards:', error);
    res.status(500).json({ error: 'Failed to fetch cards' });
    return;
  }

  res.json({ cards: data ?? [] });
});

// GET /api/v1/cards/random  — must be before /:id
router.get('/random', async (_req: Request, res: Response) => {
  const sevenDaysAgo = new Date(Date.now() - 7 * 24 * 60 * 60 * 1000).toISOString();

  // Fetch candidates: never surfaced, or not surfaced in last 7 days
  const { data: candidates, error } = await supabase
    .from('insight_cards')
    .select('id, content, tags, created_at, surface_count')
    .or(`last_surfaced_at.is.null,last_surfaced_at.lt.${sevenDaysAgo}`)
    .limit(50);

  if (error) {
    console.error('Failed to fetch random card candidates:', error);
    res.status(500).json({ error: 'Failed to fetch cards' });
    return;
  }

  let card: { id: string; content: string; tags: string[]; created_at: string; surface_count: number } | null = null;

  if (!candidates || candidates.length === 0) {
    // Fallback: return least-recently surfaced card
    const { data: fallback, error: fallbackError } = await supabase
      .from('insight_cards')
      .select('id, content, tags, created_at, surface_count')
      .order('last_surfaced_at', { ascending: true })
      .limit(1)
      .single();

    if (fallbackError || !fallback) {
      res.status(404).json({ error: 'No cards available' });
      return;
    }
    card = fallback;
  } else {
    card = candidates[Math.floor(Math.random() * candidates.length)];
  }

  // Update surfacing stats
  await supabase
    .from('insight_cards')
    .update({
      last_surfaced_at: new Date().toISOString(),
      surface_count: (card.surface_count ?? 0) + 1,
    })
    .eq('id', card.id);

  res.json({ card });
});

// GET /api/v1/cards/:id
router.get('/:id', async (req: Request, res: Response) => {
  const { id } = req.params;

  const { data, error } = await supabase
    .from('insight_cards')
    .select('id, content, tags, source_recording_id, created_at, last_surfaced_at, surface_count')
    .eq('id', id)
    .single();

  if (error || !data) {
    res.status(404).json({ error: 'Card not found' });
    return;
  }

  res.json({ card: data });
});

export default router;
