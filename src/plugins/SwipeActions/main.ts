import { existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import type { SlickMainPlugin } from '$slick';
import { id } from './meta.ts';

type Gestures = {
  watch(listener: (phase: string, momentum: string) => void): void;
  unwatch(): void;
  haptic(): void;
};

let gestures: Gestures | undefined;

function load(): Gestures | undefined {
  const file = [
    // Packaged: Slick's own Resources (process.resourcesPath is Slack's by now).
    path.join(path.dirname(process.execPath), '..', 'Resources', 'native', 'darwin', 'gestures.node'),
    // Dev: next to main.js.
    path.join(path.dirname(fileURLToPath(import.meta.url)), 'native', 'darwin', 'gestures.node'),
  ].find((candidate) => existsSync(candidate));
  if (!file) return undefined;
  const module = { exports: {} as Gestures };
  process.dlopen(module, file);
  return module.exports;
}

export default {
  id,
  capabilities: [],
  ready(ctx) {
    if (process.platform !== 'darwin') return;
    try {
      gestures = load();
    } catch (error) {
      ctx.log('could not load the gesture addon', error);
    }
    if (!gestures) return;
    const loaded = gestures;
    loaded.watch((phase, momentum) => ctx.emit('phase', { phase, momentum }));
    return () => {
      loaded.unwatch();
      gestures = undefined;
    };
  },
  rpc: {
    available: () => Boolean(gestures),
    haptic() {
      gestures?.haptic();
    },
  },
} satisfies SlickMainPlugin;
