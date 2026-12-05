import { spawn } from 'node:child_process';
import readline from 'node:readline';

const [godotMcpEntry, ...forwardArgs] = process.argv.slice(2);
if (!godotMcpEntry) {
  process.stderr.write('Usage: node mcp-shim.mjs <godot-mcp-entry.js> [args...]\n');
  process.exit(1);
}

const safeToOriginal = new Map();

function toSafeToolName(name) {
  const safe = name.replace(/\./g, '_');
  safeToOriginal.set(safe, name);
  return safe;
}

/**
 * Normalize Zod v4 / JSON Schema 2020-12 tool schemas for clients that reject
 * `$schema`, `const`, `propertyNames`, `additionalProperties`, or `oneOf`.
 */
function normalizeSchema(node) {
  if (!node || typeof node !== 'object') return node;
  if (Array.isArray(node)) return node.map(normalizeSchema);

  if (Array.isArray(node.oneOf)) {
    const mergedProps = {};
    for (const variant of node.oneOf) {
      const normalized = normalizeSchema(variant);
      if (normalized?.properties && typeof normalized.properties === 'object') {
        Object.assign(mergedProps, normalized.properties);
      }
    }
    const rest = {};
    for (const [k, v] of Object.entries(node)) {
      if (k === 'oneOf' || k === '$schema' || k === 'propertyNames' || k === 'additionalProperties') continue;
      rest[k] = normalizeSchema(v);
    }
    return { type: 'object', ...rest, properties: mergedProps };
  }

  const out = {};
  for (const [key, value] of Object.entries(node)) {
    if (key === '$schema' || key === 'propertyNames' || key === 'additionalProperties') continue;
    if (key === 'const') {
      if (!('enum' in node)) out.enum = [value];
      continue;
    }
    out[key] = normalizeSchema(value);
  }
  return out;
}

const child = spawn(process.execPath, [godotMcpEntry, ...forwardArgs], {
  stdio: ['pipe', 'pipe', 'pipe'],
  windowsHide: true,
});

child.stderr.pipe(process.stderr);

const stdinRl = readline.createInterface({ input: process.stdin, crlfDelay: Infinity });
stdinRl.on('line', (line) => {
  if (!line.trim()) return;
  try {
    const msg = JSON.parse(line);
    if (msg?.method === 'tools/call' && msg?.params?.name) {
      const original = safeToOriginal.get(msg.params.name);
      if (original) {
        msg.params.name = original;
        child.stdin.write(JSON.stringify(msg) + '\n');
        return;
      }
    }
  } catch {
    // Forward unmodified if not JSON.
  }
  child.stdin.write(line + '\n');
});
stdinRl.on('close', () => child.stdin.end());

const stdoutRl = readline.createInterface({ input: child.stdout, crlfDelay: Infinity });
stdoutRl.on('line', (line) => {
  if (!line.trim()) return;
  try {
    const msg = JSON.parse(line);
    if (msg?.result && Array.isArray(msg.result.tools)) {
      msg.result.tools = msg.result.tools.map((tool) => ({
        ...tool,
        name: toSafeToolName(tool.name),
        inputSchema: normalizeSchema(tool.inputSchema),
      }));
      process.stdout.write(JSON.stringify(msg) + '\n');
      return;
    }
  } catch {
    // Forward non-JSON or unexpected lines unmodified.
  }
  process.stdout.write(line + '\n');
});

child.on('exit', (code, signal) => {
  if (signal) process.kill(process.pid, signal);
  process.exit(code ?? 0);
});

process.on('SIGTERM', () => child.kill('SIGTERM'));
process.on('SIGINT', () => child.kill('SIGINT'));
