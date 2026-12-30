import 'reflect-metadata';
import { createApp } from './app.js';
import { config } from './config.js';
import { Db } from './infra.js';

const { app } = await createApp();
const applied = await app.get(Db).migrate();
if (applied.length) console.log('Đã chạy migration:', applied.join(', '));
if (config.workerMode === 'worker') {
  await app.init();
  console.log('Worker xử lý video đang chạy');
} else {
  await app.listen(config.port, config.host);
  console.log(`API: ${config.publicBaseUrl} · tài liệu: ${config.publicBaseUrl}/docs`);
}
