import path from 'node:path';

const truthyValues = new Set(['1', 'true', 'yes', 'on']);
export const defaultBridgeUrl = 'http://127.0.0.1:23456/mcp';

export function parseConfig(argv = process.argv.slice(2), env = process.env) {
  const config = {
    mode: 'database',
    databasePath: env.COUNTDOWN_TODO_DATABASE?.trim() || null,
    url: env.COUNTDOWN_TODO_MCP_URL?.trim() || null,
    token: env.COUNTDOWN_TODO_MCP_TOKEN?.trim() || null,
    bridgeRequested: false,
    readOnly: truthyValues.has(
      (env.COUNTDOWN_TODO_MCP_READ_ONLY ?? '').trim().toLowerCase(),
    ),
    checkOnly: false,
    showHelp: false,
  };

  for (let index = 0; index < argv.length; index += 1) {
    const argument = argv[index];
    if (argument === '--database') {
      const value = argv[index + 1];
      if (!value || value.startsWith('--')) {
        throw new Error('--database 需要一个 SQLite 数据库路径');
      }
      config.databasePath = value;
      index += 1;
    } else if (argument.startsWith('--database=')) {
      config.databasePath = argument.slice('--database='.length);
    } else if (argument === '--url') {
      const value = argv[index + 1];
      if (!value || value.startsWith('--')) {
        throw new Error('--url 需要一个本地 MCP HTTP 地址');
      }
      config.url = value;
      index += 1;
    } else if (argument.startsWith('--url=')) {
      config.url = argument.slice('--url='.length);
    } else if (argument === '--token') {
      const value = argv[index + 1];
      if (!value || value.startsWith('--')) {
        throw new Error('--token 需要一个 Bearer Token');
      }
      config.token = value;
      index += 1;
    } else if (argument.startsWith('--token=')) {
      config.token = argument.slice('--token='.length);
    } else if (argument === '--bridge') {
      config.bridgeRequested = true;
    } else if (argument === '--read-only') {
      config.readOnly = true;
    } else if (argument === '--check') {
      config.checkOnly = true;
    } else if (argument === '--help' || argument === '-h') {
      config.showHelp = true;
    } else {
      throw new Error(`未知参数: ${argument}`);
    }
  }

  if (config.databasePath) {
    config.databasePath = path.resolve(config.databasePath);
  }

  const wantsBridge =
    !config.databasePath &&
    (config.bridgeRequested || Boolean(config.url) || Boolean(config.token));
  if (wantsBridge) {
    config.mode = 'bridge';
    config.url = config.url || defaultBridgeUrl;
  }
  return config;
}

export const helpText = `CountdownTodo MCP Server

模式 1（推荐，桥接运行中的 CountdownTodo 桌面端）:
  COUNTDOWN_TODO_MCP_TOKEN=<token> npm start
  npm start -- --url http://127.0.0.1:23456/mcp --token <token>

模式 2（离线直连本地 SQLite，仅支持个人待办）:
  npm start -- --database /absolute/path/v4_uni_sync_<username>.db

选项:
  --url <url>        CountdownTodo 桌面端本地 MCP HTTP 地址（默认 ${defaultBridgeUrl}）
  --token <token>    桌面端设置页生成的 Bearer Token
  --bridge           显式启用桌面端桥接模式
  --database <path>  离线模式 SQLite 数据库绝对路径
  --read-only        离线模式下仅注册只读 MCP 工具
  --check            检查连接/数据库状态后退出
  --help             显示帮助

环境变量:
  COUNTDOWN_TODO_MCP_URL        桌面端本地 MCP 地址（可替代 --url）
  COUNTDOWN_TODO_MCP_TOKEN      Bearer Token（可替代 --token）
  COUNTDOWN_TODO_DATABASE       离线模式数据库路径（可替代 --database）
  COUNTDOWN_TODO_MCP_READ_ONLY  设为 1/true/yes/on 时启用离线只读模式`;
