/** @typedef {{ id: string, name: string, role: 'owner' | 'visitor', x: number, y: number, admitted: boolean, ws: import('ws').WebSocket }} Peer */

const WALKIN_DOORS = new Set(['open', 'party']);

export class Room {
  /** @param {string} id */
  constructor(id) {
    this.id = id;
    this.doorMode = 'open';
    this.ownerId = null;
    this.studioAudio = { playing: false, rms: 0, recording: false };
    /** @type {Map<string, Peer>} */
    this.peers = new Map();
    /** @type {Map<string, { fromId: string, fromName: string, at: number }>} */
    this.pendingKnocks = new Map();
  }

  /** @returns {Peer | null} */
  peerByWs(ws) {
    for (const p of this.peers.values()) {
      if (p.ws === ws) return p;
    }
    return null;
  }

  snapshot() {
    return {
      id: this.id,
      doorMode: this.doorMode,
      ownerId: this.ownerId,
      studioAudio: this.studioAudio,
      peers: [...this.peers.values()].map(publicPeer),
    };
  }

  /** @param {Peer} peer */
  addPeer(peer) {
    if (this.ownerId == null && peer.role === 'owner') {
      this.ownerId = peer.id;
    }
    if (this.ownerId == null) {
      this.ownerId = peer.id;
      peer.role = 'owner';
    }
    if (peer.role === 'visitor' && peer.id !== this.ownerId) {
      peer.admitted = WALKIN_DOORS.has(this.doorMode);
    } else {
      peer.role = peer.id === this.ownerId ? 'owner' : peer.role;
      if (peer.id === this.ownerId) peer.admitted = true;
    }
    this.peers.set(peer.id, peer);
  }

  removePeer(id) {
    this.peers.delete(id);
    for (const [k, v] of this.pendingKnocks) {
      if (v.fromId === id) this.pendingKnocks.delete(k);
    }
    if (this.ownerId === id) {
      this.ownerId = null;
      for (const p of this.peers.values()) {
        this.ownerId = p.id;
        p.role = 'owner';
        p.admitted = true;
        break;
      }
    }
  }
}

export function publicPeer(p) {
  return {
    id: p.id,
    name: p.name,
    role: p.role,
    x: p.x,
    y: p.y,
    admitted: p.admitted,
  };
}

export function canEnterWithoutKnock(doorMode) {
  return WALKIN_DOORS.has(doorMode);
}
