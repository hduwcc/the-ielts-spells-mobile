import { spawn, execSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const projectRoot = path.resolve(__dirname, '..');

const PORT = process.env.MOBILE_PORT || '3002';
const HOST = 'localhost';
const URL = `http://${HOST}:${PORT}`;

const FALLBACK_FLUTTER =
  'C:\\Users\\GOSU\\Desktop\\flutter_windows_3.47.9-stable\\flutter\\bin\\flutter.bat';

function resolveFlutterBin() {
  if (process.platform === 'win32') {
    try {
      const out = execSync('where.exe flutter', { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] })
        .split(/\r?\n/)
        .map((line) => line.trim())
        .find((line) => line.toLowerCase().endsWith('.bat') || line.toLowerCase().endsWith('.exe'));
      if (out) return out;
    } catch {
      // Fallback below
    }
    if (fs.existsSync(FALLBACK_FLUTTER)) {
      return FALLBACK_FLUTTER;
    }
  }
  return 'flutter';
}

function printBanner(statusText) {
  console.log('');
  console.log('  \x1b[35m▲ The IELTS Spells Mobile\x1b[0m \x1b[2m(Flutter Web Dev Server)\x1b[0m');
  console.log(`  \x1b[32m➜\x1b[0m  Local:        \x1b[36m${URL}\x1b[0m`);
  console.log(`  \x1b[32m➜\x1b[0m  Trạng thái:   ${statusText}`);
  console.log('  \x1b[32m➜\x1b[0m  Phím tắt:     \x1b[1mr\x1b[0m reload | \x1b[1mR\x1b[0m restart | \x1b[1mq\x1b[0m hoặc \x1b[1mCtrl+C\x1b[0m dừng server');
  console.log('');
}

const flutterBin = resolveFlutterBin();
console.log(`\x1b[36m[mobile-dev]\x1b[0m Đang khởi động server tại ${URL} ...`);

const flutterArgs = [
  'run',
  '-d',
  'web-server',
  `--web-port=${PORT}`,
  `--web-hostname=${HOST}`,
];

const child =
  process.platform === 'win32'
    ? spawn('cmd.exe', ['/c', flutterBin, ...flutterArgs], {
        cwd: projectRoot,
        stdio: ['pipe', 'pipe', 'pipe'],
      })
    : spawn(flutterBin, flutterArgs, {
        cwd: projectRoot,
        stdio: ['pipe', 'pipe', 'pipe'],
      });

let serverReadyPrinted = false;
let debugConnected = false;
let isShuttingDown = false;
let isRestarting = false;
let reloadTimer = null;

function handleFlutterOutput(chunk, isError = false) {
  const text = chunk.toString();
  if (isError) {
    process.stderr.write(text);
  } else {
    process.stdout.write(text);
  }

  if (
    !serverReadyPrinted &&
    (text.includes('Waiting for connection from debug service') ||
      text.includes('is being served at') ||
      text.includes('Flutter run key commands'))
  ) {
    serverReadyPrinted = true;
    printBanner('\x1b[32mĐã sẵn sàng! Mở trình duyệt truy cập link trên.\x1b[0m');
  }

  if (
    text.includes('Flutter run key commands') ||
    text.includes('To hot restart') ||
    text.includes('Debug service listening')
  ) {
    debugConnected = true;
  }

  if (
    text.includes('Restarted application') ||
    text.includes('Try again after fixing') ||
    text.includes('Hot restart failed')
  ) {
    isRestarting = false;
  }
}

child.stdout.on('data', (chunk) => handleFlutterOutput(chunk, false));
child.stderr.on('data', (chunk) => handleFlutterOutput(chunk, true));

// Auto-restart when source files change (giống Next.js / Vite HMR)
const watchDirs = ['lib', 'assets', 'web']
  .map((dir) => path.join(projectRoot, dir))
  .filter((dir) => fs.existsSync(dir));

const watchers = watchDirs.map((dir) =>
  fs.watch(dir, { recursive: true }, (_eventType, filename) => {
    if (!filename || isShuttingDown || !debugConnected || isRestarting) return;
    if (!/\.(dart|json|yaml)$/i.test(filename)) return;
    if (reloadTimer) clearTimeout(reloadTimer);
    reloadTimer = setTimeout(() => {
      if (!child.killed && child.stdin.writable && !isRestarting) {
        isRestarting = true;
        console.log(`\n\x1b[36m[mobile-dev]\x1b[0m Đã lưu ${filename} -> đang tự động cập nhật...`);
        child.stdin.write('R\n');
      }
    }, 900);
  })
);

if (process.stdin.isTTY) {
  process.stdin.setRawMode(false);
}
process.stdin.resume();
process.stdin.on('data', (data) => {
  const input = data.toString();
  if (input.trim().toLowerCase() === 'q') {
    shutdown();
    return;
  }
  if (!child.killed && child.stdin.writable) {
    child.stdin.write(data);
  }
});

function shutdown() {
  if (isShuttingDown) return;
  isShuttingDown = true;
  if (reloadTimer) clearTimeout(reloadTimer);
  for (const w of watchers) {
    try {
      w.close();
    } catch {
      // ignore
    }
  }

  console.log('\n\x1b[33m[mobile-dev]\x1b[0m Đang tắt Flutter Web Dev Server...');
  try {
    if (!child.killed && child.stdin.writable) {
      child.stdin.write('q\n');
    }
  } catch {
    // ignore
  }

  setTimeout(() => {
    if (process.platform === 'win32' && child.pid) {
      try {
        execSync(`taskkill /pid ${child.pid} /T /F`, { stdio: 'ignore' });
      } catch {
        // ignore
      }
    } else if (!child.killed) {
      child.kill('SIGTERM');
    }
    process.exit(0);
  }, 1200);
}

process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);

child.on('exit', (code) => {
  for (const w of watchers) {
    try {
      w.close();
    } catch {
      // ignore
    }
  }
  if (!isShuttingDown) {
    process.exit(code ?? 0);
  }
});
