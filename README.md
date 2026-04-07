[English](./README.md) | [中文](./docs/README.zh-CN.md)

# Claude Code Status

Multi-vendor balance status line for Claude Code. Supports MiniMax, Anthropic, and OpenAI models.

## Features

- **Context Window Usage** — Shows token usage (e.g., `50k/200k (25%)`)
- **Git Integration** — Displays current branch and uncommitted changes
- **Multi-Vendor** — Auto-detects model and shows appropriate balance info
- **Cached API Calls** — 60-second cache to avoid rate limiting

## Supported Token Plans

| Vendor | Models | Environment Variable | Display |
|--------|--------|---------------------|---------|
| MiniMax | MiniMax-M*, MiniMax-Hailuo-*, speech-*, music-*, image-* | `MINIMAX_API_KEY` | 5h interval + 7d weekly remaining |
| Anthropic | claude-* | Built-in (Claude Code JSON) | 5h/7d usage percentage |
| OpenAI | gpt-*, o1-*, o2-*, o3-*, o4-* | (extensible) | Placeholder |

## Preview

![StatusLine Preview](./assert/image.png)

## Installation

### Windows (PowerShell)

1. Copy `statusline.ps1` to your Claude Code config directory:

```powershell
Copy-Item statusline.ps1 "$env:USERPROFILE\.claude\statusline.ps1"
```

2. Add to your `settings.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "powershell -NoProfile -ExecutionPolicy Bypass -Command \"\\$input | & \\\"$USERPROFILE\\.claude\\statusline.ps1\\\"\""
  }
}
```

### macOS / Linux (Bash)

1. Copy `statusline.sh` to your Claude Code config directory:

```bash
cp statusline.sh ~/.claude/statusline.sh
```

2. Add to your `settings.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "bash ~/.claude/statusline.sh"
  }
}
```

## Environment Variables

| Variable | Description | Required For |
|----------|-------------|--------------|
| `MINIMAX_API_KEY` | MiniMax API key from https://www.minimaxi.com | MiniMax token plans |
| `CLAUDE_CONFIG_DIR` | Override config directory (default: `~/.claude`) | Multiple configs |
| `CLAUDE_CODE_EFFORT_LEVEL` | Reasoning effort (low/medium/max) | Anthropic models |

### MiniMax Setup

1. Get your API key from [MiniMax Developer Platform](https://www.minimaxi.com/)
2. Set the environment variable:

**Windows (PowerShell):**
```powershell
[System.Environment]::SetEnvironmentVariable("MINIMAX_API_KEY", "your-api-key", "User")
```

**macOS / Linux:**
```bash
export MINIMAX_API_KEY="your-api-key"
```

For permanent setup, add to your shell profile (`~/.bashrc`, `~/.zshrc`, or PowerShell `$PROFILE`).

## Cache

API responses are cached for 60 seconds to avoid rate limiting. Cache location:

- **Windows:** `%TEMP%\claude\`
- **macOS / Linux:** `/tmp/claude/`

To clear cache:

```bash
# Linux/macOS
rm -f /tmp/claude/status-*-cache-*.json

# Windows (PowerShell)
Remove-Item "$env:TEMP\claude\status-*-cache-*.json"
```

## Extending to New Vendors

See [EXTENSION.md](./docs/EXTENSION.md) for vendor implementation guide.

## Files

- `statusline.ps1` — Windows PowerShell script
- `statusline.sh` — macOS/Linux Bash script
- `docs/EXTENSION.md` — Guide for adding new vendors

## Credits

Based on [ClaudeCodeStatusLine](https://github.com/daniel3303/ClaudeCodeStatusLine) by daniel3303.
