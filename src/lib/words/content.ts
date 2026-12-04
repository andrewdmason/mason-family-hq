import "server-only";

import adult from "@/lib/words/content/adult.json";
import lower from "@/lib/words/content/lower.json";
import middle from "@/lib/words/content/middle.json";
import partsJson from "@/lib/words/content/parts.json";
import type { Item, Level, PartItem, WordItem } from "@/lib/words/types";

// The words and word parts, as written by scripts/words/build.mts (the kids')
// and scripts/words/build-adult.mts (the parents'). Read once per server and
// kept; they only change with a deploy.

const WORDS: Record<Level, WordItem[]> = {
  lower: (lower as unknown as WordItem[]).slice().sort((a, b) => a.rank - b.rank),
  middle: (middle as unknown as WordItem[]).slice().sort((a, b) => a.rank - b.rank),
  adult: (adult as unknown as WordItem[]).slice().sort((a, b) => a.rank - b.rank),
};
const KIDS_PARTS = (partsJson as unknown as PartItem[]).slice().sort((a, b) => a.rank - b.rank);
// The word parts ("un-", "-less") are the kids': the parents' words come without.
const PARTS: Record<Level, PartItem[]> = { lower: KIDS_PARTS, middle: KIDS_PARTS, adult: [] };

const INDEX: Record<Level, Map<string, Item>> = {
  lower: new Map<string, Item>([...WORDS.lower, ...PARTS.lower].map((it) => [it.id, it])),
  middle: new Map<string, Item>([...WORDS.middle, ...PARTS.middle].map((it) => [it.id, it])),
  adult: new Map<string, Item>([...WORDS.adult, ...PARTS.adult].map((it) => [it.id, it])),
};

export function wordsFor(level: Level): WordItem[] {
  return WORDS[level];
}

/** The kids' word parts, whichever level. */
export function allParts(): PartItem[] {
  return KIDS_PARTS;
}

/** The word parts that go with a level's words: none with the parents'. */
export function partsFor(level: Level): PartItem[] {
  return PARTS[level];
}

export function findItem(level: Level, id: string): Item | undefined {
  return INDEX[level].get(id);
}

export function titleOf(item: Item): string {
  return item.type === "word" ? item.word : item.part;
}
