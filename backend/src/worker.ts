import 'reflect-metadata';
import * as dotenv from 'dotenv';
dotenv.config();
// Standalone worker entry (BullMQ repeatables also run in-process; use this for scaled workers).
// eslint-disable-next-line no-console
console.log('shortlefy worker: jobs run in-process via JobsModule; scale with start:worker when needed.');
