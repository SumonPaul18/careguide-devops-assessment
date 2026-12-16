#!/usr/bin/env bash
# shellcheck disable=SC2086,SC2154,SC2034
# =============================================================================
# Script: system_health.sh
# Purpose: Production server health monitoring
# Usage: ./system_health.sh [--disk 80] [--cpu 90] [--mem 85] [--json] [--help]
# Exit codes: 0=healthy, 1=warning, 2=critical
# =============================================================================

# Enable strict mode for better error handling
set -euo pipefail

# =============================================================================
# Default configuration (can be overridden via CLI flags)
# =============================================================================
DISK_THRESH=80
CPU_THRESH=90
MEM_THRESH=85
LOG_FILE="health_log.txt"
JSON_OUTPUT=false
MAX_LOG_SIZE=5242880  # 5MB limit for log rotation
KEEP_LOG_LINES=500

# =============================================================================
# Colors for terminal output
# =============================================================================
if [[ -t 1 ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    NC='\033[0m'
else
    RED='' GREEN='' YELLOW='' NC=''
fi

# =============================================================================
# Help function
# =============================================================================
show_help() {
    cat << 'HELP'
Usage: system_health.sh [OPTIONS]

Monitor system health (CPU, memory, disk) with configurable thresholds.

Options:
    --disk <int>    Disk usage threshold % (default: 80)
    --cpu <int>     CPU usage threshold % (default: 90)
    --mem <int>     Memory usage threshold % (default: 85)
    --log <path>    Log file path (default: health_log.txt)
    --json          Output in JSON format
    --help          Show this help

Exit codes:
    0   Healthy
    1   Warning (threshold exceeded)
    2   Critical

Examples:
    ./system_health.sh
    ./system_health.sh --disk 70 --cpu 80 --mem 75
    ./system_health.sh --json --disk 50
HELP
}

# =============================================================================
# Argument parsing
# =============================================================================
while [[ $# -gt 0 ]]; do
    case "$1" in
        --disk)
            [[ -z "${2:-}" ]] && { echo "Error: --disk requires value"; exit 2; }
            DISK_THRESH="$2"; shift 2 ;;
        --cpu)
            [[ -z "${2:-}" ]] && { echo "Error: --cpu requires value"; exit 2; }
            CPU_THRESH="$2"; shift 2 ;;
        --mem)
            [[ -z "${2:-}" ]] && { echo "Error: --mem requires value"; exit 2; }
            MEM_THRESH="$2"; shift 2 ;;
        --log)
            [[ -z "${2:-}" ]] && { echo "Error: --log requires value"; exit 2; }
            LOG_FILE="$2"; shift 2 ;;
        --json)
            JSON_OUTPUT=true; shift ;;
        --help|-h)
            show_help; exit 0 ;;
        *)
            echo -e "${RED}Error: Unknown option '$1'${NC}" >&2
            show_help
            exit 2 ;;
    esac
done

# =============================================================================
# Validation
# =============================================================================
validate_threshold() {
    local name="$1" value="$2"
    if ! [[ "$value" =~ ^[0-9]+$ ]] || [[ "$value" -lt 0 ]] || [[ "$value" -gt 100 ]]; then
        echo -e "${RED}Error: $name must be integer 0-100${NC}" >&2
        exit 2
    fi
}

validate_threshold "DISK_THRESH" "$DISK_THRESH"
validate_threshold "CPU_THRESH" "$CPU_THRESH"
validate_threshold "MEM_THRESH" "$MEM_THRESH"

# =============================================================================
# Collect metrics
# =============================================================================
TIMESTAMP="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
HOSTNAME="$(hostname)"

# CPU usage (1-second sample)
CPU_IDLE=$(top -bn1 | grep "Cpu(s)" | awk '{print $8}' | cut -d. -f1)
CPU_USAGE=$((100 - CPU_IDLE))

# Memory usage
read -r MEM_USED MEM_TOTAL MEM_USAGE < <(
    awk '/MemTotal/ {total=$2} /MemAvailable/ {avail=$2} END {
        used=total-avail;
        printf "%d %d %d\n", used/1024, total/1024, (used/total)*100
    }' /proc/meminfo
)

# Disk usage (find max usage among all mounted filesystems)
DISK_MAX=0
while IFS= read -r line; do
    usage=$(echo "$line" | awk '{print $5}' | tr -d '%')
    [[ "$usage" -gt "$DISK_MAX" ]] && DISK_MAX=$usage
done < <(df -h --output=pcent -x tmpfs -x devtmpfs -x squashfs 2>/dev/null | tail -n +2)

# Load average
LOAD_AVG="$(awk '{print $1, $2, $3}' /proc/loadavg)"

# Top 5 processes by memory consumption
TOP_PROCS="$(ps -eo pid,user,%mem,%cpu,comm --sort=-%mem 2>/dev/null | head -n 6 | tail -n 5)"

# =============================================================================
# Determine status and exit code
# =============================================================================
EXIT_CODE=0
STATUS="healthy"
WARNINGS=()

if [[ "$DISK_MAX" -ge "$DISK_THRESH" ]]; then
    WARNINGS+=("Disk ${DISK_MAX}% >= ${DISK_THRESH}%")
    [[ $EXIT_CODE -lt 1 ]] && EXIT_CODE=1
fi

if [[ "$CPU_USAGE" -ge "$CPU_THRESH" ]]; then
    WARNINGS+=("CPU ${CPU_USAGE}% >= ${CPU_THRESH}%")
    [[ $EXIT_CODE -lt 1 ]] && EXIT_CODE=1
fi

if [[ "$MEM_USAGE" -ge "$MEM_THRESH" ]]; then
    WARNINGS+=("Memory ${MEM_USAGE}% >= ${MEM_THRESH}%")
    [[ $EXIT_CODE -lt 1 ]] && EXIT_CODE=1
fi

# Critical status if any metric exceeds 95%
if [[ "$DISK_MAX" -ge 95 ]] || [[ "$CPU_USAGE" -ge 95 ]] || [[ "$MEM_USAGE" -ge 95 ]]; then
    STATUS="critical"
    EXIT_CODE=2
elif [[ ${#WARNINGS[@]} -gt 0 ]]; then
    STATUS="warning"
fi

# =============================================================================
# Output results
# =============================================================================
if [[ "$JSON_OUTPUT" == true ]]; then
    # Build JSON output manually to avoid jq dependency
    warnings_json="["
    for i in "${!WARNINGS[@]}"; do
        warnings_json+="\"${WARNINGS[$i]}\""
        [[ $i -lt $((${#WARNINGS[@]} - 1)) ]] && warnings_json+=","
    done
    warnings_json+="]"
    
    cat << JSON
{
  "timestamp": "${TIMESTAMP}",
  "hostname": "${HOSTNAME}",
  "status": "${STATUS}",
  "exit_code": ${EXIT_CODE},
  "metrics": {
    "cpu_percent": ${CPU_USAGE},
    "memory_used_mb": ${MEM_USED},
    "memory_total_mb": ${MEM_TOTAL},
    "memory_percent": ${MEM_USAGE},
    "disk_max_percent": ${DISK_MAX},
    "load_average": "${LOAD_AVG}"
  },
  "thresholds": {"disk": ${DISK_THRESH}, "cpu": ${CPU_THRESH}, "mem": ${MEM_THRESH}},
  "warnings": ${warnings_json}
}
JSON
else
    # Human-readable output
    echo -e "${GREEN}[$TIMESTAMP]${NC} ${HOSTNAME} | Status: ${YELLOW}${STATUS^^}${NC}"
    echo "  CPU:    ${CPU_USAGE}% (threshold: ${CPU_THRESH}%)"
    echo "  Memory: ${MEM_USAGE}% (${MEM_USED}/${MEM_TOTAL} MB) (threshold: ${MEM_THRESH}%)"
    echo "  Disk:   ${DISK_MAX}% max (threshold: ${DISK_THRESH}%)"
    echo "  Load:   ${LOAD_AVG}"
    echo "  Top 5 processes by memory:"
    echo "$TOP_PROCS" | sed 's/^/    /'
    
    if [[ ${#WARNINGS[@]} -gt 0 ]]; then
        echo -e "  ${YELLOW}Warnings:${NC}"
        for w in "${WARNINGS[@]}"; do
            echo -e "    ${YELLOW}[WARNING]${NC} $w"
        done
    fi
fi

# =============================================================================
# Log to file
# =============================================================================
{
    if [[ "$JSON_OUTPUT" == true ]]; then
        echo "{\"timestamp\":\"${TIMESTAMP}\",\"host\":\"${HOSTNAME}\",\"status\":\"${STATUS}\",\"cpu\":${CPU_USAGE},\"mem\":${MEM_USAGE},\"disk\":${DISK_MAX}}"
    else
        echo "[$TIMESTAMP] $HOSTNAME | $STATUS | CPU:${CPU_USAGE}% MEM:${MEM_USAGE}% DISK:${DISK_MAX}%"
    fi
} >> "$LOG_FILE" 2>/dev/null || true

# =============================================================================
# Log rotation to prevent disk fill-up
# =============================================================================
if [[ -f "$LOG_FILE" ]]; then
    log_size=$(stat -c%s "$LOG_FILE" 2>/dev/null || echo 0)
    if [[ "$log_size" -gt "$MAX_LOG_SIZE" ]]; then
        tail -n "$KEEP_LOG_LINES" "$LOG_FILE" > "${LOG_FILE}.tmp"
        mv "${LOG_FILE}.tmp" "$LOG_FILE"
    fi
fi

exit "$EXIT_CODE"