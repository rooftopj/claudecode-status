[English](./EXTENSION.md) | [中文](./EXTENSION.zh-CN.md)

# Vendor Extension Guide

This document describes how to add support for new AI model vendors.

> **Chinese version:** [EXTENSION.zh-CN.md](./EXTENSION.zh-CN.md)

## Architecture

The status line uses a vendor abstraction pattern:

1. **Detection** — `detect_vendor()` / `Detect-Vendor()` maps model name → vendor ID
2. **Fetch** — `check_<vendor>()` calls the vendor's API (with caching)
3. **Parse** — `parse_<vendor>()` extracts usage data from API response
4. **Display** — Vendor case in main output builds the status string

## Adding a New Vendor (Bash)

### Step 1: Register Model Patterns

Edit `detect_vendor()`:

```bash
detect_vendor() {
    local model_name="$1"
    case "$model_name" in
        # ... existing patterns ...
        your-model-*)
            echo "yourvendor"
            ;;
    esac
}
```

### Step 2: Implement Balance Check Function

```bash
check_yourvendor() {
    local api_key="${YOURVENDOR_API_KEY}"
    [ -z "$api_key" ] && return 1

    local cache_file
    cache_file=$(get_cache_file "yourvendor")
    mkdir -p /tmp/claude

    # Check cache first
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

    # Make API request
    local response
    response=$(curl -s --max-time 10 \
        -H "Authorization: Bearer $api_key" \
        "https://api.yourvendor.com/usage" 2>/dev/null)

    # Validate and cache response
    if [ -n "$response" ] && echo "$response" | jq -e '.usage' >/dev/null 2>&1; then
        echo "$response" > "$cache_file"
        echo "$response"
        return 0
    fi

    return 1
}
```

### Step 3: Add Display Case

In the main output section:

```bash
case "$vendor" in
    yourvendor)
        yv_response=$(check_yourvendor)
        if [ -n "$yv_response" ]; then
            # Parse and format usage data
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

## Adding a New Vendor (PowerShell)

### Step 1: Register Model Patterns

Edit `Detect-Vendor()`:

```powershell
switch -Regex ($modelName) {
    # ... existing patterns ...
    "your-model-.*" { return "yourvendor" }
}
```

### Step 2: Implement Balance Check Function

```powershell
function Check-YourVendor {
    $apiKey = $env:YOURVENDOR_API_KEY
    if (-not $apiKey) { return $null }

    $cacheFile = Get-CacheFile "yourvendor"
    $cacheDir = Split-Path $cacheFile -Parent
    if (-not (Test-Path $cacheDir)) { New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null }

    # Check cache
    if (Test-Path $cacheFile) {
        $cacheMtime = (Get-Item $cacheFile).LastWriteTime
        $cacheAge = ((Get-Date) - $cacheMtime).TotalSeconds
        if ($cacheAge -lt $cacheMaxAge) {
            return Get-Content $cacheFile -Raw
        }
    }

    # Fetch fresh data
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

### Step 3: Add Display Case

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

## Vendor Registry

| Vendor ID | Env Var | API Endpoint | Model Pattern | Display |
|-----------|---------|--------------|--------------|---------|
| minimax | MINIMAX_API_KEY | https://www.minimaxi.com/v1/api/openplatform/coding_plan/remains | MiniMax-M*, MiniMax-Hailuo-*, speech-*, music-*, image-* | 5h + 7d usage |
| anthropic | Built-in | N/A (Claude Code JSON) | claude-* | 5h/7d % |
| openai | (extensible) | (extensible) | gpt-*, o1-*, o2-*, o3-*, o4-* | Placeholder |

## Cache

All vendor API responses are cached at `/tmp/claude/` (or `%TEMP%\claude\` on Windows) for 60 seconds to avoid rate limiting. The cache filename includes a hash of `CLAUDE_CONFIG_DIR` to support multiple Claude Code configurations.

To force a fresh fetch, delete the cache file:

```bash
# Linux/macOS
rm -f /tmp/claude/status-*-cache-*.json

# Windows (PowerShell)
Remove-Item "$env:TEMP\claude\status-*-cache-*.json"
```
