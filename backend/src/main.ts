import 'reflect-metadata';
import { createApp } from './app.js';
import { Database } from './db.js';
import { ensureStockSchema } from './stock-schema.js';

async function start() {
  const app = await createApp();
  await ensureStockSchema(app.get(Database));
  const port = Number(process.env.PORT ?? '3000');
  const host = process.env.HOST ?? '127.0.0.1';
  await app.listen(port, host);
  console.log('Kamlesh Stores API ready at ' + (await app.getUrl()) + '/api/v1/health');
}
start().catch(() => {
  console.error('Startup failed. Check database, environment and port availability.');
  process.exitCode = 1;
});
