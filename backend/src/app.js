import express from 'express';
import cors from 'cors';
import config from './config.js';
import { AppError, toAppError } from './errors.js';
import healthRouter from './routes/health.js';
import authRouter from './routes/auth.js';
import meRouter from './routes/me.js';
import policiesRouter from './routes/policies.js';
import catalogRouter from './routes/catalog.js';
import adminRouter from './routes/admin/index.js';
import driverRouter from './routes/driver.js';
import filesRouter from './routes/files.js';
import shipmentsRouter from './routes/shipments.js';
import shipmentGroupsRouter from './routes/shipmentGroups.js';
import walletRouter from './routes/wallet.js';
import aiRouter from './routes/ai.js';
import { notificationsRouter, devicesRouter } from './routes/notifications.js';
import ticketsRouter from './routes/tickets.js';
import disputesRouter from './routes/disputes.js';
import trackRouter from './routes/track.js';
import trackPageRouter from './routes/trackPage.js';

const app = express();

app.disable('x-powered-by');
if (config.trustProxy) {
  app.set('trust proxy', 1);
}
app.use(cors({ origin: config.corsOrigins }));
app.use(express.json({ limit: '1mb' }));

app.use('/api/health', healthRouter);
app.use('/api/auth', authRouter);
app.use('/api/me/wallet', walletRouter);
app.use('/api/me/notifications', notificationsRouter);
app.use('/api/me/devices', devicesRouter);
app.use('/api/me/tickets', ticketsRouter);
app.use('/api/me/disputes', disputesRouter);
app.use('/api/me', meRouter);
app.use('/api/policies', policiesRouter);
app.use('/api/catalog', catalogRouter);
app.use('/api/admin', adminRouter);
app.use('/api/driver', driverRouter);
app.use('/api/files', filesRouter);
app.use('/api/shipments', shipmentsRouter);
app.use('/api/shipment-groups', shipmentGroupsRouter);
app.use('/api/ai', aiRouter);
app.use('/api/track', trackRouter);
app.use('/t', trackPageRouter);

app.use((req, res, next) => {
  next(new AppError(404, 'NOT_FOUND', 'Route not found'));
});

app.use((err, req, res, next) => {
  const error = toAppError(err);
  if (error.status >= 500) {
    console.error(err);
  }

  const body = { error: { code: error.code, message: error.message, ...error.extra } };
  if (config.env !== 'production' && error.detail) {
    body.error.detail = error.detail;
  }
  res.status(error.status).json(body);
});

export default app;
