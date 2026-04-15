#!/bin/bash

################################################################################
# LDAP User Management Script
#
# Provides interactive CLI for common LDAP user and group operations.
# Handles user creation, deletion, group membership, password resets, and
# directory listing with proper error checking and logging.
#
# Usage: bash user-management.sh <command> [options]
#        bash user-management.sh add|delete|add-to-group|remove-from-group|
#                                reset-password|list-users|list-groups
#
# Author: Dominic Taylor
# Date: 2026-04-15
################################################################################

set -euo pipefail

# Configuration
readonly SCRIPT_NAME="$(basename "$0")"
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly LOG_DIR="/var/log/ldap-management"
readonly LOG_FILE="${LOG_DIR}/user-management.log"

# LDAP Configuration
readonly LDAP_URI="${LDAP_URI:-ldap://localhost:389}"
readonly LDAP_BASE_DN="${LDAP_BASE_DN:-dc=enterprise,dc=local}"
readonly LDAP_ADMIN_DN="${LDAP_ADMIN_DN:-cn=admin,dc=enterprise,dc=local}"
readonly LDAP_ADMIN_PW="${LDAP_ADMIN_PW:-adminPassword123}"
readonly LDAP_USERS_OU="ou=users,${LDAP_BASE_DN}"
readonly LDAP_GROUPS_OU="ou=groups,${LDAP_BASE_DN}"

# Color codes for output
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly NC='\033[0m' # No Color

################################################################################
# Utility Functions
################################################################################

# Initialize logging
initialize_logging() {
    if [[ ! -d "${LOG_DIR}" ]]; then
        mkdir -p "${LOG_DIR}"
        chmod 750 "${LOG_DIR}"
    fi
    touch "${LOG_FILE}"
    chmod 640 "${LOG_FILE}"
}

# Log messages to file and optionally to stdout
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

# Print colored header
print_header() {
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}"
}

# Validate LDAP connectivity
check_ldap_connection() {
    if ! ldapwhoami -x -H "${LDAP_URI}" -D "${LDAP_ADMIN_DN}" \
        -w "${LDAP_ADMIN_PW}" &>/dev/null; then
        log ERROR "Cannot connect to LDAP server at ${LDAP_URI}"
        log ERROR "Please verify LDAP server is running and credentials are correct"
        exit 1
    fi
}

# Generate next available UID
get_next_uid() {
    local max_uid
    max_uid=$(ldapsearch -x -H "${LDAP_URI}" \
        -b "${LDAP_USERS_OU}" \
        -D "${LDAP_ADMIN_DN}" \
        -w "${LDAP_ADMIN_PW}" \
        "uidNumber=*" uidNumber | \
        grep "uidNumber:" | \
        awk '{print $2}' | \
        sort -n | \
        tail -1)

    if [[ -z "${max_uid}" ]]; then
        echo "2001"
    else
        echo $((max_uid + 1))
    fi
}

# Generate next available GID
get_next_gid() {
    local max_gid
    max_gid=$(ldapsearch -x -H "${LDAP_URI}" \
        -b "${LDAP_GROUPS_OU}" \
        -D "${LDAP_ADMIN_DN}" \
        -w "${LDAP_ADMIN_PW}" \
        "gidNumber=*" gidNumber | \
        grep "gidNumber:" | \
        awk '{print $2}' | \
        sort -n | \
        tail -1)

    if [[ -z "${max_gid}" ]]; then
        echo "3000"
    else
        echo $((max_gid + 1))
    fi
}

# Validate username format
validate_username() {
    local username="$1"

    if [[ ! "${username}" =~ ^[a-z][a-z0-9._-]*$ ]]; then
        log ERROR "Invalid username format. Use lowercase letters, numbers, dots, hyphens, underscores."
        return 1
    fi

    if [[ ${#username} -gt 32 ]]; then
        log ERROR "Username too long (max 32 characters)"
        return 1
    fi

    return 0
}

# Check if user exists
user_exists() {
    local uid="$1"

    if ldapsearch -x -H "${LDAP_URI}" \
        -b "${LDAP_USERS_OU}" \
        -D "${LDAP_ADMIN_DN}" \
        -w "${LDAP_ADMIN_PW}" \
        "uid=${uid}" uid &>/dev/null; then
        return 0
    else
        return 1
    fi
}

# Check if group exists
group_exists() {
    local group_name="$1"

    if ldapsearch -x -H "${LDAP_URI}" \
        -b "${LDAP_GROUPS_OU}" \
        -D "${LDAP_ADMIN_DN}" \
        -w "${LDAP_ADMIN_PW}" \
        "cn=${group_name}" cn &>/dev/null; then
        return 0
    else
        return 1
    fi
}

################################################################################
# User Management Functions
################################################################################

# Add a new user (interactive)
add_user() {
    print_header "Add New LDAP User"

    local uid cn sn gn mail department phone mobile
    local uid_num gid_num home_dir

    # Collect user information
    read -p "Username (uid): " uid
    validate_username "${uid}" || return 1

    if user_exists "${uid}"; then
        log ERROR "User '${uid}' already exists"
        return 1
    fi

    read -p "First name: " gn
    read -p "Last name: " sn
    cn="${gn} ${sn}"

    read -p "Email address: " mail
    read -p "Department (it/hr/finance/operations): " department
    read -p "Phone number [optional]: " phone
    read -p "Mobile number [optional]: " mobile

    # Generate automatic IDs
    uid_num=$(get_next_uid)
    gid_num=${uid_num}  # Primary GID matches UID
    home_dir="/home/${uid}"

    log INFO "Creating user: uid=${uid}, uidNumber=${uid_num}"

    # Generate password hash
    local password_hash
    read -sp "Password: " password
    echo ""
    password_hash=$(slappasswd -h '{CRYPT}' -s "${password}")

    # Create LDIF entry
    local ldif_entry
    ldif_entry=$(cat <<EOF
dn: uid=${uid},${LDAP_USERS_OU}
objectClass: top
objectClass: person
objectClass: organizationalPerson
objectClass: inetOrgPerson
objectClass: posixAccount
objectClass: shadowAccount
uid: ${uid}
cn: ${cn}
sn: ${sn}
givenName: ${gn}
mail: ${mail}
department: ${department}
telephoneNumber: ${phone}
mobile: ${mobile}
uidNumber: ${uid_num}
gidNumber: ${gid_num}
homeDirectory: ${home_dir}
loginShell: /bin/bash
userPassword: ${password_hash}
shadowMax: 90
shadowMin: 1
shadowWarning: 7
shadowInactive: 30
shadowLastChange: $(date +%s | awk '{print int($1 / 86400)}')
EOF
    )

    # Add to LDAP
    if echo "${ldif_entry}" | ldapadd -x -H "${LDAP_URI}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" &>/dev/null; then
        log SUCCESS "User '${uid}' created successfully"
        log INFO "UID: ${uid_num}, GID: ${gid_num}, Home: ${home_dir}"

        # Add to default groups
        add_user_to_group "${uid}" "all-users"

        echo ""
        echo "User created with:"
        echo "  Username: ${uid}"
        echo "  Full Name: ${cn}"
        echo "  Email: ${mail}"
        echo "  UID/GID: ${uid_num}/${gid_num}"
        echo "  Home Directory: ${home_dir}"
        return 0
    else
        log ERROR "Failed to create user '${uid}'"
        return 1
    fi
}

# Delete a user
delete_user() {
    print_header "Delete LDAP User"

    local uid
    read -p "Username to delete (uid): " uid

    if ! user_exists "${uid}"; then
        log ERROR "User '${uid}' does not exist"
        return 1
    fi

    # Confirm deletion
    read -p "Are you sure you want to delete user '${uid}'? (yes/no): " confirm
    if [[ "${confirm}" != "yes" ]]; then
        log INFO "User deletion cancelled"
        return 0
    fi

    log INFO "Deleting user: ${uid}"

    if ldapdelete -x -H "${LDAP_URI}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "uid=${uid},${LDAP_USERS_OU}" &>/dev/null; then
        log SUCCESS "User '${uid}' deleted successfully"
        return 0
    else
        log ERROR "Failed to delete user '${uid}'"
        return 1
    fi
}

# Reset user password
reset_password() {
    print_header "Reset User Password"

    local uid
    read -p "Username (uid): " uid

    if ! user_exists "${uid}"; then
        log ERROR "User '${uid}' does not exist"
        return 1
    fi

    local new_password
    read -sp "New password: " new_password
    echo ""
    read -sp "Confirm password: " new_password_confirm
    echo ""

    if [[ "${new_password}" != "${new_password_confirm}" ]]; then
        log ERROR "Passwords do not match"
        return 1
    fi

    if [[ ${#new_password} -lt 8 ]]; then
        log WARN "Password is less than 8 characters (minimum recommended length)"
    fi

    log INFO "Resetting password for user: ${uid}"

    if ldappasswd -x -H "${LDAP_URI}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        -s "${new_password}" \
        "uid=${uid},${LDAP_USERS_OU}" &>/dev/null; then
        log SUCCESS "Password for user '${uid}' reset successfully"
        return 0
    else
        log ERROR "Failed to reset password for user '${uid}'"
        return 1
    fi
}

# Add user to group
add_user_to_group() {
    local uid="$1"
    local group_name="$2"

    if [[ -z "${uid}" ]]; then
        print_header "Add User to Group"
        read -p "Username (uid): " uid
    fi

    if ! user_exists "${uid}"; then
        log ERROR "User '${uid}' does not exist"
        return 1
    fi

    if [[ -z "${group_name}" ]]; then
        read -p "Group name: " group_name
    fi

    if ! group_exists "${group_name}"; then
        log ERROR "Group '${group_name}' does not exist"
        return 1
    fi

    log INFO "Adding user '${uid}' to group '${group_name}'"

    # Create LDAP modification
    local ldap_mod
    ldap_mod=$(cat <<EOF
dn: cn=${group_name},${LDAP_GROUPS_OU}
changetype: modify
add: memberUid
memberUid: ${uid}
-
add: member
member: uid=${uid},${LDAP_USERS_OU}
EOF
    )

    if echo "${ldap_mod}" | ldapmodify -x -H "${LDAP_URI}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" &>/dev/null; then
        log SUCCESS "User '${uid}' added to group '${group_name}'"
        return 0
    else
        log ERROR "Failed to add user '${uid}' to group '${group_name}'"
        return 1
    fi
}

# Remove user from group
remove_user_from_group() {
    print_header "Remove User from Group"

    local uid
    read -p "Username (uid): " uid

    if ! user_exists "${uid}"; then
        log ERROR "User '${uid}' does not exist"
        return 1
    fi

    local group_name
    read -p "Group name: " group_name

    if ! group_exists "${group_name}"; then
        log ERROR "Group '${group_name}' does not exist"
        return 1
    fi

    log INFO "Removing user '${uid}' from group '${group_name}'"

    # Create LDAP modification
    local ldap_mod
    ldap_mod=$(cat <<EOF
dn: cn=${group_name},${LDAP_GROUPS_OU}
changetype: modify
delete: memberUid
memberUid: ${uid}
-
delete: member
member: uid=${uid},${LDAP_USERS_OU}
EOF
    )

    if echo "${ldap_mod}" | ldapmodify -x -H "${LDAP_URI}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" &>/dev/null; then
        log SUCCESS "User '${uid}' removed from group '${group_name}'"
        return 0
    else
        log ERROR "Failed to remove user '${uid}' from group '${group_name}'"
        return 1
    fi
}

# List all users
list_users() {
    print_header "List All LDAP Users"

    log INFO "Querying users from ${LDAP_USERS_OU}"

    ldapsearch -x -H "${LDAP_URI}" \
        -b "${LDAP_USERS_OU}" \
        -D "${LDAP_ADMIN_DN}" \
        -w "${LDAP_ADMIN_PW}" \
        "objectClass=posixAccount" \
        uid cn mail uidNumber department | \
        grep -E "^(uid|cn|mail|uidNumber|department):" | \
        awk '
            /^uid:/ { uid=$2; next }
            /^cn:/ { cn=$0; gsub(/^cn: /, "", cn); next }
            /^mail:/ { mail=$2; next }
            /^uidNumber:/ { uid_num=$2; next }
            /^department:/ { dept=$2;
                printf "%-20s %-30s %-25s %-8s %-15s\n", uid, cn, mail, uid_num, dept;
                uid=""; cn=""; mail=""; uid_num=""; dept="";
                next }
        ' | sort
}

# List all groups
list_groups() {
    print_header "List All LDAP Groups"

    log INFO "Querying groups from ${LDAP_GROUPS_OU}"

    ldapsearch -x -H "${LDAP_URI}" \
        -b "${LDAP_GROUPS_OU}" \
        -D "${LDAP_ADMIN_DN}" \
        -w "${LDAP_ADMIN_PW}" \
        "objectClass=posixGroup" \
        cn gidNumber description | \
        grep -E "^(cn|gidNumber|description):" | \
        awk '
            /^cn:/ { cn=$2; next }
            /^gidNumber:/ { gid=$2; next }
            /^description:/ { desc=$0; gsub(/^description: /, "", desc);
                printf "%-30s %-8s %-40s\n", cn, gid, desc;
                cn=""; gid=""; desc="";
                next }
        ' | sort
}

################################################################################
# Main Function
################################################################################

main() {
    local command="${1:-}"

    # Initialize
    initialize_logging

    # Check LDAP connectivity
    check_ldap_connection || exit 1

    case "${command}" in
        add)
            add_user
            ;;
        delete)
            delete_user
            ;;
        add-to-group)
            add_user_to_group "" ""
            ;;
        remove-from-group)
            remove_user_from_group
            ;;
        reset-password)
            reset_password
            ;;
        list-users)
            list_users
            ;;
        list-groups)
            list_groups
            ;;
        *)
            echo "LDAP User Management Script"
            echo ""
            echo "Usage: ${SCRIPT_NAME} <command> [options]"
            echo ""
            echo "Commands:"
            echo "  add                    - Add a new user interactively"
            echo "  delete                 - Delete an existing user"
            echo "  add-to-group           - Add user to a group"
            echo "  remove-from-group      - Remove user from a group"
            echo "  reset-password         - Reset user password"
            echo "  list-users             - List all users"
            echo "  list-groups            - List all groups"
            echo ""
            echo "Environment Variables:"
            echo "  LDAP_URI               - LDAP server URI (default: ldap://localhost:389)"
            echo "  LDAP_BASE_DN           - Base DN (default: dc=enterprise,dc=local)"
            echo "  LDAP_ADMIN_DN          - Admin DN (default: cn=admin,dc=enterprise,dc=local)"
            echo "  LDAP_ADMIN_PW          - Admin password (default: adminPassword123)"
            echo ""
            echo "Log file: ${LOG_FILE}"
            exit 1
            ;;
    esac
}

# Run main function
main "$@"
