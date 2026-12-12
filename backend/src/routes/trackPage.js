import fs from 'node:fs';
import { Router } from 'express';

const router = Router();
const page = fs.readFileSync(new URL('../pages/track.html', import.meta.url), 'utf8');

router.get('/:token', (req, res) => {
  res.set('Content-Type', 'text/html; charset=utf-8');
  res.set('Cache-Control', 'no-store');
  res.set('Referrer-Policy', 'no-referrer');
  res.set('X-Robots-Tag', 'noindex');
  res.send(page);
});

export default router;
