import { BadRequestException, Body, Controller, HttpCode, Post } from '@nestjs/common';
import { IsOptional, IsString, Length, MaxLength } from 'class-validator';
import sharp from 'sharp';
import { Database } from './db.js';
import { clean } from './validation.js';
import { numericPacks } from './stock.js';

const NUMBER_WORDS: Record<string, number> = {
  // English
  one: 1, two: 2, three: 3, four: 4, five: 5, six: 6, seven: 7, eight: 8, nine: 9, ten: 10,
  eleven: 11, twelve: 12, fifteen: 15, twenty: 20, thirty: 30, fifty: 50, hundred: 100,
  // Hindi (Latin & Devanagari)
  ek: 1, do: 2, teen: 3, char: 4, paanch: 5, panch: 5, chhe: 6, saat: 7, aath: 8, nau: 9, das: 10,
  bees: 20, pachas: 50,
  'एक': 1, 'दो': 2, 'तीन': 3, 'चार': 4, 'पांच': 5, 'पाँच': 5, 'छह': 6, 'सात': 7, 'आठ': 8, 'नौ': 9, 'दस': 10,
  // Gujarati (Latin & Gujarati script)
  be: 2, tran: 3, chha: 6, nav: 9,
  'એક': 1, 'બે': 2, 'ત્રણ': 3, 'ચાર': 4, 'પાંચ': 5, 'છ': 6, 'સાત': 7, 'આઠ': 8, 'નવ': 9, 'દસ': 10,
  'વીસ': 20, 'પચાસ': 50,
};

const UNIT_SYNONYMS: Record<string, string> = {
  box: 'box', boxes: 'box', 'बॉक्स': 'box', 'બોક્સ': 'box',
  carton: 'carton', cartons: 'carton', peti: 'carton', 'पेटी': 'carton', 'કાર્ટન': 'carton', 'કાર્ટૂન': 'carton',
  packet: 'packet', packets: 'packet', pkt: 'packet', 'पैकेट': 'packet', 'પેકેટ': 'packet',
  bag: 'bag', bags: 'bag', bori: 'bag', 'बोरी': 'bag', 'બેગ': 'bag',
  piece: 'piece', pieces: 'piece', pcs: 'piece', pc: 'piece', 'पीस': 'piece', 'નંગ': 'piece',
  kg: 'kg', kilo: 'kg', 'किलो': 'kg', 'કિલો': 'kg',
};

const GU_DEVA_DIGITS: Record<string, string> = {
  '૦': '0', '૧': '1', '૨': '2', '૩': '3', '૪': '4', '૫': '5', '૬': '6', '૭': '7', '૮': '8', '૯': '9',
  '०': '0', '१': '1', '२': '2', '३': '3', '४': '4', '५': '5', '६': '6', '७': '7', '८': '8', '९': '9',
};

function normalizeDigits(text: string): string {
  return text.replace(/[૦-૯०-९]/g, (ch) => GU_DEVA_DIGITS[ch] ?? ch);
}

function parseQty(token: string): number | null {
  const norm = normalizeDigits(token).toLowerCase();
  if (/^\d+$/.test(norm)) {
    const n = Number(norm);
    return n > 0 && n <= 100000 ? n : null;
  }
  return NUMBER_WORDS[norm] ?? null;
}

class VoiceInput {
  @IsString() @Length(2, 500) text!: string;
  @IsOptional() @IsString() language?: string;
}

class ImageMatchInput {
  @IsString() @MaxLength(1400000) image!: string;
}

type Descriptor = {
  colorHist: number[];
  luminance: number[];
  edges: number[];
};

const descriptorCache = new Map<string, Descriptor>();

async function extractDescriptor(buf: Buffer): Promise<Descriptor> {
  const rgb = await sharp(buf, { limitInputPixels: 16000000, failOn: 'error' })
    .rotate()
    .resize(32, 32, { fit: 'cover' })
    .removeAlpha()
    .raw()
    .toBuffer();
  const colorHist = new Array<number>(24).fill(0);
  const pixelCount = rgb.length / 3;
  for (let i = 0; i < rgb.length; i += 3) {
    colorHist[Math.min(7, rgb[i]! >> 5)]! += 1;
    colorHist[8 + Math.min(7, rgb[i + 1]! >> 5)]! += 1;
    colorHist[16 + Math.min(7, rgb[i + 2]! >> 5)]! += 1;
  }
  for (let i = 0; i < colorHist.length; i++) colorHist[i] = colorHist[i]! / (pixelCount * 3);

  const gray = await sharp(buf, { limitInputPixels: 16000000, failOn: 'error' })
    .rotate()
    .resize(8, 8, { fit: 'fill' })
    .grayscale()
    .raw()
    .toBuffer();
  const mean = gray.reduce((s, v) => s + v, 0) / gray.length;
  const centered = [...gray].map((v) => v - mean);
  const norm = Math.sqrt(centered.reduce((s, v) => s + v * v, 0)) || 1;
  const luminance = centered.map((v) => v / norm);

  const edges: number[] = [];
  for (let y = 0; y < 7; y++) {
    for (let x = 0; x < 7; x++) {
      const idx = y * 8 + x;
      const dx = Math.abs(gray[idx + 1]! - gray[idx]!);
      const dy = Math.abs(gray[idx + 8]! - gray[idx]!);
      edges.push((dx + dy) / 510);
    }
  }

  return { colorHist, luminance, edges };
}

function cosineSim(a: number[], b: number[]): number {
  let dot = 0;
  let na = 0;
  let nb = 0;
  for (let i = 0; i < a.length; i++) {
    dot += a[i]! * b[i]!;
    na += a[i]! * a[i]!;
    nb += b[i]! * b[i]!;
  }
  if (na === 0 || nb === 0) return 0;
  return dot / (Math.sqrt(na) * Math.sqrt(nb));
}

function combinedSimilarity(a: Descriptor, b: Descriptor): number {
  let colorSim = 0;
  for (let i = 0; i < a.colorHist.length; i++) {
    colorSim += Math.min(a.colorHist[i]!, b.colorHist[i]!);
  }
  const lumSim = (cosineSim(a.luminance, b.luminance) + 1) / 2;
  const edgeSim = Math.max(0, cosineSim(a.edges, b.edges));
  const score = 0.45 * colorSim + 0.35 * lumSim + 0.2 * edgeSim;
  return Math.max(0, Math.min(1, Math.round(score * 1000) / 1000));
}

@Controller('smart')
export class SmartController {
  constructor(private readonly db: Database) {}

  @Post('voice-parse')
  @HttpCode(200)
  async voiceParse(@Body() input: VoiceInput) {
    const cleaned = normalizeDigits(clean(input.text))
      .replace(/^(add|give|bill|put)\s+/i, '')
      .replace(/\s+(add karo|karo|jodo|dalo|उमेरो|ઉમેરો|જોડો|આપો|आपो)\s*$/iu, '')
      .trim();

    // Split multi-item commands across English, Hindi & Gujarati conjunctions
    const clauses = cleaned
      .split(/\s*(?:,|\band\b|\baur\b|\bane\b|\bthen\b|\bplus\b|और|અને)\s*/iu)
      .map((s) => s.trim())
      .filter(Boolean);

    const results = [];
    for (const rawClause of clauses) {
      const clause = rawClause
        .replace(/\s+(add karo|add કરો|karo|ઉમેરો|उमेरो|जोड़ो|જોડો)\s*$/iu, '')
        .trim();
      if (!clause) continue;

      const tokens = clause.split(/\s+/);
      let quantity = 1;
      let unitHint: string | null = null;
      const nameTokens: string[] = [];

      for (const tok of tokens) {
        const lower = tok.toLowerCase();
        if (['of', 'ke', 'ka', 'ki', 'ના', 'નું', 'ની', 'add', 'karo', 'કરો'].includes(lower)) {
          continue;
        }
        const maybeQty = parseQty(tok);
        if (maybeQty !== null && quantity === 1 && !nameTokens.includes(tok)) {
          // Only take first numeric token as quantity
          if (results.length >= 0) {
            quantity = maybeQty;
            continue;
          }
        }
        const maybeUnit = UNIT_SYNONYMS[lower] ?? UNIT_SYNONYMS[lower.replace(/s$/i, '')];
        if (maybeUnit && !unitHint) {
          unitHint = maybeUnit;
          continue;
        }
        nameTokens.push(tok);
      }

      const rawName = (nameTokens.join(' ') || clause).trim().toLowerCase();
      const candidates = await this.db.$queryRaw<
        {
          id: string;
          name: string;
          sku: string;
          brand: string | null;
          baseUnit: string;
          stock: number;
          sellingPaise: number;
          wholesalePaise: number;
          version: number;
          score: number;
        }[]
      >`
        SELECT p.id, p.name, p.sku, p.brand, p."baseUnit", p.stock::float8 AS stock,
          p."sellingPaise", p."wholesalePaise", p.version,
          MAX(similarity(a.key, ${rawName}))::float AS score
        FROM products p
        JOIN product_aliases a ON p.id = a."productId"
        WHERE p.active
        GROUP BY p.id
        HAVING MAX(similarity(a.key, ${rawName})) >= 0.18
           OR LOWER(p.name) LIKE ${'%' + rawName + '%'}
           OR EXISTS (SELECT 1 FROM product_aliases x WHERE x."productId" = p.id AND x.key LIKE ${'%' + rawName + '%'})
        ORDER BY score DESC, p.name
        LIMIT 5`;

      const withPacks = await Promise.all(
        candidates.map(async (c) => {
          const packs = await this.db.productPack.findMany({
            where: { productId: c.id },
            select: { unit: true, factor: true },
          });
          const matchedUnit =
            (unitHint &&
              [c.baseUnit, ...packs.map((p) => p.unit)].find(
                (u) =>
                  u.toLowerCase().replace(/s$/i, '') === unitHint ||
                  UNIT_SYNONYMS[u.toLowerCase()] === unitHint,
              )) ||
            c.baseUnit;
          return { ...c, matchedUnit, packs: numericPacks(packs) };
        }),
      );

      results.push({
        clause: rawClause,
        quantity,
        unitHint,
        query: rawName,
        confident: withPacks.length === 1 && withPacks[0]!.score >= 0.5,
        matches: withPacks,
      });
    }

    return {
      text: input.text,
      language: input.language ?? 'auto',
      items: results,
      requiresConfirmation: true,
    };
  }

  @Post('match-image')
  @HttpCode(200)
  async matchImage(@Body() input: ImageMatchInput) {
    let target: Descriptor;
    try {
      const raw = Buffer.from(input.image, 'base64');
      if (raw.length > 1048576) throw new Error();
      target = await extractDescriptor(raw);
    } catch {
      throw new BadRequestException('Provide a valid JPEG, PNG or WebP image under 1 MB.');
    }

    const photos = await this.db.productPhoto.findMany({
      where: { product: { active: true } },
      select: {
        id: true,
        productId: true,
        data: true,
        thumb: true,
        product: {
          select: {
            name: true,
            brand: true,
            sku: true,
            stock: true,
            baseUnit: true,
            sellingPaise: true,
            wholesalePaise: true,
            version: true,
            category: { select: { name: true, parent: { select: { name: true } } } },
          },
        },
      },
      take: 500,
    });

    const best = new Map<
      string,
      {
        productId: string;
        matchedPhotoId: string;
        name: string;
        brand: string | null;
        sku: string;
        categoryLabel: string;
        stock: number;
        baseUnit: string;
        sellingPaise: number;
        wholesalePaise: number;
        version: number;
        thumb: string;
        confidence: number;
      }
    >();

    for (const photo of photos) {
      let desc = descriptorCache.get(photo.id);
      if (!desc) {
        desc = await extractDescriptor(Buffer.from(photo.data));
        descriptorCache.set(photo.id, desc);
      }
      const score = combinedSimilarity(target, desc);
      const prev = best.get(photo.productId);
      if (!prev || score > prev.confidence) {
        const cat = photo.product.category;
        const categoryLabel = [cat?.parent?.name, cat?.name].filter(Boolean).join(' / ');
        best.set(photo.productId, {
          productId: photo.productId,
          matchedPhotoId: photo.id,
          name: photo.product.name,
          brand: photo.product.brand,
          sku: photo.product.sku,
          categoryLabel,
          stock: photo.product.stock.toNumber(),
          baseUnit: photo.product.baseUnit,
          sellingPaise: photo.product.sellingPaise,
          wholesalePaise: photo.product.wholesalePaise,
          version: photo.product.version,
          thumb: photo.thumb,
          confidence: score,
        });
      }
    }

    const threshold = 0.35;
    const matches = [...best.values()]
      .filter((m) => m.confidence >= threshold)
      .sort((a, b) => b.confidence - a.confidence)
      .slice(0, 6);

    return {
      identified: matches.length > 0,
      requiresConfirmation: true,
      method: 'color-hist+normalized-luminance+edge-gradient',
      matches,
    };
  }
}
