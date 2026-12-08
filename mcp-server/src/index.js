#!/usr/bin/env node

import { serveStdio } from '@modelcontextprotocol/server/stdio';

import { checkBridgeHealth, serveBridgeStdio } from './bridge.js';
import { parseConfig, helpText } from './config.js';
import { CountdownTodoDatabase } from './database.js';
import { createMcpServer } from './server.js';

async function main() {
  const config = parseConfig();
  if (config.showHelp) {
    process.stdout.write(`${helpText}\n`);
    return;
  }

  if (config.mode === 'bridge') {
    if (config.checkOnly) {
      const status = await checkBridgeHealth({
        url: config.url,
        token: config.token,
      });
      process.stdout.write(`${JSON.stringify(status, null, 2)}\n`);
      return;
    }

    console.error(`CountdownTodo MCP Bridge 已启动 -> ${config.url}`);
    const handle = serveBridgeStdio({
      url: config.url,
      token: config.token,
    });
    let closing = false;
    const close = async () => {
      if (closing) return;
      closing = true;
      await handle.close();
    };
    process.once('SIGINT', () => void close());
    process.once('SIGTERM', () => void close());
    await handle.waitUntilClosed();
    return;
  }

  const repository = new CountdownTodoDatabase(config.databasePath, {
    readOnly: config.readOnly,
  });

  if (config.checkOnly) {
    process.stdout.write(
      `${JSON.stringify(repository.validateSchema(), null, 2)}\n`,
    );
    repository.close();
    return;
  }

  console.error(
    `CountdownTodo MCP (离线 SQLite) 已启动 (${config.readOnly ? '只读' : '可读写'})`,
  );
  const handle = serveStdio(() => createMcpServer(repository), {
    onerror: (error) => console.error(error.message),
  });

  let closing = false;
  const close = async () => {
    if (closing) return;
    closing = true;
    try {
      await handle.close();
    } finally {
      repository.close();
    }
  };
  process.once('SIGINT', () => void close());
  process.once('SIGTERM', () => void close());
  process.once('exit', () => {
    try {
      repository.close();
    } catch {
      // The MCP transport may already have closed the repository.
    }
  });
}

main().catch((error) => {
  console.error(error instanceof Error ? error.message : String(error));
  process.exitCode = 1;
});
