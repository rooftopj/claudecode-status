# Source: https://github.com/daniel3303/claudecode-status
# Multi-vendor balance status line for Claude Code
# Supports: MiniMax, and extensible for more vendors

$VERSION = "1.0.0"

$input = @($Input) -join "`n"

if (-not $input) {
    Write-Host -NoNewline "Status"
    exit 0
}

# ANSI escape
$esc = [char]0x1b

# ANSI colors matching oh-my-posh theme
$blue   = "${esc}[38;2;0;153;255m"
$orange = "${esc}[38;2;255;176;85m"
$green  = "${esc}[38;2;0;160;0m"
$cyan   = "${esc}[38;2;46;149;153m"
$red    = "${esc}[38;2;255;85;85m"
$yellow = "${esc}[38;2;230;200;0m"
$white  = "${esc}[38;2;220;220;220m"
$dim    = "${esc}[2m"
$reset  = "${esc}[0m"

# Return color escape based on usage percentage
function Get-UsageColor([int]$pct) {
    if ($pct -ge 90) { return $red }
    elseif ($pct -ge 70) { return $orange }
    elseif ($pct -ge 50) { return $yellow }
    else { return $green }
}

# Format token counts (e.g., 50k / 200k)
function Format-Tokens([long]$num) {
    if ($num -ge 1000000) { return "{0:F1}m" -f ($num / 1000000) }
    elseif ($num -ge 1000) { return "{0:F0}k" -f ($num / 1000) }
    else { return "$num" }
}

# Null coalescing helper
function Coalesce($value, $default) {
    if ($null -ne $value) { return $value } else { return $default }
}

# Cache helpers
function Get-CacheFile($vendor) {
    $configDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $env:USERPROFILE ".claude" }
    $hash = (Get-FileHash -Algorithm SHA256 -InputStream ([IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($configDir)))).Hash.Substring(0, 8)
    return Join-Path $env:TEMP "claude\status-${vendor}-cache-${hash}.json"
}

$cacheMaxAge = 60

# ============================================================
# Vendor: minimax
# Models: MiniMax-M*, MiniMax-Hailuo-*, speech-*, music-*, image-*
# ============================================================

function Check-Minimax {
    $apiKey = $env:MINIMAX_API_KEY
    if (-not $apiKey) { return $null }

    $cacheFile = Get-CacheFile "minimax"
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
        $response = Invoke-RestMethod -Uri "https://www.minimaxi.com/v1/api/openplatform/coding_plan/remains" `
            -Headers $headers -Method Get -TimeoutSec 10 -ErrorAction Stop

        if ($response.model_remains) {
            $response | ConvertTo-Json -Depth 10 | Set-Content $cacheFile -Force
            return $response | ConvertTo-Json -Depth 10
        }
    } catch {}

    return $null
}

# ============================================================
# Model-to-Vendor routing
# ============================================================

function Detect-Vendor($modelName) {
    switch -Regex ($modelName) {
        "^MiniMax-M.*"   { return "minimax" }
        "^MiniMax-Hailuo.*" { return "minimax" }
        "^speech-"       { return "minimax" }
        "^music-"        { return "minimax" }
        "^image-"        { return "minimax" }
        "^claude-"       { return "anthropic" }
        "^anthropic"     { return "anthropic" }
        "^gpt-"          { return "openai" }
        "^o[1-4]-"       { return "openai" }
        default          { return "unknown" }
    }
}

function Get-ModelName($jsonStr) {
    $data = $jsonStr | ConvertFrom-Json
    return Coalesce $data.model.model_id (Coalesce $data.model.display_name "")
}

# ============================================================
# Build output
# ============================================================

$data = $input | ConvertFrom-Json

$out = ""

# Context window
$size = if ($data.context_window.context_window_size) { [long]$data.context_window.context_window_size } else { 200000 }
if ($size -eq 0) { $size = 200000 }

# Token usage
$inputTokens = if ($data.context_window.current_usage.input_tokens) { [long]$data.context_window.current_usage.input_tokens } else { 0 }
$cacheCreate = if ($data.context_window.current_usage.cache_creation_input_tokens) { [long]$data.context_window.current_usage.cache_creation_input_tokens } else { 0 }
$cacheRead   = if ($data.context_window.current_usage.cache_read_input_tokens) { [long]$data.context_window.current_usage.cache_read_input_tokens } else { 0 }
$current = $inputTokens + $cacheCreate + $cacheRead

$usedTokens  = Format-Tokens $current
$totalTokens = Format-Tokens $size

if ($size -gt 0) {
    $pctUsed = [math]::Floor($current * 100 / $size)
} else {
    $pctUsed = 0
}

# Current working directory
$cwd = $data.cwd
if ($cwd) {
    $displayDir = Split-Path $cwd -Leaf
    $gitBranch = $null
    try {
        $gitBranch = git -C $cwd rev-parse --abbrev-ref HEAD 2>$null
    } catch {}
    $out += "${cyan}${displayDir}${reset}"
    if ($gitBranch) {
        $out += "${dim}@${reset}${green}${gitBranch}${reset}"
        try {
            $numstat = git -C $cwd diff --numstat 2>$null
            if ($numstat) {
                $added = 0; $deleted = 0
                foreach ($line in $numstat) {
                    $parts = $line -split '\s+'
                    if ($parts[0] -match '^\d+$') { $added += [int]$parts[0] }
                    if ($parts[1] -match '^\d+$') { $deleted += [int]$parts[1] }
                }
                if (($added + $deleted) -gt 0) {
                    $out += " ${dim}(${reset}${green}+${added}${reset} ${red}-${deleted}${reset}${dim})${reset}"
                }
            }
        } catch {}
    }
}

# Context window tokens
$out += " ${dim}|${reset} "
$out += "${orange}${usedTokens}/${totalTokens}${reset} ${dim}(${reset}${green}${pctUsed}%${reset}${dim})${reset}"

# Detect model and vendor
$modelName = Get-ModelName $input
$vendor = Detect-Vendor $modelName

$sep = " ${dim}|${reset} "

switch ($vendor) {
    "minimax" {
        $mmResponse = Check-Minimax
        if ($mmResponse) {
            $mmData = $mmResponse | ConvertFrom-Json
            $mmModel = $mmData.model_remains | Where-Object { $_.model_name -eq "MiniMax-M*" } | Select-Object -First 1

            if ($mmModel) {
                $intervalRemain = [long](Coalesce $mmModel.current_interval_usage_count 0)
                $intervalTotal = [long](Coalesce $mmModel.current_interval_total_count 0)
                $weeklyRemain = [long](Coalesce $mmModel.current_weekly_usage_count 0)
                $weeklyTotal = [long](Coalesce $mmModel.current_weekly_total_count 0)

                # Show 5h interval remaining
                if ($intervalTotal -gt 0) {
                    $intervalUsed = $intervalTotal - $intervalRemain
                    $intervalPct = [math]::Floor($intervalUsed * 100 / $intervalTotal)
                    $intervalColor = Get-UsageColor $intervalPct
                    $out += "${sep}${white}5h${reset} ${intervalColor}${intervalRemain}/${intervalTotal}${reset}"
                }

                # Show weekly remaining
                if ($weeklyTotal -gt 0) {
                    $weeklyUsed = $weeklyTotal - $weeklyRemain
                    $weeklyPct = [math]::Floor($weeklyUsed * 100 / $weeklyTotal)
                    $weeklyColor = Get-UsageColor $weeklyPct
                    $out += "${sep}${white}7d${reset} ${weeklyColor}${weeklyRemain}/${weeklyTotal}${reset}"
                }
            } else {
                $out += "${sep}${blue}MiniMax${reset} ${dim}-${reset}"
            }
        } else {
            $out += "${sep}${blue}MiniMax${reset} ${dim}no key${reset}"
        }
    }
    "anthropic" {
        $fiveHourPct = $data.rate_limits.five_hour.used_percentage
        $sevenDayPct = $data.rate_limits.seven_day.used_percentage

        if ($fiveHourPct) {
            $fiveHourPctVal = [math]::Floor([double]$fiveHourPct)
            $fiveHourColor = Get-UsageColor $fiveHourPctVal
            $out += "${sep}${white}5h${reset} ${fiveHourColor}${fiveHourPctVal}%${reset}"
        }

        if ($sevenDayPct) {
            $sevenDayPctVal = [math]::Floor([double]$sevenDayPct)
            $sevenDayColor = Get-UsageColor $sevenDayPctVal
            $out += "${sep}${white}7d${reset} ${sevenDayColor}${sevenDayPctVal}%${reset}"
        }
    }
    "openai" {
        $out += "${sep}${green}OpenAI${reset} ${dim}(configure API key)${reset}"
    }
    default {
        $out += "${sep}${dim}Balance${reset}"
    }
}

Write-Host -NoNewline "$out"
exit 0
