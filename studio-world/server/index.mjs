#!/usr/bin/env node
/**
 * Studio World game server stub — Phase 2+ (auth, apartments, presence).
 */
import { createServer } from 'node:http';

const PORT = Number(process.env.STUDIOWORLD_SERVER_PORT || 4100);
const apartments = new Map();

const server = createServer(async (req, res) => {
  const url = new URL(req.url || '/', `http://${req.headers.host}`);
  res.setHeader('access-control-allow-origin', '*');
  res.setHeader('access-control-allow-methods', 'GET, POST, OPTIONS');
  res.setHeader('access-control-allow-headers', 'content-type, authorization');
  if (req.method === 'OPTIONS') {
    res.writeHead(204);
    res.end();
    return;
  }

  if (url.pathname === '/health') {
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ ok: true, service: 'studio-world-server', phase: 2 }));
    return;
  }

  if (url.pathname === '/v1/apartment/demo' && req.method === 'GET') {
    const apt = apartments.get('demo') || {
      id: 'demo',
      doorMode: 'open',
      grid: { width: 10, height: 6 },
    };
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(JSON.stringify(apt));
    return;
  }

  if (url.pathname === '/v1/apartment/demo/door' && req.method === 'POST') {
    let body = '';
    for await (const chunk of req) body += chunk;
    let data;
    try {
      data = JSON.parse(body || '{}');
    } catch {
      res.writeHead(400);
      res.end(JSON.stringify({ error: 'Invalid JSON' }));
      return;
    }
    const apt = apartments.get('demo') || { id: 'demo', doorMode: 'open', grid: { width: 10, height: 6 } };
    if (typeof data.doorMode === 'string') apt.doorMode = data.doorMode;
    apartments.set('demo', apt);
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(JSON.stringify(apt));
    return;
  }

  res.writeHead(404, { 'content-type': 'application/json' });
  res.end(JSON.stringify({ error: 'Not found' }));
});

server.listen(PORT, () => {
  console.log(`Studio World server http://127.0.0.1:${PORT}`);
});
