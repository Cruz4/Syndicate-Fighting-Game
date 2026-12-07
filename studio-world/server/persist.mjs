import { readFileSync, writeFileSync, mkdirSync, existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const DATA_DIR = join(dirname(fileURLToPath(import.meta.url)), 'data');
const FILE = join(DATA_DIR, 'state.json');

/** @typedef {{ wallets: Record<string, number>, apartments: Record<string, unknown>, labels: unknown[] }} State */

function empty() {
  return { wallets: {}, apartments: {}, labels: [] };
}

export function loadState() {
  try {
    if (!existsSync(FILE)) return empty();
    return { ...empty(), ...JSON.parse(readFileSync(FILE, 'utf8')) };
  } catch {
    return empty();
  }
}

export function saveState(state) {
  mkdirSync(DATA_DIR, { recursive: true });
  writeFileSync(FILE, JSON.stringify(state, null, 2));
}

export function getCoins(state, userKey) {
  return state.wallets[userKey] ?? 500;
}

export function spend(state, userKey, amount) {
  const cur = getCoins(state, userKey);
  if (cur < amount) return false;
  state.wallets[userKey] = cur - amount;
  return true;
}
