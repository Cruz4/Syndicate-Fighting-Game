#!/usr/bin/env node
/**
 * Game Bridge v1 — ws://127.0.0.1:39200/bridge
 * Phase 3: simulated master meter until WASAPI tap ships in Studio 4000.
 */
import { createServer } from 'node:http';
import { WebSocketServer } from 'ws';
import { spawn } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const PORT = Number(process.env.STUDIOWORLD_BRIDGE_PORT || 39200);
const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const DEFAULT_EXE = join(
  process.env.LOCALAPPDATA || '',
  'Programs',
  'Studio 4000',
  'Studio 4000.exe',
);

function resolveStudioExe() {
  if (process.env.STUDIO4000_EXE) return process.env.STUDIO4000_EXE;
  const hintFile = join(ROOT, 'tools', 'studio4000_path.txt');
  if (existsSync(hintFile)) {
    const line = readFileSync(hintFile, 'utf8').split(/\r?\n/).find((l) => l.trim() && !l.trim().startsWith('#'));
    if (line && existsSync(line.trim())) return line.trim();
  }
  return DEFAULT_EXE;
}

/** @type {Set<import('ws').WebSocket>} */
const clients = new Set();
let simPlaying = process.env.STUDIOWORLD_SIM_AUDIO === '1';
let simRecording = false;
let simPhase = 0;

function launchStudio4000(raise) {
  const exe = resolveStudioExe();
  if (process.platform !== 'win32') {
    return { ok: false, error: 'Studio 4000 launch is supported on Windows hosts only.' };
  }
  if (!existsSync(exe)) {
    return { ok: false, error: `Studio 4000 not found at ${exe}` };
  }
  spawn(exe, [], { detached: true, stdio: 'ignore' }).unref();
  simPlaying = true;
  return { ok: true, message: raise ? 'Launched Studio 4000' : 'Launched Studio 4000' };
}

function broadcastMeter() {
  simPhase += 0.14;
  const rms = simPlaying ? 0.15 + Math.abs(Math.sin(simPhase)) * 0.35 + Math.abs(Math.sin(simPhase * 2.3)) * 0.08 : 0;
  const payload = JSON.stringify({
    event: 'meter',
    playing: simPlaying,
    recording: simRecording,
    rms: Number(rms.toFixed(3)),
  });
  for (const ws of clients) {
    if (ws.readyState === ws.OPEN) ws.send(payload);
  }
}

setInterval(broadcastMeter, 200);

const httpServer = createServer((_req, res) => {
  res.writeHead(200, { 'content-type': 'text/plain' });
  res.end('Studio World Game Bridge. WebSocket /bridge\n');
});

const wss = new WebSocketServer({ server: httpServer, path: '/bridge' });

wss.on('connection', (ws) => {
  clients.add(ws);
  ws.send(JSON.stringify({ event: 'status', playing: simPlaying, recording: simRecording, rms: 0, bridge: '0.2.0' }));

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
      ws.send(JSON.stringify({ event: 'status', playing: simPlaying, recording: simRecording, rms: 0, ...result }));
      return;
    }
    if (op === 'set_sim_playback') {
      simPlaying = msg.playing === true;
      simRecording = msg.recording === true;
      ws.send(JSON.stringify({ event: 'status', playing: simPlaying, recording: simRecording }));
      return;
    }
    if (op === 'get_status') {
      ws.send(JSON.stringify({ event: 'status', playing: simPlaying, recording: simRecording, rms: 0 }));
      return;
    }
    ws.send(JSON.stringify({ event: 'error', message: `Unknown op: ${op}` }));
  });

  ws.on('close', () => clients.delete(ws));
});

httpServer.listen(PORT, '127.0.0.1', () => {
  console.log(`Studio World Bridge listening on ws://127.0.0.1:${PORT}/bridge`);
  if (process.env.STUDIOWORLD_SIM_AUDIO === '1') {
    console.log('Simulated DAW meter enabled (STUDIOWORLD_SIM_AUDIO=1)');
  }
});
