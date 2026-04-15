#!/bin/bash

################################################################################
# LDAP Health Check Script
#
# Performs comprehensive health checks on OpenLDAP deployment including:
# - Service status and availability
# - Database integrity and statistics
# - Connection counts and performance
# - Replication status (if configured)
# - Certificate validation (if TLS enabled)
# - Backup verification
#
# Usage: bash health-check.sh [--verbose] [--json]
#
# Author: Dominic Taylor
# Date: 2026-04-15
################################################################################

set -euo pipefail

# Configuration
readonly SCRIPT_NAME="$(basename "$0")"
readonly LDAP_URI="${LDAP_URI:-ldap://localhost:389}"
readonly LDAP_BASE_DN="${LDAP_BASE_DN:-dc=enterprise,dc=local}"
readonly LDAP_ADMIN_DN="${LDAP_ADMIN_DN:-cn=admin,dc=enterprise,dc=local}"
readonly LDAP_ADMIN_PW="${LDAP_ADMIN_PW:-adminPassword123}"

# Flags
VERBOSE="${1:---verbose}"
OUTPUT_FORMAT="text"
if [[ "${2:-}" == "--json" ]]; then
    OUTPUT_FORMAT="json"
fi

# Color codes
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly NC='\033[0m'

# Status tracking
HEALTH_CHECKS_PASSED=0
HEALTH_CHECKS_FAILED=0
HEALTH_CHECKS_WARNING=0

################################################################################
# Utility Functions
################################################################################

log_pass() {
    ((HEALTH_CHECKS_PASSED++))
    if [[ "${OUTPUT_FORMAT}" == "text" ]]; then
        echo -e "${GREEN}✓ PASS${NC} - $*"
    fi
}

log_fail() {
    ((HEALTH_CHECKS_FAILED++))
    if [[ "${OUTPUT_FORMAT}" == "text" ]]; then
        echo -e "${RED}✗ FAIL${NC} - $*" >&2
    fi
}

log_warn() {
    ((HEALTH_CHECKS_WARNING++))
    if [[ "${OUTPUT_FORMAT}" == "text" ]]; then
        echo -e "${YELLOW}⚠ WARN${NC} - $*" >&2
    fi
}

log_info() {
    if [[ "${OUTPUT_FORMAT}" == "text" ]]; then
        echo -e "${BLUE}[INFO]${NC} $*"
    fi
}

print_section() {
    if [[ "${OUTPUT_FORMAT}" == "text" ]]; then
        echo ""
        echo -e "${BLUE}=== $1 ===${NC}"
    fi
}

json_output() {
    cat <<EOF
{
  "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "hostname": "$(hostname)",
  "results": {
    "passed": ${HEALTH_CHECKS_PASSED},
    "failed": ${HEALTH_CHECKS_FAILED},
    "warnings": ${HEALTH_CHECKS_WARNING}
  },
  "status": $(if [[ ${HEALTH_CHECKS_FAILED} -eq 0 ]]; then echo '"healthy"'; else echo '"unhealthy"'; fi)
}
EOF
}

################################################################################
# Service Status Checks
################################################################################

check_service_running() {
    print_section "Service Status"

    if systemctl is-active slapd &>/dev/null; then
        log_pass "LDAP service (slapd) is running"
        return 0
    else
        log_fail "LDAP service (slapd) is not running"
        return 1
    fi
}

check_service_enabled() {
    if systemctl is-enabled slapd &>/dev/null; then
        log_pass "LDAP service (slapd) is enabled on boot"
    else
        log_warn "LDAP service (slapd) is not enabled on boot"
    fi
}

check_listening_ports() {
    # Check for listening LDAP ports
    if netstat -ltn 2>/dev/null | grep -q ":389 " || ss -ltn 2>/dev/null | grep -q ":389 "; then
        log_pass "LDAP port 389 (LDAP) is listening"
    else
        log_warn "LDAP port 389 is not listening"
    fi

    if netstat -ltn 2>/dev/null | grep -q ":636 " || ss -ltn 2>/dev/null | grep -q ":636 "; then
        log_pass "LDAP port 636 (LDAPS) is listening"
    else
        log_info "LDAP port 636 (LDAPS) is not listening (STARTTLS mode)"
    fi
}

################################################################################
# Database Status Checks
################################################################################

check_database_access() {
    print_section "Database Access"

    if ldapwhoami -x -H "${LDAP_URI}" -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" &>/dev/null; then
        log_pass "LDAP database is accessible and responding to queries"
    else
        log_fail "Cannot access LDAP database"
        return 1
    fi
}

check_directory_structure() {
    if ldapsearch -x -H "${LDAP_URI}" -b "${LDAP_BASE_DN}" -s base "objectClass=*" &>/dev/null; then
        log_pass "Directory structure is intact and queryable"
    else
        log_warn "Directory structure query failed"
    fi
}

check_entry_count() {
    local user_count
    local group_count
    local total_count

    user_count=$(ldapsearch -x -H "${LDAP_URI}" \
        -b "${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "objectClass=posixAccount" | grep -c "^dn:" || echo 0)

    group_count=$(ldapsearch -x -H "${LDAP_URI}" \
        -b "${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "objectClass=posixGroup" | grep -c "^dn:" || echo 0)

    total_count=$((user_count + group_count))

    log_info "Directory contains ${total_count} entries (${user_count} users, ${group_count} groups)"

    if [[ ${user_count} -gt 0 ]]; then
        log_pass "Directory contains user accounts (${user_count})"
    else
        log_warn "No user accounts found in directory"
    fi

    if [[ ${group_count} -gt 0 ]]; then
        log_pass "Directory contains groups (${group_count})"
    else
        log_warn "No groups found in directory"
    fi
}

check_database_integrity() {
    print_section "Database Integrity"

    # Check if slapd can start in test mode
    if slapd -Tt -f /etc/ldap/slapd.conf 2>&1 | grep -q "config OK" || \
       [[ $? -eq 0 ]]; then
        log_pass "Database test mode completed successfully"
    else
        log_warn "Database test mode returned warnings (may be normal)"
    fi
}

################################################################################
# Performance and Statistics
################################################################################

check_connection_count() {
    print_section "Connection Statistics"

    local conn_count
    conn_count=$(lsof -i :389 2>/dev/null | wc -l || echo "0")

    if [[ ${conn_count} -gt 1 ]]; then
        log_info "Active LDAP connections: $((conn_count - 1))"
        log_pass "LDAP accepting connections"
    else
        log_warn "No active LDAP connections detected"
    fi
}

check_disk_usage() {
    print_section "Disk Usage"

    if [[ -d /var/lib/ldap ]]; then
        local db_size
        db_size=$(du -sh /var/lib/ldap 2>/dev/null | awk '{print $1}')
        log_info "LDAP database size: ${db_size}"
        log_pass "Database directory accessible"
    else
        log_warn "LDAP database directory not found"
    fi

    # Check disk space
    local disk_free
    disk_free=$(df /var/lib/ldap 2>/dev/null | awk 'NR==2 {print $4/1024 "M"}' || echo "unknown")
    log_info "Free disk space: ${disk_free}"
}

check_memory_usage() {
    if systemctl is-active slapd &>/dev/null; then
        local slapd_pid
        slapd_pid=$(pgrep slapd | head -1)

        if [[ -n "${slapd_pid}" ]]; then
            local mem_usage
            mem_usage=$(ps aux | grep "[s]lapd" | awk '{print $6 "KB"}' || echo "unknown")
            log_info "SLAPD memory usage: ${mem_usage}"
        fi
    fi
}

################################################################################
# TLS/Security Checks
################################################################################

check_tls_certificate() {
    print_section "TLS/Security"

    if [[ -f /etc/ldap/certs/ldap.crt ]]; then
        local expiry_date
        local days_until_expiry

        expiry_date=$(openssl x509 -in /etc/ldap/certs/ldap.crt -noout -enddate 2>/dev/null | cut -d= -f2)

        if [[ -n "${expiry_date}" ]]; then
            local expiry_epoch
            expiry_epoch=$(date -d "${expiry_date}" +%s 2>/dev/null || echo 0)
            local current_epoch
            current_epoch=$(date +%s)

            days_until_expiry=$(( (expiry_epoch - current_epoch) / 86400 ))

            log_info "Certificate expiration date: ${expiry_date}"

            if [[ ${days_until_expiry} -gt 30 ]]; then
                log_pass "TLS certificate is valid (${days_until_expiry} days remaining)"
            elif [[ ${days_until_expiry} -gt 0 ]]; then
                log_warn "TLS certificate expiring soon (${days_until_expiry} days remaining)"
            else
                log_fail "TLS certificate has expired"
            fi
        fi
    else
        log_info "No TLS certificate found (may be using STARTTLS)"
    fi
}

check_tls_connection() {
    if ldapsearch -x -H ldap://localhost:389 -Z \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        -b "${LDAP_BASE_DN}" -s base "objectClass=*" &>/dev/null; then
        log_pass "STARTTLS connection successful"
    else
        log_warn "STARTTLS test inconclusive (may not be enabled)"
    fi
}

################################################################################
# Replication Checks (if configured)
################################################################################

check_replication_status() {
    print_section "Replication Status"

    # Check if replication is configured
    if ldapsearch -x -H "${LDAP_URI}" \
        -b "cn=config" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "objectClass=olcSyncRepl" &>/dev/null 2>&1; then

        log_info "Replication appears to be configured"

        # Try to check contextCSN
        if ldapsearch -x -H "${LDAP_URI}" \
            -b "${LDAP_BASE_DN}" \
            -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
            "contextCSN" &>/dev/null; then
            log_pass "Replication context is available"
        else
            log_warn "Could not query replication context"
        fi
    else
        log_info "Single-master configuration detected (no replication)"
    fi
}

################################################################################
# Backup Verification
################################################################################

check_backup_status() {
    print_section "Backup Status"

    if [[ -d ./ldap-backups ]]; then
        local backup_count
        backup_count=$(find ./ldap-backups -name "*.ldif" -type f 2>/dev/null | wc -l)

        if [[ ${backup_count} -gt 0 ]]; then
            local latest_backup
            latest_backup=$(find ./ldap-backups -name "*.ldif" -type f -printf '%T@ %p\n' | sort -rn | head -1 | cut -d' ' -f2-)
            local backup_age_days
            backup_age_days=$(find "${latest_backup}" -type f -printf '%T@ ' -quit | awk '{print int((systime()-$1)/86400)}')

            log_info "Latest backup: ${latest_backup##*/} (${backup_age_days} days old)"

            if [[ ${backup_age_days} -le 7 ]]; then
                log_pass "Recent backups available"
            else
                log_warn "Backups are older than 7 days"
            fi
        else
            log_warn "No backup files found"
        fi
    else
        log_info "Backup directory not found (backups may be stored elsewhere)"
    fi
}

################################################################################
# Summary and Output
################################################################################

print_summary() {
    if [[ "${OUTPUT_FORMAT}" == "text" ]]; then
        echo ""
        echo -e "${BLUE}=== Health Check Summary ===${NC}"
        echo "Passed:  ${GREEN}${HEALTH_CHECKS_PASSED}${NC}"
        echo "Failed:  ${RED}${HEALTH_CHECKS_FAILED}${NC}"
        echo "Warnings: ${YELLOW}${HEALTH_CHECKS_WARNING}${NC}"
        echo ""

        if [[ ${HEALTH_CHECKS_FAILED} -eq 0 ]]; then
            echo -e "${GREEN}✓ LDAP system is healthy${NC}"
            exit 0
        else
            echo -e "${RED}✗ LDAP system has issues that need attention${NC}"
            exit 1
        fi
    else
        json_output
    fi
}

################################################################################
# Main Execution
################################################################################

main() {
    if [[ "${OUTPUT_FORMAT}" == "text" ]]; then
        echo -e "${BLUE}========================================${NC}"
        echo -e "${BLUE}LDAP Health Check${NC}"
        echo -e "${BLUE}========================================${NC}"
    fi

    check_service_running || exit 1
    check_service_enabled
    check_listening_ports
    check_database_access || exit 1
    check_directory_structure
    check_entry_count
    check_database_integrity
    check_connection_count
    check_disk_usage
    check_memory_usage
    check_tls_certificate
    check_tls_connection
    check_replication_status
    check_backup_status

    print_summary
}

main "$@"
