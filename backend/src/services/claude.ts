import Anthropic from '@anthropic-ai/sdk';

const anthropic = new Anthropic({ apiKey: process.env.ANTHROPIC_API_KEY });

export interface InsightCardData {
  content: string;
  tags: string[];
}

export async function extractInsightCards(transcript: string): Promise<InsightCardData[]> {
  const message = await anthropic.messages.create({
    model: 'claude-sonnet-4-20250514',
    max_tokens: 4096,
    messages: [
      {
        role: 'user',
        content: `你是一个帮助用户沉淀思想的助手。你的工作不是总结，而是提取。

以下是一段对话或独白的transcript：
${transcript}

请从中提取所有值得独立记录的洞察或想法。

规则：
- 每张卡片只包含一个完整的想法
- 用第一人称，保留说话者的原始语气
- 不要解释、不要建议、不要评价
- 如果一个想法不完整或只是过渡，不要提取它
- 每张卡片配1-3个标签

只返回JSON数组，不要任何其他文字：
[{"content": "...", "tags": ["...", "..."]}]`,
      },
    ],
  });

  const rawText = message.content[0].type === 'text' ? message.content[0].text : '';

  // Extract JSON array even if there's surrounding text
  const jsonMatch = rawText.match(/\[[\s\S]*\]/);
  if (!jsonMatch) {
    console.warn('Claude returned no valid JSON array:', rawText);
    return [];
  }

  try {
    const cards: InsightCardData[] = JSON.parse(jsonMatch[0]);
    return cards.filter(
      (card) =>
        card &&
        typeof card.content === 'string' &&
        card.content.trim().length > 0 &&
        Array.isArray(card.tags)
    );
  } catch (err) {
    console.error('Failed to parse Claude response as JSON:', err, rawText);
    return [];
  }
}
