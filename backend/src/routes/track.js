import { Router } from 'express';
import { loadShared } from '../lib/shareLinks.js';

const router = Router();

router.get('/:token', async (req, res) => {
  res.set('Cache-Control', 'no-store');
  res.json({ tracking: await loadShared(req.params.token) });
});

export default router;
