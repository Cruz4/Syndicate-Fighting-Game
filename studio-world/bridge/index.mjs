#!/usr/bin/env node
/**
 * Game Bridge v1 — ws://127.0.0.1:39200/bridge
 * See ../contracts/game-bridge-protocol.md
 */
import { createServer } from 'node:http';
import { WebSocketServer } from 'ws';
import { spawn } from 'node:child_process';
import { existsSync } from 'node:fs';
import { join } from 'node:path';

const PORT = Number(process.env.STUDIOWORLD_BRIDGE_PORT || 39200);
const DEFAULT_EXE = join(
  process.env.LOCALAPPDATA || '',
  'Programs',
  'Studio 4000',
  'Studio 4000.exe',
);

function launchStudio4000(raise) {
  const exe = process.env.STUDIO4000_EXE || DEFAULT_EXE;
  if (process.platform !== 'win32') {
    return { ok: false, error: 'Studio 4000 launch is supported on Windows hosts only.' };
  }
  if (!existsSync(exe)) {
    return { ok: false, error: `Studio 4000 not found at ${exe}` };
  }
  spawn(exe, [], { detached: true, stdio: 'ignore' }).unref();
  return { ok: true, message: raise ? 'Launched Studio 4000' : 'Launched Studio 4000' };
}

const httpServer = createServer((_req, res) => {
  res.writeHead(200, { 'content-type': 'text/plain' });
  res.end('Studio World Game Bridge. WebSocket /bridge\n');
});

const wss = new WebSocketServer({ server: httpServer, path: '/bridge' });

wss.on('connection', (ws) => {
  ws.send(JSON.stringify({ event: 'status', recording: false, playing: false, bridge: '0.1.0' }));

  ws.on('message', (raw) => {
    let msg;
    try {
      msg = JSON.parse(raw.toString());
    } catch {
      return;
    }
    const op = msg.op;
    if (op === 'ping') {
      ws.send(JSON.stringify({ event: 'pong' }));
      return;
    }
    if (op === 'focus_studio4000') {
      const result = launchStudio4000(msg.raise !== false);
      ws.send(JSON.stringify({ event: 'status', ...result }));
      return;
    }
    if (op === 'get_status') {
      ws.send(JSON.stringify({ event: 'status', recording: false, playing: false }));
      return;
    }
    ws.send(JSON.stringify({ event: 'error', message: `Unknown op: ${op}` }));
  });
});

httpServer.listen(PORT, '127.0.0.1', () => {
  console.log(`Studio World Bridge listening on ws://127.0.0.1:${PORT}/bridge`);
});
