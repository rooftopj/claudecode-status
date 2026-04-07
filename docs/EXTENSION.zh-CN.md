[English](./EXTENSION.md) | [中文](./EXTENSION.zh-CN.md)

# 供应商扩展指南

本文档介绍如何为新的 AI 模型供应商添加支持。

> **English version:** [EXTENSION.md](./EXTENSION.md)

## 架构

状态栏采用供应商抽象模式：

1. **检测** — `detect_vendor()` / `Detect-Vendor()` 将模型名称映射到供应商 ID
2. **获取** — `check_<vendor>()` 调用供应商 API（带缓存）
3. **解析** — `parse_<vendor>()` 从 API 响应中提取使用数据
4. **显示** — 主输出中的供应商 case 构建状态字符串

## 添加新供应商 (Bash)

### 步骤 1: 注册模型模式

修改 `detect_vendor()`：

```bash
detect_vendor() {
    local model_name="$1"
    case "$model_name" in
        # ... 现有模式 ...
        your-model-*)
            echo "yourvendor"
            ;;
    esac
}
```

### 步骤 2: 实现余额检查函数

```bash
check_yourvendor() {
    local api_key="${YOURVENDOR_API_KEY}"
    [ -z "$api_key" ] && return 1

    local cache_file
    cache_file=$(get_cache_file "yourvendor")
    mkdir -p /tmp/claude

    # 先检查缓存
    if [ -f "$cache_file" ] && [ -s "$cache_file" ]; then
        local cache_mtime
        cache_mtime=$(stat -c %Y "$cache_file" 2>/dev/null || stat -f %m "$cache_file" 2>/dev/null)
        local now
        now=$(date +%s)
        local cache_age=$(( now - cache_mtime ))
        if [ "$cache_age" -lt "$cache_max_age" ]; then
            cat "$cache_file"
            return 0
        fi
    fi

    touch "$cache_file"

    # 发起 API 请求
    local response
    response=$(curl -s --max-time 10 \
        -H "Authorization: Bearer $api_key" \
        "https://api.yourvendor.com/usage" 2>/dev/null)

    # 验证并缓存响应
    if [ -n "$response" ] && echo "$response" | jq -e '.usage' >/dev/null 2>&1; then
        echo "$response" > "$cache_file"
        echo "$response"
        return 0
    fi

    return 1
}
```

### 步骤 3: 添加显示 Case

在主输出部分：

```bash
case "$vendor" in
    yourvendor)
        yv_response=$(check_yourvendor)
        if [ -n "$yv_response" ]; then
            # 解析并格式化使用数据
            yv_used=$(echo "$yv_response" | jq -r '.usage.used // 0')
            yv_total=$(echo "$yv_response" | jq -r '.usage.total // 0')
            yv_pct=$(( yv_used * 100 / yv_total ))
            yv_color=$(usage_color "$yv_pct")
            yv_remain=$(( yv_total - yv_used ))
            out+="${sep}${blue}YourVendor${reset} ${yv_color}${yv_used}/${yv_total}${reset}"
            out+=" ${dim}(${reset}${green}${yv_remain}${reset}${dim})${reset}"
        else
            out+="${sep}${blue}YourVendor${reset} ${dim}no key${reset}"
        fi
        ;;
esac
```

## 添加新供应商 (PowerShell)

### 步骤 1: 注册模型模式

修改 `Detect-Vendor()`：

```powershell
switch -Regex ($modelName) {
    # ... 现有模式 ...
    "your-model-.*" { return "yourvendor" }
}
```

### 步骤 2: 实现余额检查函数

```powershell
function Check-YourVendor {
    $apiKey = $env:YOURVENDOR_API_KEY
    if (-not $apiKey) { return $null }

    $cacheFile = Get-CacheFile "yourvendor"
    $cacheDir = Split-Path $cacheFile -Parent
    if (-not (Test-Path $cacheDir)) { New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null }

    # 检查缓存
    if (Test-Path $cacheFile) {
        $cacheMtime = (Get-Item $cacheFile).LastWriteTime
        $cacheAge = ((Get-Date) - $cacheMtime).TotalSeconds
        if ($cacheAge -lt $cacheMaxAge) {
            return Get-Content $cacheFile -Raw
        }
    }

    # 获取新数据
    try {
        $headers = @{
            "Accept"       = "application/json"
            "Content-Type" = "application/json"
            "Authorization" = "Bearer $apiKey"
        }
        $response = Invoke-RestMethod -Uri "https://api.yourvendor.com/usage" `
            -Headers $headers -Method Get -TimeoutSec 10 -ErrorAction Stop

        if ($response.usage) {
            $response | ConvertTo-Json -Depth 10 | Set-Content $cacheFile -Force
            return $response | ConvertTo-Json -Depth 10
        }
    } catch {}

    return $null
}
```

### 步骤 3: 添加显示 Case

```powershell
"yourvendor" {
    $yvResponse = Check-YourVendor
    if ($yvResponse) {
        $yvData = $yvResponse | ConvertFrom-Json
        $yvUsed = [long](Coalesce $yvData.usage.used 0)
        $yvTotal = [long](Coalesce $yvData.usage.total 0)
        if ($yvTotal -gt 0) {
            $yvPct = [math]::Floor($yvUsed * 100 / $yvTotal)
            $yvColor = Get-UsageColor $yvPct
            $yvRemain = $yvTotal - $yvUsed
            $out += "${sep}${blue}YourVendor${reset} ${yvColor}${yvUsed}/${yvTotal}${reset}"
            $out += " ${dim}(${reset}${green}${yvRemain}${reset}${dim})${reset}"
        }
    } else {
        $out += "${sep}${blue}YourVendor${reset} ${dim}no key${reset}"
    }
}
```

## 供应商注册表

| 供应商 ID | 环境变量 | API 端点 | 模型模式 | 显示内容 |
|-----------|---------|----------|----------|----------|
| minimax | MINIMAX_API_KEY | https://www.minimaxi.com/v1/api/openplatform/coding_plan/remains | MiniMax-M*, MiniMax-Hailuo-*, speech-*, music-*, image-* | 5h + 7d 使用量 |
| anthropic | 内置 | 无（Claude Code JSON） | claude-* | 5h/7d % |
| openai | （可扩展） | （可扩展） | gpt-*, o1-*, o2-*, o3-*, o4-* | 占位符 |

## 缓存

所有供应商 API 响应都会在 `/tmp/claude/`（Windows 上为 `%TEMP%\claude\`）缓存 60 秒，以避免限流。缓存文件名包含 `CLAUDE_CONFIG_DIR` 的哈希值，支持多个 Claude Code 配置。

强制刷新缓存：

```bash
# Linux/macOS
rm -f /tmp/claude/status-*-cache-*.json

# Windows (PowerShell)
Remove-Item "$env:TEMP\claude\status-*-cache-*.json"
```
