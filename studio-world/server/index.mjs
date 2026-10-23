#!/usr/bin/env node
/**
 * Studio World game server — HTTP + WebSocket (MVP complete on branch).
 */
import { createServer } from 'node:http';
import { randomUUID } from 'node:crypto';
import { WebSocketServer } from 'ws';
import { Room, publicPeer, canEnterWithoutKnock } from './room.mjs';
import { loadState, saveState, getCoins, spend } from './persist.mjs';
import { SHOP, findSku } from './catalog.mjs';

const PORT = Number(process.env.STUDIOWORLD_SERVER_PORT || 4100);
/** @type {Map<string, Room>} */
const rooms = new Map();
let state = loadState();

/** Pre-created building units */
for (const id of ['demo', 'unit-2', 'unit-3', 'unit-4']) {
  getRoom(id);
}

function getRoom(id) {
  const key = id || 'demo';
  if (!rooms.has(key)) rooms.set(key, new Room(key));
  return rooms.get(key);
}

function send(ws, msg) {
  if (ws.readyState === ws.OPEN) ws.send(JSON.stringify(msg));
}

function broadcast(room, msg, exceptId = null) {
  for (const p of room.peers.values()) {
    if (exceptId && p.id === exceptId) continue;
    send(p.ws, msg);
  }
}

async function readBody(req) {
  let body = '';
  for await (const chunk of req) body += chunk;
  try {
    return JSON.parse(body || '{}');
  } catch {
    return null;
  }
}

function buildingStatus() {
  return ['demo', 'unit-2', 'unit-3', 'unit-4'].map((id) => {
    const r = getRoom(id);
    return {
      id,
      doorMode: r.doorMode,
      peers: r.peers.size,
      studioAudio: r.studioAudio,
      ownerOnline: r.ownerId != null,
    };
  });
}

const httpServer = createServer(async (req, res) => {
  const url = new URL(req.url || '/', `http://${req.headers.host}`);
  res.setHeader('access-control-allow-origin', '*');
  res.setHeader('access-control-allow-methods', 'GET, POST, OPTIONS');
  res.setHeader('access-control-allow-headers', 'content-type, authorization');
  if (req.method === 'OPTIONS') {
    res.writeHead(204);
    res.end();
    return;
  }

  const json = (code, obj) => {
    res.writeHead(code, { 'content-type': 'application/json' });
    res.end(JSON.stringify(obj));
  };

  if (url.pathname === '/health') {
    return json(200, {
      ok: true,
      service: 'studio-world-server',
      mvp: '1.0',
      rooms: rooms.size,
      peers: [...rooms.values()].reduce((n, r) => n + r.peers.size, 0),
    });
  }

  if (url.pathname === '/v1/building/status' && req.method === 'GET') {
    return json(200, { units: buildingStatus() });
  }

  if (url.pathname === '/v1/shop/catalog' && req.method === 'GET') {
    return json(200, { items: SHOP });
  }

  if (url.pathname === '/v1/wallet' && req.method === 'GET') {
    const key = url.searchParams.get('user') || 'guest';
    return json(200, { coins: getCoins(state, key) });
  }

  if (url.pathname === '/v1/shop/buy' && req.method === 'POST') {
    const data = await readBody(req);
    if (!data) return json(400, { error: 'Invalid JSON' });
    const userKey = String(data.userKey || data.name || 'guest').slice(0, 32);
    const item = findSku(String(data.sku || ''));
    if (!item) return json(404, { error: 'Unknown SKU' });
    if (item.price > 0 && !spend(state, userKey, item.price)) {
      return json(402, { error: 'Not enough coins' });
    }
    saveState(state);
    return json(200, { ok: true, coins: getCoins(state, userKey), item });
  }

  if (url.pathname === '/v1/label/create' && req.method === 'POST') {
    const data = await readBody(req);
    if (!data) return json(400, { error: 'Invalid JSON' });
    const label = {
      id: randomUUID(),
      name: String(data.name || 'Label').slice(0, 40),
      founder: String(data.founder || 'Unknown').slice(0, 24),
      createdAt: new Date().toISOString(),
    };
    state.labels.push(label);
    saveState(state);
    return json(200, { label });
  }

  if (url.pathname === '/v1/labels' && req.method === 'GET') {
    return json(200, { labels: state.labels });
  }

  /** Stub — real Firebase custom token minting belongs in AKAsheet repo (see docs/UPSTREAM-PATCHES.md) */
  if (url.pathname === '/v1/auth/akasheet-link-stub' && req.method === 'POST') {
    const data = await readBody(req);
    return json(501, {
      error: 'Configure Firebase Admin in production',
      hint: 'Implement in BAR repo; game passes displayName',
      displayName: String(data?.displayName || ''),
      embedUrl: 'https://akasheet.com/?ref=studioworld&embed=game',
    });
  }

  const aptMatch = url.pathname.match(/^\/v1\/apartment\/([^/]+)$/);
  if (aptMatch && req.method === 'GET') {
    return json(200, getRoom(aptMatch[1]).snapshot());
  }

  return json(404, { error: 'Not found' });
});

const wss = new WebSocketServer({ server: httpServer, path: '/ws' });

wss.on('connection', (ws) => {
  /** @type {import('./room.mjs').Peer | null} */
  let me = null;
  /** @type {Room | null} */
  let room = null;

  ws.on('message', (raw) => {
    let msg;
    try {
      msg = JSON.parse(raw.toString());
    } catch {
      return;
    }

    if (!me) {
      if (msg.type !== 'join') return;
      const roomId = String(msg.roomId || 'demo').slice(0, 32);
      const name = String(msg.name || 'Guest').trim().slice(0, 24) || 'Guest';
      const wantOwner = msg.asOwner === true;
      room = getRoom(roomId);

      const id = randomUUID();
      const isFirst = room.peers.size === 0;
      const roleFinal = wantOwner || isFirst ? 'owner' : 'visitor';
      const spawn = roleFinal === 'owner' ? { x: 4, y: 4 } : { x: 8, y: 3 };

      me = {
        id,
        name,
        role: roleFinal,
        x: spawn.x,
        y: spawn.y,
        admitted: roleFinal === 'owner',
        ws,
        userKey: name.toLowerCase().replace(/\W+/g, '').slice(0, 32) || 'guest',
      };
      room.addPeer(me);

      if (me.role === 'visitor' && canEnterWithoutKnock(room.doorMode)) {
        me.admitted = true;
      }

      send(ws, {
        type: 'welcome',
        you: { ...publicPeer(me), userKey: me.userKey, coins: getCoins(state, me.userKey) },
        room: {
          id: room.id,
          doorMode: room.doorMode,
          ownerId: room.ownerId,
          studioAudio: room.studioAudio,
        },
        peers: [...room.peers.values()].map(publicPeer),
        building: buildingStatus(),
      });
      broadcast(room, { type: 'peer_join', peer: publicPeer(me) }, me.id);
      return;
    }

    if (!room) return;

    switch (msg.type) {
      case 'move': {
        if (!me.admitted && me.role === 'visitor') break;
        const x = clampInt(msg.x, 0, 32);
        const y = clampInt(msg.y, 0, 32);
        if (x == null || y == null) break;
        me.x = x;
        me.y = y;
        broadcast(room, { type: 'peer_move', id: me.id, x, y });
        break;
      }
      case 'chat': {
        const text = String(msg.text || '').trim().slice(0, 280);
        if (!text) break;
        if (!me.admitted && me.role === 'visitor') {
          send(ws, { type: 'error', message: 'Knock or wait to be let in before chatting.' });
          break;
        }
        broadcast(room, { type: 'chat', from: { id: me.id, name: me.name }, text, at: Date.now() });
        break;
      }
      case 'door': {
        if (me.id !== room.ownerId) {
          send(ws, { type: 'error', message: 'Only the room owner can change the door.' });
          break;
        }
        const mode = String(msg.mode || '').slice(0, 16);
        if (!['away', 'open', 'recording', 'party', 'invite'].includes(mode)) break;
        room.doorMode = mode;
        if (canEnterWithoutKnock(mode)) {
          for (const p of room.peers.values()) {
            if (p.role === 'visitor') p.admitted = true;
          }
        }
        broadcast(room, { type: 'door', mode, ownerId: room.ownerId });
        break;
      }
      case 'knock':
        if (me.role !== 'visitor' || me.admitted) break;
        {
          const knockId = randomUUID();
          room.pendingKnocks.set(knockId, { fromId: me.id, fromName: me.name, at: Date.now() });
          const owner = room.peers.get(room.ownerId);
          const payload = { type: 'knock', knockId, from: { id: me.id, name: me.name }, at: Date.now() };
          if (owner) send(owner.ws, payload);
          else broadcast(room, payload);
          send(ws, { type: 'knock_sent', knockId });
        }
        break;
      case 'studio_audio':
        if (me.id !== room.ownerId) break;
        room.studioAudio = {
          playing: msg.playing === true,
          rms: clampFloat(msg.rms, 0, 1) ?? 0,
          recording: msg.recording === true,
        };
        broadcast(room, { type: 'studio_audio', ...room.studioAudio });
        break;
      case 'video_state':
        if (me.id !== room.ownerId) break;
        broadcast(room, {
          type: 'video_state',
          live: msg.live === true,
          hasScreen: msg.hasScreen === true,
        });
        break;
      case 'respond_knock':
        if (me.id !== room.ownerId) break;
        {
          const knockId = String(msg.knockId || '');
          const pending = room.pendingKnocks.get(knockId);
          if (!pending) break;
          room.pendingKnocks.delete(knockId);
          const visitor = room.peers.get(pending.fromId);
          if (!visitor) break;
          if (msg.accept === true) {
            visitor.admitted = true;
            visitor.x = 5;
            visitor.y = 4;
            send(visitor.ws, { type: 'admitted', x: visitor.x, y: visitor.y });
            broadcast(room, { type: 'peer_move', id: visitor.id, x: visitor.x, y: visitor.y });
            broadcast(room, { type: 'system', text: `${visitor.name} entered the studio.` });
          } else {
            send(visitor.ws, { type: 'denied' });
          }
        }
        break;
      case 'sit':
        broadcast(room, { type: 'emote', id: me.id, emote: 'sit' });
        break;
      default:
        break;
    }
  });

  ws.on('close', () => {
    if (!me || !room) return;
    room.removePeer(me.id);
    broadcast(room, { type: 'peer_leave', id: me.id });
    me = null;
  });
});

function clampInt(v, min, max) {
  const n = Number(v);
  if (!Number.isFinite(n)) return null;
  return Math.max(min, Math.min(max, Math.floor(n)));
}

function clampFloat(v, min, max) {
  const n = Number(v);
  if (!Number.isFinite(n)) return null;
  return Math.max(min, Math.min(max, n));
}

httpServer.listen(PORT, () => {
  console.log(`Studio World server http://127.0.0.1:${PORT}  ws://127.0.0.1:${PORT}/ws`);
});
