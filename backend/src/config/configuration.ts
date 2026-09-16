export default {
  port: parseInt(process.env.PORT ?? '3000', 10),
  databaseUrl: process.env.DATABASE_URL ?? '',
  redisUrl: process.env.REDIS_URL ?? 'redis://localhost:6379',
  jwtSecret: process.env.JWT_SECRET ?? 'dev_only_change_me',
  jwtExpiresIn: process.env.JWT_EXPIRES_IN ?? '7d',
  nodeEnv: process.env.NODE_ENV ?? 'development',
  paystackSecret: process.env.PAYSTACK_SECRET_KEY ?? '',
  monnifyWebhookSecret: process.env.MONNIFY_WEBHOOK_SECRET ?? '',
};
