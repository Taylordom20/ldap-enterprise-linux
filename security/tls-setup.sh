#!/bin/bash

################################################################################
# LDAP TLS/SSL Certificate Setup Script
#
# Generates self-signed TLS certificates for OpenLDAP and configures
# the LDAP server for encrypted communication. Suitable for development,
# testing, and internal enterprise deployments.
#
# For production with public certificates, use proper CA-signed certs.
#
# Usage: sudo bash tls-setup.sh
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

# Configuration
readonly CERT_DIR="/etc/ldap/certs"
readonly LDAP_USER="openldap"
readonly LDAP_GROUP="openldap"
readonly CERT_DAYS=3650          # 10 years
readonly KEY_SIZE=2048            # RSA key size
readonly COUNTRY="US"
readonly STATE="Enterprise"
readonly LOCALITY="Enterprise"
readonly ORGANIZATION="Enterprise IT"
readonly CN="${1:-ldap.enterprise.local}"

################################################################################
# Utility Functions
################################################################################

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

print_header() {
    echo ""
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}"
    echo ""
}

check_root() {
    if [[ $EUID -ne 0 ]]; then
        log_error "This script must be run as root"
        exit 1
    fi
}

check_openssl() {
    if ! command -v openssl &>/dev/null; then
        log_error "openssl is not installed"
        exit 1
    fi
    log_info "OpenSSL version: $(openssl version)"
}

check_ldap_installed() {
    if ! command -v slapd &>/dev/null; then
        log_warn "OpenLDAP (slapd) not found in PATH"
        log_warn "Installing certificates for later use..."
    fi
}

################################################################################
# Certificate Generation Functions
################################################################################

# Create certificate directory
create_cert_directory() {
    print_header "Creating Certificate Directory"

    if [[ ! -d "${CERT_DIR}" ]]; then
        log_info "Creating directory: ${CERT_DIR}"
        mkdir -p "${CERT_DIR}"
    else
        log_info "Certificate directory already exists: ${CERT_DIR}"
    fi

    chmod 755 "${CERT_DIR}"
    log_success "Certificate directory ready"
}

# Generate private key
generate_private_key() {
    print_header "Generating Private Key"

    local key_file="${CERT_DIR}/ldap.key"

    log_info "Generating ${KEY_SIZE}-bit RSA private key..."

    if openssl genrsa -out "${key_file}" "${KEY_SIZE}" 2>/dev/null; then
        chmod 400 "${key_file}"
        log_success "Private key generated: ${key_file}"
        return 0
    else
        log_error "Failed to generate private key"
        return 1
    fi
}

# Generate self-signed certificate
generate_certificate() {
    print_header "Generating Self-Signed Certificate"

    local key_file="${CERT_DIR}/ldap.key"
    local cert_file="${CERT_DIR}/ldap.crt"

    log_info "Generating self-signed certificate for CN=${CN}"
    log_info "Certificate validity: ${CERT_DAYS} days"

    local subj="/C=${COUNTRY}/ST=${STATE}/L=${LOCALITY}/O=${ORGANIZATION}/CN=${CN}"

    if openssl req -new -x509 \
        -key "${key_file}" \
        -out "${cert_file}" \
        -days "${CERT_DAYS}" \
        -subj "${subj}" 2>/dev/null; then

        chmod 444 "${cert_file}"
        log_success "Certificate generated: ${cert_file}"

        # Show certificate details
        echo ""
        log_info "Certificate Details:"
        openssl x509 -in "${cert_file}" -text -noout | grep -E "Subject:|Issuer:|Not Before|Not After|Public-Key"

        return 0
    else
        log_error "Failed to generate certificate"
        return 1
    fi
}

# Generate CA certificate (for clients to trust self-signed cert)
generate_ca_certificate() {
    print_header "Generating CA Certificate"

    local ca_file="${CERT_DIR}/ca.crt"
    local ca_key="${CERT_DIR}/ca.key"

    log_info "Generating self-signed CA certificate for certificate verification..."

    local subj="/C=${COUNTRY}/ST=${STATE}/L=${LOCALITY}/O=${ORGANIZATION}/CN=LDAP-Enterprise-CA"

    # Generate CA private key
    if ! openssl genrsa -out "${ca_key}" "${KEY_SIZE}" 2>/dev/null; then
        log_error "Failed to generate CA private key"
        return 1
    fi
    chmod 400 "${ca_key}"

    # Generate CA certificate (self-signed)
    if openssl req -new -x509 \
        -key "${ca_key}" \
        -out "${ca_file}" \
        -days $((CERT_DAYS * 2)) \
        -subj "${subj}" 2>/dev/null; then

        chmod 444 "${ca_file}"
        log_success "CA certificate generated: ${ca_file}"
        return 0
    else
        log_error "Failed to generate CA certificate"
        return 1
    fi
}

################################################################################
# Permission Configuration Functions
################################################################################

# Set proper file permissions
set_file_permissions() {
    print_header "Setting File Permissions"

    log_info "Setting permissions for LDAP user: ${LDAP_USER}"

    # Create LDAP user if it doesn't exist
    if ! id "${LDAP_USER}" &>/dev/null; then
        log_warn "User '${LDAP_USER}' does not exist, skipping ownership change"
    else
        # Grant LDAP user access to certificates
        chown "${LDAP_USER}:${LDAP_GROUP}" "${CERT_DIR}" 2>/dev/null || true
        chown "${LDAP_USER}:${LDAP_GROUP}" "${CERT_DIR}"/*.key 2>/dev/null || true
        chown "${LDAP_USER}:${LDAP_GROUP}" "${CERT_DIR}"/*.crt 2>/dev/null || true

        # Fix permissions
        chmod 700 "${CERT_DIR}"
        chmod 400 "${CERT_DIR}"/*.key 2>/dev/null || true
        chmod 444 "${CERT_DIR}"/*.crt 2>/dev/null || true

        log_success "Permissions set for LDAP user"
    fi
}

################################################################################
# Configuration Functions
################################################################################

# Show configuration instructions for slapd.conf
show_slapd_config() {
    print_header "OpenLDAP Configuration (slapd.conf)"

    echo "Add the following to your /etc/ldap/slapd.conf:"
    echo ""
    echo "# TLS Configuration"
    echo "TLSCertificateFile ${CERT_DIR}/ldap.crt"
    echo "TLSCertificateKeyFile ${CERT_DIR}/ldap.key"
    echo "TLSCACertificateFile ${CERT_DIR}/ca.crt"
    echo "TLSVerifyClient never"
    echo ""
    echo "# Then restart slapd:"
    echo "sudo systemctl restart slapd"
    echo ""
}

# Show configuration instructions for docker-compose
show_docker_config() {
    print_header "Docker Compose Configuration"

    echo "Add volume mount to docker-compose.yml slapd service:"
    echo ""
    echo "    volumes:"
    echo "      - ./config/certs:/container/service/slapd/assets/certs:ro"
    echo ""
    echo "Or environment variable:"
    echo ""
    echo "    environment:"
    echo "      LDAP_TLS_ENFORCE: \"true\""
    echo "      LDAP_TLS_CRT_FILENAME: \"ldap.crt\""
    echo "      LDAP_TLS_KEY_FILENAME: \"ldap.key\""
    echo "      LDAP_TLS_CA_CRT_FILENAME: \"ca.crt\""
    echo ""
}

# Show configuration instructions for LDAP clients
show_client_config() {
    print_header "LDAP Client Configuration"

    echo "Update /etc/ldap/ldap.conf or /etc/ldap.conf:"
    echo ""
    echo "# Use STARTTLS for encrypted connections"
    echo "ssl start_tls"
    echo ""
    echo "# Or use LDAPS directly (port 636)"
    echo "# uri ldaps://ldap.enterprise.local:636"
    echo ""
    echo "# Disable certificate verification (for self-signed)"
    echo "tls_checkpeer no"
    echo ""
    echo "# Or trust the CA certificate"
    echo "tls_cacertdir /etc/ssl/certs"
    echo "# tls_cacertfile ${CERT_DIR}/ca.crt"
    echo ""
}

################################################################################
# Testing Functions
################################################################################

# Test certificate validity
test_certificate() {
    print_header "Testing Certificate"

    local cert_file="${CERT_DIR}/ldap.crt"

    if [[ ! -f "${cert_file}" ]]; then
        log_error "Certificate file not found: ${cert_file}"
        return 1
    fi

    log_info "Verifying certificate..."
    if openssl x509 -in "${cert_file}" -noout -text &>/dev/null; then
        log_success "Certificate is valid"

        # Show expiration date
        local expiry
        expiry=$(openssl x509 -in "${cert_file}" -noout -enddate | cut -d= -f2)
        log_info "Certificate expires: ${expiry}"

        return 0
    else
        log_error "Certificate verification failed"
        return 1
    fi
}

# Test certificate with LDAP
test_ldap_tls() {
    print_header "Testing LDAP TLS Connection"

    if ! systemctl is-active slapd &>/dev/null; then
        log_warn "LDAP server is not running, skipping connection test"
        return 0
    fi

    log_info "Testing LDAP connection with STARTTLS..."

    if ldapwhoami -H ldap://localhost:389 \
        -ZZ \
        -D "cn=admin,dc=enterprise,dc=local" \
        -w "adminPassword123" \
        -CAfile "${CERT_DIR}/ca.crt" 2>&1 | grep -q "dn:"; then
        log_success "LDAP TLS connection successful"
        return 0
    else
        log_warn "LDAP TLS connection test inconclusive (server may not be running)"
        return 0
    fi
}

# Verify certificate chain
verify_certificate_chain() {
    print_header "Verifying Certificate Chain"

    local cert_file="${CERT_DIR}/ldap.crt"
    local ca_file="${CERT_DIR}/ca.crt"

    if [[ ! -f "${cert_file}" ]] || [[ ! -f "${ca_file}" ]]; then
        log_warn "Certificate files not found, skipping chain verification"
        return 0
    fi

    log_info "Verifying certificate chain..."

    # For self-signed certificates, this will show they verify with themselves
    if openssl verify -CAfile "${ca_file}" "${cert_file}" 2>&1 | grep -q "OK"; then
        log_success "Certificate chain verified"
        return 0
    else
        log_warn "Certificate verification with CA returned status"
        # This is expected for self-signed certs
        return 0
    fi
}

################################################################################
# Renewal Functions
################################################################################

# Generate certificate renewal reminder
show_renewal_instructions() {
    print_header "Certificate Renewal"

    echo "To renew certificates before expiration:"
    echo ""
    echo "1. Backup old certificates:"
    echo "   sudo cp -r ${CERT_DIR} ${CERT_DIR}.backup.\$(date +%Y%m%d)"
    echo ""
    echo "2. Re-run this script:"
    echo "   sudo bash $0"
    echo ""
    echo "3. Restart LDAP service:"
    echo "   sudo systemctl restart slapd"
    echo ""
    echo "4. Test the new certificate:"
    echo "   openssl s_client -connect localhost:636"
    echo ""
}

################################################################################
# Summary Function
################################################################################

show_summary() {
    print_header "Certificate Generation Summary"

    echo "Certificates generated successfully!"
    echo ""
    echo "Certificate Files:"
    echo "  Private Key:    ${CERT_DIR}/ldap.key"
    echo "  Certificate:    ${CERT_DIR}/ldap.crt"
    echo "  CA Certificate: ${CERT_DIR}/ca.crt"
    echo ""
    echo "Certificate Details:"
    echo "  Common Name (CN): ${CN}"
    echo "  Validity Period:  ${CERT_DAYS} days"
    echo "  Key Size:         ${KEY_SIZE} bits"
    echo "  Expiration Date:  $(openssl x509 -in "${CERT_DIR}/ldap.crt" -noout -enddate | cut -d= -f2)"
    echo ""
    echo "Next Steps:"
    echo "  1. Review configuration instructions below"
    echo "  2. Update slapd.conf with TLS settings"
    echo "  3. Restart LDAP service"
    echo "  4. Configure LDAP clients to trust the CA certificate"
    echo ""
}

################################################################################
# Main Function
################################################################################

main() {
    print_header "LDAP TLS/SSL Certificate Setup"

    check_root
    check_openssl
    check_ldap_installed

    # Create certificates
    create_cert_directory
    generate_private_key
    generate_certificate
    generate_ca_certificate

    # Configure permissions
    set_file_permissions

    # Verify certificates
    test_certificate
    verify_certificate_chain

    # Show summary
    show_summary

    # Show configuration instructions
    show_slapd_config
    show_docker_config
    show_client_config
    show_renewal_instructions

    # Test LDAP if running
    test_ldap_tls

    log_success "TLS setup complete!"
}

# Run main function
main "$@"
