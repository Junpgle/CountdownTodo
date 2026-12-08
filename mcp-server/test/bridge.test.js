import assert from 'node:assert/strict';
import http from 'node:http';
import path from 'node:path';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

import { Client } from '@modelcontextprotocol/client';
import { StdioClientTransport } from '@modelcontextprotocol/client/stdio';

const execFileAsync = promisify(execFile);
const projectDirectory = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  '..',
);

async function startMockAppServer(expectedToken) {
  const requests = [];
  const server = http.createServer(async (req, res) => {
    const auth = req.headers.authorization;
    if (auth !== `Bearer ${expectedToken}`) {
      res.writeHead(401, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ ok: false, error: 'Unauthorized' }));
      return;
    }

    if (req.method === 'GET' && req.url === '/health') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(
        JSON.stringify({
          ok: true,
          running: true,
          app: 'countdown-todo',
          readOnly: true,
          toolCount: 4,
        }),
      );
      return;
    }

    if (req.method === 'POST' && req.url === '/mcp') {
      const chunks = [];
      for await (const chunk of req) chunks.push(chunk);
      const raw = Buffer.concat(chunks).toString('utf8');
      const payload = JSON.parse(raw);
      requests.push(payload);

      if (!Object.hasOwn(payload, 'id')) {
        res.writeHead(202);
        res.end();
        return;
      }

      if (payload.method === 'initialize') {
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(
          JSON.stringify({
            jsonrpc: '2.0',
            id: payload.id,
            result: {
              protocolVersion: payload.params?.protocolVersion ?? '2025-03-26',
              capabilities: { tools: { listChanged: false } },
              serverInfo: { name: 'countdown-todo', version: '1.0.0' },
            },
          }),
        );
        return;
      }

      if (payload.method === 'tools/list') {
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(
          JSON.stringify({
            jsonrpc: '2.0',
            id: payload.id,
            result: {
              tools: [
                {
                  name: 'mcp_status',
                  description: 'status',
                  inputSchema: { type: 'object', properties: {} },
                },
                {
                  name: 'query_app_data',
                  description: 'query',
                  inputSchema: { type: 'object', properties: {} },
                },
              ],
            },
          }),
        );
        return;
      }

      if (payload.method === 'tools/call') {
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(
          JSON.stringify({
            jsonrpc: '2.0',
            id: payload.id,
            result: {
              content: [{ type: 'text', text: 'bridge-ok' }],
              structuredContent: { ok: true, mode: 'app-embedded' },
              isError: false,
            },
          }),
        );
        return;
      }

      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(
        JSON.stringify({
          jsonrpc: '2.0',
          id: payload.id,
          error: { code: -32601, message: 'Method not found' },
        }),
      );
      return;
    }

    res.writeHead(404);
    res.end();
  });

  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const address = server.address();
  return {
    url: `http://127.0.0.1:${address.port}/mcp`,
    requests,
    close: () => new Promise((resolve) => server.close(resolve)),
  };
}

test('bridge forwards MCP stdio calls to desktop HTTP server', async () => {
  const token = 'test-secret-token';
  const mock = await startMockAppServer(token);
  const cleanEnvironment = Object.fromEntries(
    Object.entries(process.env).filter(([, value]) => value != null),
  );
  const transport = new StdioClientTransport({
    command: process.execPath,
    args: [path.join(projectDirectory, 'src/index.js')],
    env: {
      ...cleanEnvironment,
      COUNTDOWN_TODO_MCP_URL: mock.url,
      COUNTDOWN_TODO_MCP_TOKEN: token,
    },
    stderr: 'pipe',
  });
  const client = new Client({ name: 'bridge-test-client', version: '1.0.0' });

  try {
    await client.connect(transport);
    const listed = await client.listTools();
    assert.equal(
      listed.tools.some((tool) => tool.name === 'query_app_data'),
      true,
    );

    const status = await client.callTool({
      name: 'mcp_status',
      arguments: {},
    });
    assert.equal(status.structuredContent.mode, 'app-embedded');
    assert.equal(status.content[0].text, 'bridge-ok');
    assert.equal(
      mock.requests.some((req) => req.method === 'tools/call'),
      true,
    );
  } finally {
    await client.close();
    await mock.close();
  }
});

test('bridge --check verifies /health and rejects bad token', async () => {
  const token = 'check-token';
  const mock = await startMockAppServer(token);

  try {
    const { stdout } = await execFileAsync(process.execPath, [
      path.join(projectDirectory, 'src/index.js'),
      '--check',
      '--url',
      mock.url,
      '--token',
      token,
    ]);
    const parsed = JSON.parse(stdout);
    assert.equal(parsed.ok, true);
    assert.equal(parsed.app, 'countdown-todo');

    await assert.rejects(
      () =>
        execFileAsync(process.execPath, [
          path.join(projectDirectory, 'src/index.js'),
          '--check',
          '--url',
          mock.url,
          '--token',
          'wrong-token',
        ]),
      /鉴权失败/,
    );
  } finally {
    await mock.close();
  }
});
