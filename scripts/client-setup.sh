#!/bin/bash

################################################################################
# LDAP Client Setup Script
#
# Configures a Linux client system for LDAP authentication. Sets up NSS
# (Name Service Switch) and PAM (Pluggable Authentication Modules) to use
# LDAP for user/group lookups and authentication.
#
# Prerequisites:
#   - Root or sudo access
#   - Linux system (Ubuntu/Debian or RHEL/CentOS)
#   - LDAP server running and accessible
#
# Usage: sudo bash client-setup.sh
#
# Author: Dominic Taylor
# Date: 2026-04-15
################################################################################

set -euo pipefail

# Color codes
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly NC='\033[0m'

# Detect OS
detect_os() {
    if [[ -f /etc/os-release ]]; then
        source /etc/os-release
        OS="${ID}"
        OS_VERSION="${VERSION_ID}"
    else
        echo -e "${RED}Cannot detect OS${NC}"
        exit 1
    fi
}

# Log functions
log_info() {
    echo -e "${BLUE}[INFO]${NC} $*"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $*"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $*" >&2
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $*"
}

# Check if running as root
check_root() {
    if [[ $EUID -ne 0 ]]; then
        log_error "This script must be run as root (use: sudo bash $0)"
        exit 1
    fi
}

# Print header
print_header() {
    echo ""
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}"
}

################################################################################
# LDAP Configuration Functions
################################################################################

# Prompt for LDAP server details
get_ldap_config() {
    print_header "LDAP Configuration"

    echo ""
    echo "Enter LDAP server connection details:"
    echo ""

    read -p "LDAP Server Hostname/IP [ldap.enterprise.local]: " ldap_host
    ldap_host="${ldap_host:-ldap.enterprise.local}"

    read -p "LDAP Server Port [389]: " ldap_port
    ldap_port="${ldap_port:-389}"

    read -p "Base DN [dc=enterprise,dc=local]: " ldap_base_dn
    ldap_base_dn="${ldap_base_dn:-dc=enterprise,dc=local}"

    echo ""
    echo "For authentication, you can use:"
    echo "  1) Direct bind (users authenticate with their DN)"
    echo "  2) Service account (LDAP client uses service account to look up users)"
    echo ""
    read -p "Use service account? (yes/no) [yes]: " use_service_account
    use_service_account="${use_service_account:-yes}"

    if [[ "${use_service_account}" == "yes" ]]; then
        read -p "Service account DN [cn=ldapuser,ou=systems,${ldap_base_dn}]: " ldap_bind_dn
        ldap_bind_dn="${ldap_bind_dn:-cn=ldapuser,ou=systems,${ldap_base_dn}}"

        read -sp "Service account password: " ldap_bind_pw
        echo ""
    else
        ldap_bind_dn=""
        ldap_bind_pw=""
        log_info "Using direct bind (no service account)"
    fi

    log_success "LDAP configuration captured"
}

# Test LDAP connectivity
test_ldap_connection() {
    print_header "Testing LDAP Connection"

    log_info "Testing connection to ${ldap_host}:${ldap_port}..."

    if ! timeout 5 bash -c "echo > /dev/tcp/${ldap_host}/${ldap_port}" 2>/dev/null; then
        log_error "Cannot connect to LDAP server at ${ldap_host}:${ldap_port}"
        log_error "Please verify the server is running and accessible"
        return 1
    fi

    log_info "Port connectivity verified"

    # Test LDAP search
    if [[ -n "${ldap_bind_dn}" ]]; then
        if ! ldapsearch -x -H "ldap://${ldap_host}:${ldap_port}" \
            -D "${ldap_bind_dn}" -w "${ldap_bind_pw}" \
            -b "${ldap_base_dn}" -s base "objectClass=*" &>/dev/null; then
            log_error "LDAP search failed. Check credentials and base DN."
            return 1
        fi
    else
        if ! ldapsearch -x -H "ldap://${ldap_host}:${ldap_port}" \
            -b "${ldap_base_dn}" -s base "objectClass=*" &>/dev/null; then
            log_error "LDAP search failed. Check base DN."
            return 1
        fi
    fi

    log_success "LDAP connection and authentication successful"
    return 0
}

################################################################################
# Installation Functions
################################################################################

# Install required packages for Ubuntu/Debian
install_ubuntu_packages() {
    log_info "Installing LDAP client packages for Ubuntu/Debian..."

    # Update package list
    apt-get update -qq

    # Install packages
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
        libnss-ldap \
        libpam-ldap \
        ldap-utils \
        nscd \
        libnss-ldapd \
        libpam-ldapd

    log_success "Packages installed"
}

# Install required packages for RHEL/CentOS
install_rhel_packages() {
    log_info "Installing LDAP client packages for RHEL/CentOS..."

    yum install -y -q \
        nss-pam-ldapd \
        openldap-clients \
        nss-ldap

    log_success "Packages installed"
}

# Configure NSS (Name Service Switch)
configure_nsswitch() {
    print_header "Configuring NSS (Name Service Switch)"

    local nsswitch_file="/etc/nsswitch.conf"
    local nsswitch_backup="${nsswitch_file}.backup.$(date +%s)"

    # Backup original
    cp "${nsswitch_file}" "${nsswitch_backup}"
    log_info "Backed up ${nsswitch_file} to ${nsswitch_backup}"

    # Update nsswitch.conf
    sed -i 's/^passwd:.*/passwd:         files ldap/' "${nsswitch_file}"
    sed -i 's/^shadow:.*/shadow:         files ldap/' "${nsswitch_file}"
    sed -i 's/^group:.*/group:          files ldap/' "${nsswitch_file}"
    sed -i 's/^hosts:.*/hosts:          files dns/' "${nsswitch_file}"

    log_success "NSS configuration updated"
}

# Configure PAM (Pluggable Authentication Modules)
configure_pam() {
    print_header "Configuring PAM (Pluggable Authentication Modules)"

    # Ubuntu/Debian uses pam-auth-update
    if command -v pam-auth-update &>/dev/null; then
        log_info "Using pam-auth-update for PAM configuration"
        # This requires interactive selection, so we'll show instructions instead
        log_info "Run: sudo pam-auth-update --force"
        log_info "Select: LDAP Authentication, LDAP Password Updates, LDAP Group Updates"
    else
        # Manual configuration for other systems
        log_info "Configuring PAM manually..."

        # Configure common-auth
        if [[ -f /etc/pam.d/common-auth ]]; then
            cat > /etc/pam.d/common-auth <<'EOF'
# PAM configuration for authentication
auth [success=2 default=ignore]     pam_unix.so nullok_secure try_first_pass
auth [success=1 default=ignore]     pam_ldap.so use_authtok
auth requisite                      pam_deny.so
auth required                       pam_permit.so
auth optional                       pam_cap.so
auth required                       pam_env.so
EOF
        fi

        # Configure common-password
        if [[ -f /etc/pam.d/common-password ]]; then
            cat > /etc/pam.d/common-password <<'EOF'
# PAM configuration for password changes
password [success=1 default=ignore]     pam_unix.so obscure use_authtok try_first_pass yescrypt
password [success=1 default=ignore]     pam_ldap.so use_authtok try_first_pass
password requisite                      pam_deny.so
password required                       pam_permit.so
EOF
        fi

        log_success "PAM configuration updated"
    fi
}

# Configure LDAP client settings
configure_ldap_client() {
    print_header "Configuring LDAP Client Settings"

    # Determine correct ldap.conf location
    local ldap_conf="/etc/ldap/ldap.conf"
    if [[ ! -f "${ldap_conf}" ]]; then
        ldap_conf="/etc/ldap.conf"
    fi

    local ldap_conf_backup="${ldap_conf}.backup.$(date +%s)"
    cp "${ldap_conf}" "${ldap_conf_backup}"
    log_info "Backed up ${ldap_conf}"

    # Create new ldap.conf
    cat > "${ldap_conf}" <<EOF
# LDAP Configuration for Linux Client

# Server connection
uri ldap://${ldap_host}:${ldap_port}
base ${ldap_base_dn}

# Bind credentials (if using service account)
EOF

    if [[ -n "${ldap_bind_dn}" ]]; then
        cat >> "${ldap_conf}" <<EOF
binddn ${ldap_bind_dn}
bindpw ${ldap_bind_pw}
EOF
    fi

    cat >> "${ldap_conf}" <<EOF

# Connection options
timelimit 30
bind_timelimit 30
idle_timelimit 3600
pagesize 1000

# SSL/TLS (optional)
# Uncomment to enforce TLS
# ssl start_tls
# tls_checkpeer no
# tls_cacertdir /etc/ssl/certs

# LDAP search options
scope sub
deref never
EOF

    chmod 644 "${ldap_conf}"
    log_success "LDAP client configuration created"
}

# Configure nss-ldapd
configure_nslcd() {
    print_header "Configuring nss-ldapd"

    local nslcd_conf="/etc/nslcd.conf"

    if [[ ! -f "${nslcd_conf}" ]]; then
        log_warn "nslcd.conf not found, creating..."
        touch "${nslcd_conf}"
    fi

    local nslcd_backup="${nslcd_conf}.backup.$(date +%s)"
    cp "${nslcd_conf}" "${nslcd_backup}"

    cat > "${nslcd_conf}" <<EOF
# nss-ldapd configuration

# Server connection
uri ldap://${ldap_host}:${ldap_port}
base ${ldap_base_dn}

# Bind credentials (if using service account)
EOF

    if [[ -n "${ldap_bind_dn}" ]]; then
        cat >> "${nslcd_conf}" <<EOF
binddn ${ldap_bind_dn}
bindpw ${ldap_bind_pw}
EOF
    fi

    cat >> "${nslcd_conf}" <<EOF

# Connection options
timelimit 30
idle_timelimit 3600

# SSL/TLS (optional)
# ssl start_tls
# tls_checkpeer no
# tls_cacertdir /etc/ssl/certs

# LDAP search options
scope sub
deref never

# User and group filters
filter passwd (&(objectClass=posixAccount)(uid=*))
filter group (&(objectClass=posixGroup)(cn=*))
filter shadow (&(objectClass=shadowAccount)(uid=*))
map passwd homeDirectory homeDirectory
map passwd loginShell loginShell
map shadow shadowLastChange shadowLastChange
EOF

    chmod 600 "${nslcd_conf}"
    chown nslcd:nslcd "${nslcd_conf}" 2>/dev/null || true

    log_success "nslcd configuration created"
}

# Configure home directory creation
configure_pam_mkhomedir() {
    print_header "Configuring Automatic Home Directory Creation"

    # Check if pam_mkhomedir is available
    if [[ ! -f /lib/*/security/pam_mkhomedir.so ]] && \
       [[ ! -f /usr/lib/*/security/pam_mkhomedir.so ]]; then
        log_warn "pam_mkhomedir not found, skipping home directory auto-creation"
        return
    fi

    # Add pam_mkhomedir to common-session
    if grep -q "pam_mkhomedir" /etc/pam.d/common-session 2>/dev/null; then
        log_info "pam_mkhomedir already configured"
    else
        echo "session optional pam_mkhomedir.so umask=0077 skel=/etc/skel" >> /etc/pam.d/common-session
        log_success "Home directory auto-creation configured"
    fi
}

################################################################################
# Service Configuration
################################################################################

# Enable and start services
enable_services() {
    print_header "Enabling LDAP Services"

    # Enable NSS cache daemon
    if systemctl is-enabled nscd &>/dev/null; then
        log_info "nscd is already enabled"
    else
        log_info "Enabling nscd..."
        systemctl enable nscd
    fi

    # Start/restart nscd
    systemctl restart nscd
    log_success "nscd enabled and started"

    # Enable and start nslcd if available
    if systemctl list-unit-files | grep -q nslcd; then
        log_info "Enabling nslcd..."
        systemctl enable nslcd
        systemctl restart nslcd
        log_success "nslcd enabled and started"
    fi
}

################################################################################
# Testing Functions
################################################################################

# Test LDAP user lookup
test_user_lookup() {
    print_header "Testing User Lookup"

    log_info "Testing getent for users..."
    if getent passwd | grep -q "uid="; then
        log_success "User lookup working via getent"
        echo ""
        echo "Sample users from LDAP:"
        getent passwd | grep -E "^[a-z].*:/home/.*:/bin/" | head -5
    else
        log_warn "No users found in LDAP yet"
    fi
}

# Test LDAP group lookup
test_group_lookup() {
    print_header "Testing Group Lookup"

    log_info "Testing getent for groups..."
    if getent group | grep -q "^"; then
        log_success "Group lookup working via getent"
        echo ""
        echo "Sample groups from LDAP:"
        getent group | grep -E "^[a-z].*:.*:[0-9]" | head -5
    else
        log_warn "No groups found in LDAP yet"
    fi
}

# Test user authentication
test_user_auth() {
    print_header "Testing User Authentication"

    echo "To test user authentication, you can:"
    echo "  1. Try: sudo su - <username>  (requires user to have shell)"
    echo "  2. Try: ssh <username>@localhost"
    echo "  3. Check: ssh -l <username> localhost"
    echo ""
    log_info "Note: User must have a loginShell set and home directory must exist"
}

################################################################################
# Troubleshooting
################################################################################

# Verify configuration
verify_configuration() {
    print_header "Verifying Configuration"

    echo "1. Checking /etc/nsswitch.conf..."
    grep "^passwd:" /etc/nsswitch.conf
    grep "^group:" /etc/nsswitch.conf
    echo ""

    echo "2. Checking LDAP client configuration..."
    if [[ -f /etc/ldap/ldap.conf ]]; then
        grep "^uri\|^base" /etc/ldap/ldap.conf
    elif [[ -f /etc/ldap.conf ]]; then
        grep "^uri\|^base" /etc/ldap.conf
    fi
    echo ""

    echo "3. Checking PAM configuration..."
    if [[ -f /etc/pam.d/common-auth ]]; then
        grep "pam_ldap\|pam_unix" /etc/pam.d/common-auth | head -3
    fi
    echo ""

    log_success "Configuration verification complete"
}

################################################################################
# Main Function
################################################################################

main() {
    print_header "LDAP Client Configuration"

    check_root
    detect_os

    log_info "Detected OS: ${OS} ${OS_VERSION}"

    # Get LDAP configuration from user
    get_ldap_config

    # Test connection
    if ! test_ldap_connection; then
        log_error "LDAP connection test failed. Please verify server details."
        exit 1
    fi

    # Install packages
    case "${OS}" in
        ubuntu|debian)
            install_ubuntu_packages
            ;;
        rhel|centos|fedora)
            install_rhel_packages
            ;;
        *)
            log_error "Unsupported OS: ${OS}"
            exit 1
            ;;
    esac

    # Configure system
    configure_nsswitch
    configure_pam
    configure_ldap_client
    configure_nslcd 2>/dev/null || true
    configure_pam_mkhomedir
    enable_services

    # Verify configuration
    verify_configuration

    # Run tests
    test_user_lookup
    test_group_lookup
    test_user_auth

    print_header "Setup Complete"

    echo ""
    echo "LDAP client has been configured successfully!"
    echo ""
    echo "Next steps:"
    echo "  1. Verify users can be looked up: getent passwd <username>"
    echo "  2. Try to log in as an LDAP user"
    echo "  3. Check logs for issues: tail -f /var/log/syslog"
    echo "  4. Run diagnostics: ldapsearch -x -b '${ldap_base_dn}'"
    echo ""
    log_success "LDAP client setup complete"
}

# Run main function
main "$@"
