[English](../README.md) | [中文](./README.zh-CN.md)

# Claude Code Status

Claude Code 状态栏插件，支持 MiniMax、Anthropic 和 OpenAI 等多种 AI 模型供应商。

## 功能特性

- **上下文窗口使用量** — 显示 Token 使用情况（例如 `50k/200k (25%)`）
- **Git 集成** — 显示当前分支和未提交的更改
- **多供应商支持** — 自动识别模型并显示对应的余额信息
- **API 缓存** — 60 秒缓存机制，避免频繁请求

## 支持的 Token 套餐

| 供应商 | 模型 | 环境变量 | 显示内容 |
|--------|------|----------|----------|
| MiniMax | MiniMax-M*, MiniMax-Hailuo-*, speech-*, music-*, image-* | `MINIMAX_API_KEY` | 5小时间隔 + 7天周额度剩余 |
| Anthropic | claude-* | 内置（Claude Code JSON） | 5h/7d 使用百分比 |
| OpenAI | gpt-*, o1-*, o2-*, o3-*, o4-* | （可扩展） | 占位符 |

## 效果预览

![StatusLine Preview](../assert/image.png)

## 安装

### Windows (PowerShell)

1. 将 `statusline.ps1` 复制到 Claude Code 配置目录：

```powershell
Copy-Item statusline.ps1 "$env:USERPROFILE\.claude\statusline.ps1"
```

2. 在 `settings.json` 中添加配置：

```json
{
  "statusLine": {
    "type": "command",
    "command": "powershell -NoProfile -ExecutionPolicy Bypass -Command \"\\$input | & \\\"$USERPROFILE\\.claude\\statusline.ps1\\\"\""
  }
}
```

### macOS / Linux (Bash)

1. 将 `statusline.sh` 复制到 Claude Code 配置目录：

```bash
cp statusline.sh ~/.claude/statusline.sh
```

2. 在 `settings.json` 中添加配置：

```json
{
  "statusLine": {
    "type": "command",
    "command": "bash ~/.claude/statusline.sh"
  }
}
```

## 环境变量

| 变量 | 说明 | 需要的供应商 |
|------|------|-------------|
| `MINIMAX_API_KEY` | MiniMax API 密钥，从 https://www.minimaxi.com 获取 | MiniMax 套餐 |
| `CLAUDE_CONFIG_DIR` | 覆盖配置目录（默认：`~/.claude`） | 多配置支持 |
| `CLAUDE_CODE_EFFORT_LEVEL` | 推理努力级别 (low/medium/max) | Anthropic 模型 |

### MiniMax 配置

1. 从 [MiniMax 开放平台](https://www.minimaxi.com/) 获取 API 密钥
2. 设置环境变量：

**Windows (PowerShell):**
```powershell
[System.Environment]::SetEnvironmentVariable("MINIMAX_API_KEY", "your-api-key", "User")
```

**macOS / Linux:**
```bash
export MINIMAX_API_KEY="your-api-key"
```

永久设置请添加到 shell 配置文件（`~/.bashrc`、`~/.zshrc` 或 PowerShell `$PROFILE`）。

## 缓存

API 响应会缓存 60 秒以避免限流。缓存位置：

- **Windows:** `%TEMP%\claude\`
- **macOS / Linux:** `/tmp/claude/`

清除缓存：

```bash
# Linux/macOS
rm -f /tmp/claude/status-*-cache-*.json

# Windows (PowerShell)
Remove-Item "$env:TEMP\claude\status-*-cache-*.json"
```

## 扩展新供应商
[如何扩展](./EXTENSION.zh-CN.md)


## 文件说明

- `statusline.ps1` — Windows PowerShell 脚本
- `statusline.sh` — macOS/Linux Bash 脚本
- `EXTENSION.md` / `EXTENSION.zh-CN.md` — 供应商扩展指南

## 致谢

基于 [ClaudeCodeStatusLine](https://github.com/daniel3303/ClaudeCodeStatusLine) by daniel3303
