# CountdownTodo MCP Server

CountdownTodo 现已采用 **桌面端 App 内置本地 MCP 服务** 架构，直接复用应用内 AI 助手的查询（`query_app_data` / `query_finance` / `query_habits` / `query_device_context`）与执行管线，避免重复实现业务逻辑，也无需在 macOS 上授权完全磁盘访问权限或退出应用后再写入。

`mcp-server/` 同时提供两种接入形态：
1. **桌面端桥接模式（推荐）**：将标准 MCP `stdio` 转发给正在运行的 CountdownTodo 桌面端（`127.0.0.1` + Bearer Token），支持全业务域查询与按权限写入，写入后界面、同步队列（`op_logs`）、通知调度与 `AI (MCP)` 审计日志实时生效。
2. **离线 SQLite 兼容模式**：保留对旧版直连 `v4_uni_sync_*.db` 的支持（仅限个人待办）。

## 方式 A：现代客户端直连桌面端（Streamable HTTP，无需 Node）

在 CountdownTodo 桌面端打开 **设置 → 互联与服务 / AI → MCP 接入**：
1. 开启「本地 MCP 服务」；
2. 按需配置「只读模式」「允许删除」及开放的业务域（待办与日程、习惯、番茄与时间日志、记账财务、屏幕时间、团队数据、AI 记忆）；
3. 直接点击设置页的「复制 HTTP 配置」，粘贴到支持 HTTP MCP 的客户端即可。

```json
{
  "mcpServers": {
    "countdown-todo": {
      "type": "http",
      "url": "http://127.0.0.1:23456/mcp",
      "headers": {
        "Authorization": "Bearer <在桌面端设置页复制>"
      }
    }
  }
}
```

## 方式 B：Stdio 桥接模式（适合仅支持 stdio 的 Claude Desktop / Cursor / VS Code）

环境要求：Node.js 22.13+，且 CountdownTodo 桌面端正在运行。

```bash
cd /absolute/path/to/CountdownTodo/mcp-server
npm install
COUNTDOWN_TODO_MCP_TOKEN="<token>" npm run check
```

在客户端配置（也可直接在桌面端 MCP 设置页一键复制）：

```json
{
  "mcpServers": {
    "countdown-todo": {
      "command": "node",
      "args": ["/absolute/path/to/CountdownTodo/mcp-server/src/index.js"],
      "env": {
        "COUNTDOWN_TODO_MCP_URL": "http://127.0.0.1:23456/mcp",
        "COUNTDOWN_TODO_MCP_TOKEN": "<在桌面端设置页复制>"
      }
    }
  }
}
```

## 方式 C：离线 SQLite 兼容模式（仅个人待办）

当不希望运行桌面端 App 时，仍可通过 `COUNTDOWN_TODO_DATABASE` 直连本地 SQLite（macOS 沙盒容器需为终端/宿主开启「完全磁盘访问权限」，且写入前建议关闭客户端）：

```json
{
  "mcpServers": {
    "countdown-todo": {
      "command": "node",
      "args": ["/absolute/path/to/CountdownTodo/mcp-server/src/index.js"],
      "env": {
        "COUNTDOWN_TODO_DATABASE": "/absolute/path/v4_uni_sync_<username>.db",
        "COUNTDOWN_TODO_MCP_READ_ONLY": "1"
      }
    }
  }
}
```

## 桌面端 MCP 开放的工具（按设置页权限动态注册）

- **只读工具**：
  - `mcp_status`：查看桌面端状态、当前账号、只读/删除策略与已授权业务域
  - `query_app_data`：统一查询 `todos`、`todo_groups`、`courses`、`fixed_schedules`、`plan_blocks`、`time_logs`、`pomodoro_records`、`pomodoro_tags`、`countdowns`、`teams`、`conflicts`、`screen_time`
  - `query_finance`：查询收支汇总、账单明细、分类/账户目录、预算与账户余额（需开启财务权限）
  - `query_habits`：查询习惯周期进度与规则（需开启习惯权限）
  - `query_device_context`：读取本地时间、星期、时区与平台
- **写入工具**（需在设置页关闭「只读模式」；删除工具另需开启「允许删除」）：
  - 个人待办与分类：`create_todo`、`update_todo`、`set_todo_completion`、`delete_todo`、`manage_todo_group`
  - 日程与规划：`manage_fixed_schedule`、`manage_plan_block`、`manage_countdown`
  - 专注与时间日志：`manage_time_log`、`control_pomodoro`
  - 习惯：`manage_habit`
  - 财务：`create_finance_transaction`、`update_finance_transaction`、`delete_finance_transaction`
  - AI 记忆：`manage_user_memory`

## 开发验证

```bash
npm run lint
npm test
```
