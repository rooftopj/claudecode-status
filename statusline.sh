#!/bin/bash
# Source: https://github.com/daniel3303/claudecode-status
# Multi-vendor balance status line for Claude Code
# Supports: MiniMax, and extensible for more vendors

set -f
VERSION="1.0.0"

input=$(cat)

if [ -z "$input" ]; then
    printf "Status"
    exit 0
fi

# ANSI colors matching oh-my-posh theme
blue='\033[38;2;0;153;255m'
orange='\033[38;2;255;176;85m'
green='\033[38;2;0;160;0m'
cyan='\033[38;2;46;149;153m'
red='\033[38;2;255;85;85m'
yellow='\033[38;2;230;200;0m'
white='\033[38;2;220;220;220m'
dim='\033[2m'
reset='\033[0m'

# Format token counts (e.g., 50k / 200k)
format_tokens() {
    local num=$1
    if [ "$num" -ge 1000000 ]; then
        printf "%.1fm" "$(awk "BEGIN {printf \"%.1f\", $num / 1000000}")"
    elif [ "$num" -ge 1000 ]; then
        printf "%.0fk" "$(awk "BEGIN {printf \"%.0f\", $num / 1000}")"
    else
        printf "%d" "$num"
    fi
}

# Format number with commas (e.g., 134,938)
format_commas() {
    printf "%'d" "$1"
}

# Return color escape based on usage percentage
usage_color() {
    local pct=$1
    if [ "$pct" -ge 90 ]; then echo "$red"
    elif [ "$pct" -ge 70 ]; then echo "$orange"
    elif [ "$pct" -ge 50 ]; then echo "$yellow"
    else echo "$green"
    fi
}

# Cache directory and file
get_cache_file() {
    local vendor="$1"
    local cache_hash=$(echo -n "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" | shasum -a 256 2>/dev/null || echo -n "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" | sha256sum 2>/dev/null | cut -c1-8)
    echo "/tmp/claude/status-${vendor}-cache-${cache_hash}.json"
}

cache_max_age=60

# ============================================================
# Vendor: minimax
# Models: MiniMax-M*, MiniMax-Hailuo-*, speech-*, music-*, image-*
# ============================================================

check_minimax() {
    local api_key="${MINIMAX_API_KEY}"
    [ -z "$api_key" ] && return 1

    local cache_file
    cache_file=$(get_cache_file "minimax")

    mkdir -p /tmp/claude

    # Check cache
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

    local response
    response=$(curl -s --max-time 10 \
        -H "Accept: application/json" \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer $api_key" \
        "https://www.minimaxi.com/v1/api/openplatform/coding_plan/remains" 2>/dev/null)

    if [ -n "$response" ] && echo "$response" | jq -e '.model_remains' >/dev/null 2>&1; then
        echo "$response" > "$cache_file"
        echo "$response"
        return 0
    fi

    return 1
}

# Parse MiniMax response for a specific model pattern
# Usage: parse_minimax <response_json> <model_pattern>
# Model pattern examples: "MiniMax-M*", "speech-*"
parse_minimax() {
    local response="$1"
    local model_pattern="${2:-MiniMax-M*}"

    # Convert glob pattern to jq regex
    # * becomes .* for regex matching
    local jq_pattern
    jq_pattern="MiniMax-M\\\\*"

    # Find matching model - use contains for partial match
    local model_data
    model_data=$(echo "$response" | jq --arg pattern "$model_pattern" '
        .model_remains[] |
        select(.model_name | startswith("MiniMax-M")) |
        {
            name: .model_name,
            interval_used: .current_interval_usage_count,
            interval_total: .current_interval_total_count,
            weekly_used: .current_weekly_usage_count,
            weekly_total: .current_weekly_total_count,
            weekly_remains_time: .weekly_remains_time
        }
    ' 2>/dev/null)

    echo "$model_data"
}

# ============================================================
# Model-to-Vendor routing
# ============================================================

# Detect vendor based on model name
# Returns: minimax, anthropic, openai, etc.
detect_vendor() {
    local model_name="$1"

    case "$model_name" in
        MiniMax-M*|MiniMax-Hailuo-*|speech-*|music-*|image-*)
            echo "minimax"
            ;;
        claude-*|anthropic*)
            echo "anthropic"
            ;;
        gpt-*|o1-*|o3-*|o4-*)
            echo "openai"
            ;;
        *)
            echo "unknown"
            ;;
    esac
}

# Get model display name from input
get_model_name() {
    local input="$1"
    local model_name
    model_name=$(echo "$input" | jq -r '.model.model_id // .model.display_name // empty')
    echo "$model_name"
}

# ============================================================
# Build output
# ============================================================

# Context window
size=$(echo "$input" | jq -r '.context_window.context_window_size // 200000')
input_tokens=$(echo "$input" | jq -r '.context_window.current_usage.input_tokens // 0')
cache_create=$(echo "$input" | jq -r '.context_window.current_usage.cache_creation_input_tokens // 0')
cache_read=$(echo "$input" | jq -r '.context_window.current_usage.cache_read_input_tokens // 0')
current=$(( input_tokens + cache_create + cache_read ))
used_tokens=$(format_tokens "$current")
total_tokens=$(format_tokens "$size")
if [ "$size" -gt 0 ]; then
    pct_used=$(( current * 100 / size ))
else
    pct_used=0
fi

# Current working directory
cwd=$(echo "$input" | jq -r '.cwd // empty')
out=""

if [ -n "$cwd" ]; then
    display_dir="${cwd##*/}"
    git_branch=$(git -C "${cwd}" rev-parse --abbrev-ref HEAD 2>/dev/null)
    out+="${cyan}${display_dir}${reset}"
    if [ -n "$git_branch" ]; then
        out+="${dim}@${reset}${green}${git_branch}${reset}"
        git_stat=$(git -C "${cwd}" diff --numstat 2>/dev/null | awk '{a+=$1; d+=$2} END {if (a+d>0) printf "+%d -%d", a, d}')
        [ -n "$git_stat" ] && out+=" ${dim}(${reset}${green}${git_stat%% }${reset} ${red}${git_stat##* }${reset}${dim})${reset}"
    fi
fi

# Context window tokens
out+=" ${dim}|${reset} "
out+="${orange}${used_tokens}/${total_tokens}${reset} ${dim}(${reset}${green}${pct_used}%${reset}${dim})${reset}"

# Detect model and vendor
model_name=$(get_model_name "$input")
vendor=$(detect_vendor "$model_name")

sep=" ${dim}|${reset} "

# Fetch and display vendor-specific balance
case "$vendor" in
    minimax)
        mm_response=$(check_minimax)
        if [ -n "$mm_response" ]; then
            # Parse MiniMax-M* data (usage_count fields are actually remaining counts)
            mm_data=$(echo "$mm_response" | jq '
                .model_remains[] |
                select(.model_name | startswith("MiniMax-M")) |
                {
                    interval_remain: .current_interval_usage_count,
                    interval_total: .current_interval_total_count,
                    weekly_remain: .current_weekly_usage_count,
                    weekly_total: .current_weekly_total_count
                }
            ' 2>/dev/null)

            if [ -n "$mm_data" ] && [ "$mm_data" != "null" ]; then
                interval_remain=$(echo "$mm_data" | jq -r '.interval_remain // 0')
                interval_total=$(echo "$mm_data" | jq -r '.interval_total // 0')
                weekly_remain=$(echo "$mm_data" | jq -r '.weekly_remain // 0')
                weekly_total=$(echo "$mm_data" | jq -r '.weekly_total // 0')

                # Show 5h interval remaining
                if [ "$interval_total" -gt 0 ]; then
                    interval_used=$(( interval_total - interval_remain ))
                    interval_pct=$(( interval_used * 100 / interval_total ))
                    interval_color=$(usage_color "$interval_pct")
                    out+="${sep}${white}5h${reset} ${interval_color}${interval_remain}/${interval_total}${reset}"
                fi

                # Show weekly remaining
                if [ "$weekly_total" -gt 0 ]; then
                    weekly_used=$(( weekly_total - weekly_remain ))
                    weekly_pct=$(( weekly_used * 100 / weekly_total ))
                    weekly_color=$(usage_color "$weekly_pct")
                    out+="${sep}${white}7d${reset} ${weekly_color}${weekly_remain}/${weekly_total}${reset}"
                fi
            else
                out+="${sep}${blue}MiniMax${reset} ${dim}-${reset}"
            fi
        else
            out+="${sep}${blue}MiniMax${reset} ${dim}no key${reset}"
        fi
        ;;
    anthropic)
        # Built-in rate limits from Claude Code JSON
        builtin_five_hour_pct=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
        builtin_seven_day_pct=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

        if [ -n "$builtin_five_hour_pct" ]; then
            five_hour_pct=$(printf "%.0f" "$builtin_five_hour_pct")
            five_hour_color=$(usage_color "$five_hour_pct")
            out+="${sep}${white}5h${reset} ${five_hour_color}${five_hour_pct}%${reset}"
        fi

        if [ -n "$builtin_seven_day_pct" ]; then
            seven_day_pct=$(printf "%.0f" "$builtin_seven_day_pct")
            seven_day_color=$(usage_color "$seven_day_pct")
            out+="${sep}${white}7d${reset} ${seven_day_color}${seven_day_pct}%${reset}"
        fi
        ;;
    openai)
        out+="${sep}${green}OpenAI${reset} ${dim}(configure API key)${reset}"
        ;;
    *)
        out+="${sep}${dim}Balance${reset}"
        ;;
esac

# Output
printf "%b" "$out"
exit 0
