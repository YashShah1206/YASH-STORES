import { execFileSync } from 'node:child_process';
import { readdirSync } from 'node:fs';
import { resolve } from 'node:path';
import type { Database } from './db.js';

async function ready(db: Database) {
  const [row] = await db.$queryRaw<{ columns: number }[]>`
    SELECT count(*)::int AS columns FROM information_schema.columns
    WHERE table_schema = current_schema() AND numeric_scale = 3 AND
      (table_name, column_name) IN (('products','stock'), ('products','minStock'),
        ('product_packs','factor'), ('stock_movements','delta'))`;
  return row?.columns === 4;
}

export async function ensureStockSchema(db: Database) {
  if (await ready(db)) return;
  // Render may start the API without a separate migration step. Only this
  // release's migration may run here, never unrelated migrations or bootstrap.
  if (process.env.RENDER === 'true') {
    const applied = await db.$queryRaw<{ migration_name: string }[]>`
      SELECT migration_name FROM "_prisma_migrations"
      WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL`;
    const done = new Set(applied.map((row) => row.migration_name));
    const pending = readdirSync('prisma/migrations', { withFileTypes: true })
      .filter((entry) => entry.isDirectory() && !done.has(entry.name));
    if (pending.length === 1 && pending[0]?.name === '202701020001_fractional_pack_stock') {
      execFileSync(process.execPath, [resolve('node_modules/prisma/build/index.js'), 'migrate', 'deploy'], {
        stdio: 'inherit',
      });
      if (await ready(db)) return;
    }
  }
  throw new Error('Apply the fractional pack stock migration before starting the API.');
}
