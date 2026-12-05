import readline from 'node:readline';

export function deriveHealthUrl(mcpUrl) {
  const parsed = new URL(mcpUrl);
  if (parsed.pathname.endsWith('/mcp')) {
    parsed.pathname = `${parsed.pathname.slice(0, -4)}/health`;
  } else {
    parsed.pathname = '/health';
  }
  parsed.search = '';
  parsed.hash = '';
  return parsed.toString();
}

export async function checkBridgeHealth({
  url,
  token,
  fetchImpl = fetch,
}) {
  if (!token) {
    throw new Error(
      '缺少 COUNTDOWN_TODO_MCP_TOKEN（或 --token）。请在 CountdownTodo 桌面端设置页复制 Token。',
    );
  }
  const healthUrl = deriveHealthUrl(url);
  let response;
  try {
    response = await fetchImpl(healthUrl, {
      method: 'GET',
      headers: {
        Authorization: `Bearer ${token}`,
      },
    });
  } catch (error) {
    throw new Error(
      `无法连接 CountdownTodo 本地 MCP 服务 (${healthUrl})：请确认桌面端正在运行且已开启 MCP 服务。(${error instanceof Error ? error.message : String(error)})`,
    );
  }
  const text = await response.text();
  if (response.status === 401 || response.status === 403) {
    throw new Error(
      `CountdownTodo 本地 MCP 鉴权失败 (HTTP ${response.status})：请检查 Token 是否与桌面端一致。`,
    );
  }
  if (!response.ok) {
    throw new Error(
      `CountdownTodo 本地 MCP 健康检查失败 (HTTP ${response.status}): ${text}`,
    );
  }
  return JSON.parse(text);
}

export function serveBridgeStdio({
  url,
  token,
  stdin = process.stdin,
  stdout = process.stdout,
  stderr = process.stderr,
  fetchImpl = fetch,
}) {
  if (!token) {
    throw new Error(
      '缺少 COUNTDOWN_TODO_MCP_TOKEN（或 --token）。请在 CountdownTodo 桌面端设置页复制 Token。',
    );
  }

  const rl = readline.createInterface({
    input: stdin,
    crlfDelay: Infinity,
  });

  let closed = false;
  let pending = Promise.resolve();

  const forwardLine = async (rawLine) => {
    const trimmed = rawLine.trim();
    if (!trimmed || closed) return;

    let parsedId = null;
    let hasId = false;
    try {
      const decoded = JSON.parse(trimmed);
      if (decoded && typeof decoded === 'object' && !Array.isArray(decoded)) {
        hasId = Object.hasOwn(decoded, 'id');
        parsedId = decoded.id ?? null;
      }
    } catch {
      // Let the app protocol handler produce the standard -32700 JSON-RPC error.
    }

    try {
      const response = await fetchImpl(url, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${token}`,
        },
        body: trimmed,
      });

      if (response.status === 202) {
        return;
      }

      const bodyText = await response.text();
      if (!response.ok) {
        const message =
          response.status === 401 || response.status === 403
            ? `CountdownTodo MCP 鉴权失败 (HTTP ${response.status})，请核对 Token`
            : `CountdownTodo MCP HTTP 错误 (${response.status}): ${bodyText}`;
        if (hasId) {
          writeLine(stdout, {
            jsonrpc: '2.0',
            id: parsedId,
            error: { code: -32000, message },
          });
        } else {
          stderr.write(`${message}\n`);
        }
        return;
      }

      const trimmedResponse = bodyText.trim();
      if (!trimmedResponse) return;
      // Normalize to single-line NDJSON for MCP stdio transport.
      const singleLine = JSON.stringify(JSON.parse(trimmedResponse));
      stdout.write(`${singleLine}\n`);
    } catch (error) {
      const message = `无法连接 CountdownTodo 桌面端 (${url})：请先启动应用并开启 MCP 服务。(${error instanceof Error ? error.message : String(error)})`;
      if (hasId) {
        writeLine(stdout, {
          jsonrpc: '2.0',
          id: parsedId,
          error: { code: -32000, message },
        });
      } else {
        stderr.write(`${message}\n`);
      }
    }
  };

  rl.on('line', (line) => {
    pending = pending.then(() => forwardLine(line)).catch((error) => {
      stderr.write(
        `${error instanceof Error ? error.message : String(error)}\n`,
      );
    });
  });

  const closePromise = new Promise((resolve) => {
    rl.once('close', () => {
      void pending.finally(resolve);
    });
  });

  return {
    close: async () => {
      closed = true;
      rl.close();
      await pending;
    },
    waitUntilClosed: () => closePromise,
  };
}

function writeLine(stdout, payload) {
  stdout.write(`${JSON.stringify(payload)}\n`);
}
