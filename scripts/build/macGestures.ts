import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync } from 'node:fs';
import path from 'node:path';
import { DIST_DESKTOP, ROOT } from '../lib/paths.ts';

const source = path.join(ROOT, 'packaging/mac/Gestures/Gestures.m');
export const MAC_GESTURES_DIR = path.join(DIST_DESKTOP, 'native', 'darwin');

/** Builds SwipeActions' scroll phase addon on macOS; elsewhere, or without Xcode tools outside CI, skips it. */
export function buildMacGestures(): void {
  if (process.platform !== 'darwin') return;
  mkdirSync(MAC_GESTURES_DIR, { recursive: true });
  // The scripts run under Node, whose install ships the Node-API headers.
  const headers = path.resolve(path.dirname(process.execPath), '..', 'include', 'node');
  const skip = (why: string) => {
    if (process.env.CI) throw new Error(`[build:desktop] ${why}`);
    console.warn(`[build:desktop] ${why}, skipping the macOS gesture addon`);
  };
  if (!existsSync(path.join(headers, 'node_api.h'))) return skip(`no Node-API headers in ${headers}`);
  try {
    execFileSync(
      'xcrun',
      [
        'clang',
        '-bundle',
        '-undefined',
        'dynamic_lookup',
        '-fobjc-arc',
        '-O2',
        '-Wall',
        '-arch',
        'arm64',
        '-arch',
        'x86_64',
        '-mmacosx-version-min=11.0',
        '-DNAPI_VERSION=8',
        '-I',
        headers,
        '-framework',
        'AppKit',
        '-o',
        path.join(MAC_GESTURES_DIR, 'gestures.node'),
        source,
      ],
      { stdio: ['ignore', 'inherit', 'inherit'] },
    );
  } catch (error) {
    return skip(`could not compile the gesture addon (${String(error)})`);
  }
  console.log('[build:desktop] native/darwin/gestures.node');
}
