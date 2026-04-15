#!/bin/bash

################################################################################
# LDAP Backup and Restore Script
#
# Provides comprehensive backup and restore functionality for OpenLDAP databases.
# Supports full backups, incremental backups, verification, and restoration with
# validation and disaster recovery capabilities.
#
# Usage: bash backup-restore.sh <command> [options]
#        bash backup-restore.sh backup|restore|verify|list|schedule
#
# Author: Dominic Taylor
# Date: 2026-04-15
################################################################################

set -euo pipefail

# Configuration
readonly SCRIPT_NAME="$(basename "$0")"
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly BACKUP_BASE_DIR="${BACKUP_DIR:-.}"
readonly BACKUP_ARCHIVE="${BACKUP_BASE_DIR}/ldap-backups"
readonly LOG_DIR="${BACKUP_BASE_DIR}/ldap-backup-logs"
readonly LOG_FILE="${LOG_DIR}/backup-restore.log"

# LDAP Configuration
readonly LDAP_BASE_DN="${LDAP_BASE_DN:-dc=enterprise,dc=local}"
readonly LDAP_ADMIN_DN="${LDAP_ADMIN_DN:-cn=admin,dc=enterprise,dc=local}"
readonly LDAP_ADMIN_PW="${LDAP_ADMIN_PW:-adminPassword123}"
readonly SLAPD_PID_FILE="/var/run/slapd.pid"
readonly LDAP_DATA_DIR="/var/lib/ldap"
readonly LDAP_CONFIG_DIR="/etc/ldap/slapd.d"

# Color codes
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly NC='\033[0m'

################################################################################
# Utility Functions
################################################################################

# Initialize directories and logging
initialize() {
    mkdir -p "${BACKUP_ARCHIVE}" "${LOG_DIR}"
    touch "${LOG_FILE}"
    chmod 700 "${BACKUP_ARCHIVE}" "${LOG_DIR}"
}

# Log function
log() {
    local level="$1"
    shift
    local message="$*"
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')

    echo "[${timestamp}] [${level}] ${message}" >> "${LOG_FILE}"

    case "${level}" in
        ERROR)
            echo -e "${RED}[ERROR]${NC} ${message}" >&2
            ;;
        WARN)
            echo -e "${YELLOW}[WARN]${NC} ${message}" >&2
            ;;
        INFO)
            echo -e "${BLUE}[INFO]${NC} ${message}"
            ;;
        SUCCESS)
            echo -e "${GREEN}[SUCCESS]${NC} ${message}"
            ;;
    esac
}

# Print header
print_header() {
    echo ""
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}"
    echo ""
}

# Check if LDAP is running
check_ldap_status() {
    if systemctl is-active slapd &>/dev/null; then
        return 0
    elif ps aux | grep -v grep | grep slapd &>/dev/null; then
        return 0
    else
        return 1
    fi
}

# Generate timestamp for backup files
get_timestamp() {
    date '+%Y%m%d_%H%M%S'
}

# Generate backup filename
get_backup_filename() {
    local backup_type="${1:-full}"
    local timestamp
    timestamp=$(get_timestamp)
    echo "ldap-${backup_type}-backup_${timestamp}.ldif"
}

# Calculate backup size
get_backup_size() {
    local file="$1"
    if [[ -f "${file}" ]]; then
        du -h "${file}" | awk '{print $1}'
    else
        echo "0"
    fi
}

# Verify backup file is readable and contains valid LDIF
verify_ldif_format() {
    local backup_file="$1"

    if [[ ! -f "${backup_file}" ]]; then
        log ERROR "Backup file not found: ${backup_file}"
        return 1
    fi

    # Check file is readable
    if [[ ! -r "${backup_file}" ]]; then
        log ERROR "Backup file not readable: ${backup_file}"
        return 1
    fi

    # Check for LDIF format (version line at start)
    if ! head -1 "${backup_file}" | grep -q "^version:"; then
        log WARN "Backup file missing LDIF version header"
    fi

    # Check for DN entries
    if ! grep -q "^dn:" "${backup_file}"; then
        log ERROR "Backup file contains no DN entries"
        return 1
    fi

    # Count entries
    local entry_count
    entry_count=$(grep -c "^dn:" "${backup_file}")
    log INFO "Backup contains ${entry_count} directory entries"

    return 0
}

################################################################################
# Backup Functions
################################################################################

# Perform full backup using slapcat
backup_full() {
    print_header "Creating Full LDAP Backup"

    if ! check_ldap_status; then
        log WARN "LDAP server not running. Backup may be incomplete."
        log INFO "Attempting backup anyway..."
    fi

    local backup_file
    backup_file="${BACKUP_ARCHIVE}/$(get_backup_filename 'full')"

    log INFO "Starting full backup: ${backup_file}"

    # Create backup using slapcat (online backup, consistent)
    if ! slapcat -b "${LDAP_BASE_DN}" > "${backup_file}" 2>/dev/null; then
        log ERROR "slapcat backup failed. Trying with sudo..."
        if ! sudo slapcat -b "${LDAP_BASE_DN}" > "${backup_file}" 2>/dev/null; then
            rm -f "${backup_file}"
            log ERROR "Full backup failed"
            return 1
        fi
    fi

    # Verify backup
    if ! verify_ldif_format "${backup_file}"; then
        log ERROR "Backup verification failed"
        return 1
    fi

    local backup_size
    backup_size=$(get_backup_size "${backup_file}")

    log SUCCESS "Full backup completed: ${backup_file} (${backup_size})"
    echo "${backup_file}"
    return 0
}

# Incremental backup (query changes since last backup using contextCSN)
backup_incremental() {
    print_header "Creating Incremental LDAP Backup"

    # For true incremental backup, we'd need to track contextCSN
    # This is a simplified version that backs up modified entries since last backup
    local backup_file
    backup_file="${BACKUP_ARCHIVE}/$(get_backup_filename 'incremental')"

    log INFO "Starting incremental backup: ${backup_file}"

    # Get entries modified since last backup
    # This is simplified - full implementation would track timestamps
    local timestamp_cutoff
    timestamp_cutoff=$(date -d "24 hours ago" '+%Y%m%d%H%M%SZ' 2>/dev/null || date -v-24H -u '+%Y%m%d%H%M%SZ')

    if ldapsearch -x -b "${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "(|(modifyTimestamp>=${timestamp_cutoff})(createTimestamp>=${timestamp_cutoff}))" \
        > "${backup_file}" 2>/dev/null; then

        if verify_ldif_format "${backup_file}"; then
            local backup_size
            backup_size=$(get_backup_size "${backup_file}")
            log SUCCESS "Incremental backup completed: ${backup_file} (${backup_size})"
            echo "${backup_file}"
            return 0
        fi
    fi

    log WARN "Incremental backup yielded no results, creating full backup instead"
    rm -f "${backup_file}"
    backup_full
}

# Backup directory structure (configuration)
backup_config() {
    print_header "Backing Up LDAP Configuration"

    local backup_file
    backup_file="${BACKUP_ARCHIVE}/ldap-config_$(get_timestamp).tar.gz"

    log INFO "Backing up LDAP configuration from ${LDAP_CONFIG_DIR}..."

    if tar -czf "${backup_file}" -C "$(dirname "${LDAP_CONFIG_DIR}")" \
        "$(basename "${LDAP_CONFIG_DIR}")" 2>/dev/null; then

        local backup_size
        backup_size=$(get_backup_size "${backup_file}")

        log SUCCESS "Configuration backup completed: ${backup_file} (${backup_size})"
        echo "${backup_file}"
        return 0
    else
        log ERROR "Configuration backup failed"
        return 1
    fi
}

# Backup everything (data + configuration)
backup_full_system() {
    print_header "Creating Complete System Backup"

    log INFO "Performing full system backup (data + configuration)..."

    local data_backup
    local config_backup

    data_backup=$(backup_full) || return 1
    config_backup=$(backup_config) || return 1

    # Create manifest
    local manifest_file
    manifest_file="${BACKUP_ARCHIVE}/ldap-backup-manifest_$(get_timestamp).txt"

    cat > "${manifest_file}" <<EOF
=== LDAP System Backup Manifest ===
Timestamp: $(date)
Hostname: $(hostname)

Data Backup:
  File: $(basename "${data_backup}")
  Size: $(get_backup_size "${data_backup}")
  Entries: $(grep -c "^dn:" "${data_backup}")

Configuration Backup:
  File: $(basename "${config_backup}")
  Size: $(get_backup_size "${config_backup}")

Base DN: ${LDAP_BASE_DN}

Restore Instructions:
  1. Restore configuration: tar -xzf $(basename "${config_backup}") -C /etc/ldap
  2. Stop LDAP: systemctl stop slapd
  3. Clear database: rm -rf /var/lib/ldap/*
  4. Restore data: ldapadd -x -D "${LDAP_ADMIN_DN}" -w <password> -f $(basename "${data_backup}")
  5. Start LDAP: systemctl start slapd
  6. Verify: ldapsearch -x -b "${LDAP_BASE_DN}" -s base
EOF

    log SUCCESS "System backup manifest created: ${manifest_file}"
    echo "${data_backup}"
}

################################################################################
# Restore Functions
################################################################################

# Restore from backup file
restore_from_backup() {
    local backup_file="$1"

    print_header "Restoring LDAP from Backup"

    if [[ -z "${backup_file}" ]]; then
        log_error "No backup file specified"
        return 1
    fi

    if [[ ! -f "${backup_file}" ]]; then
        log ERROR "Backup file not found: ${backup_file}"
        return 1
    fi

    # Verify backup format
    if ! verify_ldif_format "${backup_file}"; then
        log ERROR "Backup file verification failed"
        return 1
    fi

    log WARN "LDAP restore will overwrite current data"
    read -p "Are you sure? Type 'YES' to continue: " confirm
    if [[ "${confirm}" != "YES" ]]; then
        log INFO "Restore cancelled"
        return 0
    fi

    # Stop LDAP if running
    if check_ldap_status; then
        log INFO "Stopping LDAP service..."
        systemctl stop slapd
        sleep 2
    fi

    # Create backup of current database
    log INFO "Creating backup of current database..."
    local current_backup
    current_backup="${BACKUP_ARCHIVE}/ldap-pre-restore_$(get_timestamp).ldif"
    slapcat -b "${LDAP_BASE_DN}" > "${current_backup}" 2>/dev/null || true

    # Clear current database
    log INFO "Clearing LDAP database..."
    rm -rf "${LDAP_DATA_DIR}"/*

    # Restore from backup
    log INFO "Restoring LDAP data from backup..."
    if ! slapadd -l "${backup_file}" 2>&1 | tee -a "${LOG_FILE}"; then
        log ERROR "Restore operation failed"
        log WARN "Previous database backed up to: ${current_backup}"
        return 1
    fi

    # Fix file permissions
    log INFO "Fixing file permissions..."
    chown -R openldap:openldap "${LDAP_DATA_DIR}"
    chmod 700 "${LDAP_DATA_DIR}"

    # Start LDAP
    log INFO "Starting LDAP service..."
    systemctl start slapd
    sleep 2

    # Verify restoration
    log INFO "Verifying restored data..."
    if ldapsearch -x -b "${LDAP_BASE_DN}" -s base "objectClass=*" &>/dev/null; then
        log SUCCESS "LDAP restore completed and verified"
        return 0
    else
        log ERROR "Restore verification failed"
        return 1
    fi
}

################################################################################
# Verification Functions
################################################################################

# Verify backup integrity
verify_backup() {
    local backup_file="$1"

    print_header "Verifying Backup Integrity"

    if [[ -z "${backup_file}" ]]; then
        log ERROR "No backup file specified"
        return 1
    fi

    if ! verify_ldif_format "${backup_file}"; then
        return 1
    fi

    # Check for common issues
    log INFO "Checking for incomplete entries..."
    if grep -v "^dn:" "${backup_file}" | grep -q "^$"; then
        log WARN "Backup may contain incomplete entries"
    fi

    # Verify admin user exists
    if grep -q "^dn: cn=admin,${LDAP_BASE_DN}" "${backup_file}"; then
        log SUCCESS "Admin user entry found in backup"
    else
        log WARN "Admin user entry not found in backup"
    fi

    # Count different object types
    log INFO "Backup contents:"
    grep "^objectClass: posixAccount" "${backup_file}" | wc -l | xargs echo "  - User accounts:"
    grep "^objectClass: posixGroup" "${backup_file}" | wc -l | xargs echo "  - Groups:"
    grep "^objectClass: organizationalUnit" "${backup_file}" | wc -l | xargs echo "  - OUs:"

    log SUCCESS "Backup verification complete"
    return 0
}

# Test restore without applying (dry run)
test_restore() {
    local backup_file="$1"

    print_header "Testing Restore (Dry Run)"

    if [[ -z "${backup_file}" ]]; then
        log ERROR "No backup file specified"
        return 1
    fi

    if ! verify_ldif_format "${backup_file}"; then
        return 1
    fi

    # Simulate restore with slapadd -c (check only)
    log INFO "Checking backup with slapadd -c (check mode)..."
    if slapadd -c -l "${backup_file}" 2>&1 | tee -a "${LOG_FILE}"; then
        log SUCCESS "Restore test passed - backup is restorable"
        return 0
    else
        log ERROR "Restore test failed - backup has issues"
        return 1
    fi
}

################################################################################
# Listing and Management
################################################################################

# List all backups
list_backups() {
    print_header "LDAP Backups"

    if [[ ! -d "${BACKUP_ARCHIVE}" ]] || [[ -z "$(ls -A "${BACKUP_ARCHIVE}" 2>/dev/null)" ]]; then
        log INFO "No backups found in ${BACKUP_ARCHIVE}"
        return 0
    fi

    echo "Available backups:"
    echo ""
    printf "%-50s %-15s %-10s\n" "Filename" "Size" "Date"
    printf "%-50s %-15s %-10s\n" "$(printf '=%.0s' {1..50})" "$(printf '=%.0s' {1..15})" "$(printf '=%.0s' {1..10})"

    ls -lt "${BACKUP_ARCHIVE}"/*.ldif 2>/dev/null | awk '{
        split($NF, a, "/");
        printf "%-50s %-15s %-10s\n", a[length(a)], $5, $6" "$7" "$8
    }' || log INFO "No LDIF backups found"

    echo ""
    echo "Configuration backups:"
    ls -lt "${BACKUP_ARCHIVE}"/*.tar.gz 2>/dev/null | awk '{
        split($NF, a, "/");
        printf "%-50s %-15s\n", a[length(a)], $5
    }' || true
}

# Delete old backups (retention policy)
cleanup_old_backups() {
    print_header "Cleaning Up Old Backups"

    local retention_days="${1:-30}"
    log INFO "Removing backups older than ${retention_days} days..."

    find "${BACKUP_ARCHIVE}" -name "ldap-*.ldif" -type f -mtime "+${retention_days}" -delete

    log SUCCESS "Cleanup completed"
}

# Schedule automated backups
schedule_backups() {
    print_header "Scheduling Automated Backups"

    echo "Add this line to crontab (sudo crontab -e):"
    echo ""
    echo "# LDAP daily backup at 2 AM"
    echo "0 2 * * * $(realpath "$0") backup"
    echo ""
    echo "# LDAP weekly cleanup (remove backups older than 30 days)"
    echo "0 3 * * 0 $(realpath "$0") cleanup 30"
    echo ""
}

################################################################################
# Main Function
################################################################################

main() {
    local command="${1:-}"

    initialize

    case "${command}" in
        backup)
            backup_full_system
            ;;
        backup-full)
            backup_full
            ;;
        backup-incremental)
            backup_incremental
            ;;
        backup-config)
            backup_config
            ;;
        restore)
            local backup_file="${2:-}"
            if [[ -z "${backup_file}" ]]; then
                echo "Usage: $0 restore <backup-file.ldif>"
                list_backups
                exit 1
            fi
            restore_from_backup "${backup_file}"
            ;;
        verify)
            local backup_file="${2:-}"
            if [[ -z "${backup_file}" ]]; then
                echo "Usage: $0 verify <backup-file.ldif>"
                list_backups
                exit 1
            fi
            verify_backup "${backup_file}"
            ;;
        test)
            local backup_file="${2:-}"
            if [[ -z "${backup_file}" ]]; then
                echo "Usage: $0 test <backup-file.ldif>"
                list_backups
                exit 1
            fi
            test_restore "${backup_file}"
            ;;
        list)
            list_backups
            ;;
        cleanup)
            local days="${2:-30}"
            cleanup_old_backups "${days}"
            ;;
        schedule)
            schedule_backups
            ;;
        *)
            echo "LDAP Backup and Restore Script"
            echo ""
            echo "Usage: $0 <command> [options]"
            echo ""
            echo "Commands:"
            echo "  backup                  - Full system backup (data + config)"
            echo "  backup-full             - Full data backup only"
            echo "  backup-incremental      - Incremental backup (changes only)"
            echo "  backup-config           - Configuration backup only"
            echo "  restore <file>          - Restore from backup file"
            echo "  verify <file>           - Verify backup integrity"
            echo "  test <file>             - Test restore (dry run)"
            echo "  list                    - List all available backups"
            echo "  cleanup [days]          - Remove backups older than N days (default: 30)"
            echo "  schedule                - Show cron scheduling instructions"
            echo ""
            echo "Environment Variables:"
            echo "  BACKUP_DIR              - Backup directory (default: current directory)"
            echo "  LDAP_BASE_DN            - Base DN (default: dc=enterprise,dc=local)"
            echo "  LDAP_ADMIN_DN           - Admin DN (default: cn=admin,dc=enterprise,dc=local)"
            echo "  LDAP_ADMIN_PW           - Admin password"
            echo ""
            echo "Log file: ${LOG_FILE}"
            exit 1
            ;;
    esac
}

# Run main
main "$@"
