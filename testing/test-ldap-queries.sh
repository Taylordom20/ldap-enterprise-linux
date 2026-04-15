#!/bin/bash

################################################################################
# LDAP Query Testing Script
#
# Demonstrates common LDAP search operations, filter syntax, and testing
# procedures. Useful for troubleshooting and learning LDAP query patterns.
#
# Usage: bash test-ldap-queries.sh [--host HOST] [--port PORT]
#
# Author: Dominic Taylor
# Date: 2026-04-15
################################################################################

set -euo pipefail

# Configuration
readonly LDAP_HOST="${1:-localhost}"
readonly LDAP_PORT="${2:-389}"
readonly LDAP_URI="ldap://${LDAP_HOST}:${LDAP_PORT}"
readonly LDAP_BASE_DN="${LDAP_BASE_DN:-dc=enterprise,dc=local}"
readonly LDAP_ADMIN_DN="${LDAP_ADMIN_DN:-cn=admin,dc=enterprise,dc=local}"
readonly LDAP_ADMIN_PW="${LDAP_ADMIN_PW:-adminPassword123}"

# Color codes
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly NC='\033[0m'

TEST_COUNT=0
PASS_COUNT=0
FAIL_COUNT=0

################################################################################
# Utility Functions
################################################################################

print_header() {
    echo ""
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}"
}

print_section() {
    echo ""
    echo -e "${BLUE}--- $1 ---${NC}"
}

test_query() {
    local test_name="$1"
    local query="$2"
    local expected="${3:-}"

    ((TEST_COUNT++))

    echo ""
    echo -e "${YELLOW}Test ${TEST_COUNT}: ${test_name}${NC}"
    echo "Query: ${query}"
    echo ""

    if eval "${query}"; then
        echo ""
        echo -e "${GREEN}✓ Test passed${NC}"
        ((PASS_COUNT++))
    else
        echo ""
        echo -e "${RED}✗ Test failed${NC}"
        ((FAIL_COUNT++))
    fi
}

test_command() {
    local test_name="$1"
    shift
    local cmd=("$@")

    ((TEST_COUNT++))

    echo ""
    echo -e "${YELLOW}Test ${TEST_COUNT}: ${test_name}${NC}"
    echo "Command: ${cmd[*]}"
    echo ""

    if "${cmd[@]}"; then
        echo ""
        echo -e "${GREEN}✓ Test passed${NC}"
        ((PASS_COUNT++))
    else
        echo ""
        echo -e "${RED}✗ Test failed${NC}"
        ((FAIL_COUNT++))
    fi
}

################################################################################
# Basic Connectivity Tests
################################################################################

test_basic_connectivity() {
    print_section "Basic Connectivity Tests"

    # Test TCP connection
    test_command "TCP connection to LDAP server" \
        timeout 5 bash -c "echo > /dev/tcp/${LDAP_HOST}/${LDAP_PORT}"

    # Test LDAP bind
    test_command "Anonymous LDAP bind" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "${LDAP_BASE_DN}" -s base "objectClass=*"

    # Test authenticated bind
    test_command "Authenticated bind as admin" \
        ldapwhoami -x -H "${LDAP_URI}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}"
}

################################################################################
# User Search Tests
################################################################################

test_user_searches() {
    print_section "User Search Tests"

    # Search all users
    test_command "Search all users" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "objectClass=posixAccount"

    # Search by UID
    test_command "Search user by UID (jsmith)" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=users,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "uid=jsmith"

    # Search by CN
    test_command "Search user by common name" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=users,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "cn=John*"

    # Search by email
    test_command "Search user by email domain" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=users,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "mail=*@enterprise.local"

    # Complex filter: AND condition
    test_command "Search IT department users" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=users,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "(&(objectClass=posixAccount)(department=IT))"

    # Complex filter: OR condition
    test_command "Search admin or security team members" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=users,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "(|(cn=*Smith)(cn=*Lee))"
}

################################################################################
# Group Search Tests
################################################################################

test_group_searches() {
    print_section "Group Search Tests"

    # Search all groups
    test_command "Search all groups" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=groups,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "objectClass=posixGroup"

    # Search specific group
    test_command "Search developers group" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=groups,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "cn=developers"

    # Search groups by GID
    test_command "Search group by GID" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=groups,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "gidNumber=3010"

    # Search group members
    test_command "Search group with specific member" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=groups,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "(memberUid=alee)"

    # Search admin groups
    test_command "Search administrative groups" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=groups,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "(|(cn=admins)(cn=sudo*))"
}

################################################################################
# Organizational Structure Tests
################################################################################

test_organization_searches() {
    print_section "Organizational Structure Tests"

    # Search all OUs
    test_command "Search all organizational units" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "objectClass=organizationalUnit"

    # Search IT department
    test_command "Search IT department structure" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=it,ou=departments,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "objectClass=*"

    # Search users in specific OU
    test_command "Search users in IT department OU" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=departments,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "(|(ou=it)(cn=*Smith))"
}

################################################################################
# Attribute Tests
################################################################################

test_attribute_searches() {
    print_section "Attribute-Based Search Tests"

    # Search users with specific attributes
    test_command "Search users with shell attribute" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=users,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "loginShell=/bin/bash" \
        loginShell

    # Search users missing attributes
    test_command "Search users without phone number (NOT filter)" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=users,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "(!(telephoneNumber=*))"

    # Wildcard attribute search
    test_command "Search users with mail containing 'enterprise'" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=users,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "mail=*enterprise*"

    # Search by numeric attribute
    test_command "Search users with UID > 2004" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=users,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "(&(objectClass=posixAccount)(uidNumber>=2004))" \
        uidNumber
}

################################################################################
# Return Specific Attributes
################################################################################

test_attribute_selection() {
    print_section "Attribute Selection Tests"

    # Return only specific attributes
    test_command "Return only uid and mail attributes" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=users,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "objectClass=posixAccount" \
        uid mail

    # Return no attributes (DN only)
    test_command "Return DNs only (no attributes)" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=groups,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "objectClass=posixGroup" \
        1.1

    # Return all operational attributes
    test_command "Return operational attributes (create/modify timestamps)" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=users,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "uid=jsmith" \
        "+"
}

################################################################################
# Scope Tests
################################################################################

test_scope_options() {
    print_section "Search Scope Tests"

    # Base scope (exact entry)
    test_command "Base scope (exact entry only)" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "${LDAP_BASE_DN}" \
        -s base \
        "objectClass=*"

    # One-level scope (direct children)
    test_command "One-level scope (direct children)" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "${LDAP_BASE_DN}" \
        -s one \
        "objectClass=*"

    # Subtree scope (all descendants)
    test_command "Subtree scope (all descendants)" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=users,${LDAP_BASE_DN}" \
        -s sub \
        "objectClass=posixAccount"
}

################################################################################
# Authentication Tests
################################################################################

test_authentication() {
    print_section "Authentication Tests"

    # Test user password authentication
    test_command "User self-authentication (bind as user)" \
        ldapwhoami -x -H "${LDAP_URI}" \
        -D "uid=jsmith,ou=users,${LDAP_BASE_DN}" \
        -w "jsmith_actual_password" 2>/dev/null || true

    # Test group membership verification
    test_command "Verify user is in group" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "cn=admins,ou=groups,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "(memberUid=jsmith)"
}

################################################################################
# Performance Tests
################################################################################

test_performance() {
    print_section "Performance Tests"

    echo ""
    echo -e "${YELLOW}Performance Test 1: Large result set${NC}"
    echo "Query: Search all users"

    local start_time
    start_time=$(date +%s%N)

    local result_count
    result_count=$(ldapsearch -x -H "${LDAP_URI}" \
        -b "ou=users,${LDAP_BASE_DN}" \
        -D "${LDAP_ADMIN_DN}" -w "${LDAP_ADMIN_PW}" \
        "objectClass=posixAccount" | grep -c "^dn:" || echo 0)

    local end_time
    end_time=$(date +%s%N)
    local elapsed_ms=$(( (end_time - start_time) / 1000000 ))

    echo "Results: ${result_count} entries"
    echo "Time: ${elapsed_ms}ms"

    if [[ ${elapsed_ms} -lt 1000 ]]; then
        echo -e "${GREEN}✓ Performance acceptable${NC}"
        ((PASS_COUNT++))
    else
        echo -e "${YELLOW}⚠ Query took longer than expected${NC}"
    fi
}

################################################################################
# Diagnostic Tests
################################################################################

test_diagnostics() {
    print_section "Diagnostic Queries"

    # Check LDAP schema
    test_command "Check available object classes in schema" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "cn=schema,cn=config" \
        "objectClass=olcSchemaConfig" \
        olcObjectClasses 2>/dev/null || \
    ldapsearch -x -H "${LDAP_URI}" \
        -b "${LDAP_BASE_DN}" \
        -s base \
        "objectClass=*" 2>/dev/null || true

    # Check root DSE (Directory System Entry)
    test_command "Query Root DSE (server information)" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "" -s base \
        "objectClass=*"

    # List base DNs
    test_command "List directory naming contexts" \
        ldapsearch -x -H "${LDAP_URI}" \
        -b "" -s base \
        "namingContexts"
}

################################################################################
# Common Filter Examples
################################################################################

show_filter_examples() {
    print_header "LDAP Filter Syntax Examples"

    echo ""
    echo "Basic Filters:"
    echo "  uid=jsmith                     - Exact match"
    echo "  cn=John*                       - Wildcard (starts with)"
    echo "  mail=*@enterprise.local        - Wildcard (contains)"
    echo "  objectClass=posixAccount       - Object class match"
    echo ""
    echo "Comparison Filters:"
    echo "  uidNumber>=2000                - Greater than or equal"
    echo "  uidNumber<=2005                - Less than or equal"
    echo "  modifyTimestamp>=20240101000000Z - Date comparison"
    echo ""
    echo "Logical Operators:"
    echo "  (&(filter1)(filter2))          - AND (both conditions)"
    echo "  (|(filter1)(filter2))          - OR (either condition)"
    echo "  (!(filter))                    - NOT (negation)"
    echo ""
    echo "Complex Examples:"
    echo "  (&(objectClass=posixAccount)(uid=j*))     - AND condition"
    echo "  (|(cn=admin)(cn=root))                     - OR condition"
    echo "  (!(shadowExpire=*))                        - Users without expiration"
    echo "  (&(objectClass=posixGroup)(|(gidNumber<=100)(gidNumber>=3000)))"
    echo ""
}

################################################################################
# Summary
################################################################################

print_summary() {
    print_header "Test Summary"

    echo ""
    echo "Total Tests: ${TEST_COUNT}"
    echo -e "Passed: ${GREEN}${PASS_COUNT}${NC}"
    echo -e "Failed: ${RED}${FAIL_COUNT}${NC}"
    echo ""

    if [[ ${FAIL_COUNT} -eq 0 ]]; then
        echo -e "${GREEN}✓ All tests passed${NC}"
        exit 0
    else
        echo -e "${RED}✗ Some tests failed${NC}"
        exit 1
    fi
}

################################################################################
# Main Execution
################################################################################

main() {
    print_header "LDAP Query Testing Suite"

    echo "Configuration:"
    echo "  Host: ${LDAP_HOST}"
    echo "  Port: ${LDAP_PORT}"
    echo "  Base DN: ${LDAP_BASE_DN}"
    echo ""

    test_basic_connectivity
    test_user_searches
    test_group_searches
    test_organization_searches
    test_attribute_searches
    test_attribute_selection
    test_scope_options
    test_authentication
    test_performance
    test_diagnostics

    show_filter_examples
    print_summary
}

main "$@"
