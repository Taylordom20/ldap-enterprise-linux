.PHONY: help setup logs status stop clean test health backup restore docs

# Default target
.DEFAULT_GOAL := help

# Variables
DOCKER_COMPOSE := docker-compose
LDAP_ADMIN_DN := cn=admin,dc=enterprise,dc=local
LDAP_ADMIN_PW := adminPassword123
LDAP_BASE_DN := dc=enterprise,dc=local
LDAP_URI := ldap://localhost:389

# Color output
BLUE := \033[0;34m
GREEN := \033[0;32m
YELLOW := \033[1;33m
RED := \033[0;31m
NC := \033[0m

# Help target
help:
	@echo "$(BLUE)========================================$(NC)"
	@echo "$(BLUE)LDAP Enterprise Linux - Makefile$(NC)"
	@echo "$(BLUE)========================================$(NC)"
	@echo ""
	@echo "$(GREEN)Setup and Deployment:$(NC)"
	@echo "  make setup          - Start LDAP services with Docker Compose"
	@echo "  make setup-manual   - Display manual setup instructions"
	@echo "  make init           - Initialize LDAP with base structure"
	@echo "  make populate       - Populate LDAP with sample data"
	@echo "  make clean          - Stop and remove containers"
	@echo ""
	@echo "$(GREEN)Management:$(NC)"
	@echo "  make logs           - View LDAP service logs"
	@echo "  make logs-admin     - View phpLDAPadmin logs"
	@echo "  make shell          - Access LDAP container shell"
	@echo "  make status         - Check service status"
	@echo "  make restart        - Restart LDAP services"
	@echo ""
	@echo "$(GREEN)User Management:$(NC)"
	@echo "  make add-user       - Add new LDAP user (interactive)"
	@echo "  make list-users     - List all LDAP users"
	@echo "  make list-groups    - List all LDAP groups"
	@echo "  make reset-password - Reset user password"
	@echo ""
	@echo "$(GREEN)Monitoring and Health:$(NC)"
	@echo "  make health         - Check LDAP system health"
	@echo "  make test           - Run LDAP query tests"
	@echo "  make test-queries   - Run comprehensive LDAP tests"
	@echo ""
	@echo "$(GREEN)Backup and Recovery:$(NC)"
	@echo "  make backup         - Backup LDAP database"
	@echo "  make restore FILE=<file> - Restore from backup"
	@echo "  make verify-backup FILE=<file> - Verify backup integrity"
	@echo "  make cleanup-backups - Remove old backups (>30 days)"
	@echo ""
	@echo "$(GREEN)Security:$(NC)"
	@echo "  make tls-setup      - Generate TLS certificates"
	@echo "  make tls-test       - Test TLS connection"
	@echo ""
	@echo "$(GREEN)Development:$(NC)"
	@echo "  make docs           - Display documentation"
	@echo "  make config         - Show current configuration"
	@echo "  make lint           - Check bash scripts for errors"
	@echo ""

# Setup with Docker Compose
setup:
	@echo "$(BLUE)Starting LDAP services...$(NC)"
	$(DOCKER_COMPOSE) up -d
	@echo "$(GREEN)✓ LDAP services started$(NC)"
	@echo ""
	@echo "Access points:"
	@echo "  LDAP Server:        ldap://localhost:389"
	@echo "  phpLDAPadmin:       http://localhost:8080"
	@echo "  Admin DN:           $(LDAP_ADMIN_DN)"
	@echo "  Admin Password:     $(LDAP_ADMIN_PW)"
	@echo ""
	@echo "Next steps:"
	@echo "  make init           - Initialize directory structure"
	@echo "  make logs           - View logs"

# Initialize LDAP structure
init:
	@echo "$(BLUE)Initializing LDAP directory structure...$(NC)"
	$(DOCKER_COMPOSE) exec -T slapd ldapadd -x \
		-D "$(LDAP_ADMIN_DN)" -w "$(LDAP_ADMIN_PW)" \
		-f /ldif/base.ldif
	@echo "$(GREEN)✓ Directory structure initialized$(NC)"

# Populate with sample data
populate:
	@echo "$(BLUE)Populating LDAP with sample data...$(NC)"
	$(DOCKER_COMPOSE) exec -T slapd ldapadd -x \
		-D "$(LDAP_ADMIN_DN)" -w "$(LDAP_ADMIN_PW)" \
		-f /ldif/users.ldif
	$(DOCKER_COMPOSE) exec -T slapd ldapadd -x \
		-D "$(LDAP_ADMIN_DN)" -w "$(LDAP_ADMIN_PW)" \
		-f /ldif/groups.ldif
	$(DOCKER_COMPOSE) exec -T slapd ldapadd -x \
		-D "$(LDAP_ADMIN_DN)" -w "$(LDAP_ADMIN_PW)" \
		-f /ldif/policies.ldif
	@echo "$(GREEN)✓ Sample data populated$(NC)"
	@make list-users

# View logs
logs:
	@echo "$(BLUE)LDAP Service Logs (Ctrl+C to stop)$(NC)"
	$(DOCKER_COMPOSE) logs -f slapd

logs-admin:
	@echo "$(BLUE)phpLDAPadmin Logs$(NC)"
	$(DOCKER_COMPOSE) logs -f phpldapadmin

# Container shell access
shell:
	@echo "$(BLUE)Entering LDAP container shell...$(NC)"
	$(DOCKER_COMPOSE) exec slapd bash

# Service status
status:
	@echo "$(BLUE)LDAP Service Status$(NC)"
	$(DOCKER_COMPOSE) ps
	@echo ""
	@ldapsearch -x -H "$(LDAP_URI)" -b "$(LDAP_BASE_DN)" -s base \
		-D "$(LDAP_ADMIN_DN)" -w "$(LDAP_ADMIN_PW)" \
		"objectClass=*" 2>/dev/null && \
		echo "$(GREEN)✓ LDAP responding to queries$(NC)" || \
		echo "$(RED)✗ LDAP not responding$(NC)"

# Restart services
restart:
	@echo "$(BLUE)Restarting LDAP services...$(NC)"
	$(DOCKER_COMPOSE) restart slapd
	@echo "$(GREEN)✓ Services restarted$(NC)"

# Stop and remove
clean:
	@echo "$(YELLOW)Stopping and removing containers...$(NC)"
	$(DOCKER_COMPOSE) down
	@echo "$(GREEN)✓ Containers removed$(NC)"
	@echo ""
	@echo "To remove volume data as well, run:"
	@echo "  docker-compose down -v"

# Add new user
add-user:
	@bash scripts/user-management.sh add

# List users
list-users:
	@bash scripts/user-management.sh list-users

# List groups
list-groups:
	@bash scripts/user-management.sh list-groups

# Reset password
reset-password:
	@bash scripts/user-management.sh reset-password

# Health check
health:
	@bash monitoring/health-check.sh

# Run tests
test:
	@echo "$(BLUE)Running LDAP connection test...$(NC)"
	@ldapwhoami -x -H "$(LDAP_URI)" \
		-D "$(LDAP_ADMIN_DN)" -w "$(LDAP_ADMIN_PW)" && \
		echo "$(GREEN)✓ Connection successful$(NC)" || \
		echo "$(RED)✗ Connection failed$(NC)"

test-queries:
	@bash testing/test-ldap-queries.sh

# Backup
backup:
	@bash scripts/backup-restore.sh backup

# Restore
restore:
	@if [ -z "$(FILE)" ]; then \
		echo "$(RED)Error: FILE not specified$(NC)"; \
		echo "Usage: make restore FILE=<backup-file.ldif>"; \
		exit 1; \
	fi
	@bash scripts/backup-restore.sh restore "$(FILE)"

# Verify backup
verify-backup:
	@if [ -z "$(FILE)" ]; then \
		echo "$(RED)Error: FILE not specified$(NC)"; \
		echo "Usage: make verify-backup FILE=<backup-file.ldif>"; \
		exit 1; \
	fi
	@bash scripts/backup-restore.sh verify "$(FILE)"

# Cleanup old backups
cleanup-backups:
	@bash scripts/backup-restore.sh cleanup 30

# TLS setup
tls-setup:
	@sudo bash security/tls-setup.sh

# TLS test
tls-test:
	@echo "$(BLUE)Testing TLS connection...$(NC)"
	@ldapsearch -x -H "ldap://localhost:389" -Z \
		-D "$(LDAP_ADMIN_DN)" -w "$(LDAP_ADMIN_PW)" \
		-b "$(LDAP_BASE_DN)" -s base "objectClass=*" && \
		echo "$(GREEN)✓ TLS connection successful$(NC)" || \
		echo "$(YELLOW)⚠ TLS test inconclusive$(NC)"

# Documentation
docs:
	@echo "$(BLUE)========================================$(NC)"
	@echo "$(BLUE)LDAP Enterprise Linux Documentation$(NC)"
	@echo "$(BLUE)========================================$(NC)"
	@echo ""
	@echo "Main Documentation:"
	@echo "  README.md               - Project overview and quick start"
	@echo "  documentation/ARCHITECTURE.md  - Directory structure and design"
	@echo "  documentation/SECURITY.md      - Security hardening guide"
	@echo "  documentation/TROUBLESHOOTING.md - Common issues and solutions"
	@echo ""
	@echo "Script Help:"
	@echo "  bash scripts/user-management.sh    - User management"
	@echo "  bash scripts/client-setup.sh       - Client configuration"
	@echo "  bash scripts/backup-restore.sh     - Backup/restore"
	@echo "  bash monitoring/health-check.sh    - Health checks"
	@echo "  bash testing/test-ldap-queries.sh  - Query testing"
	@echo ""
	@echo "Open documentation:"
	@cat README.md | head -100

# Configuration
config:
	@echo "$(BLUE)Current Configuration$(NC)"
	@echo ""
	@echo "LDAP Settings:"
	@echo "  Base DN:     $(LDAP_BASE_DN)"
	@echo "  Admin DN:    $(LDAP_ADMIN_DN)"
	@echo "  URI:         $(LDAP_URI)"
	@echo ""
	@echo "Docker Images:"
	@echo "  LDAP Server: osixia/openldap:1.5.0"
	@echo "  Admin UI:    osixia/phpldapadmin:0.9.0"
	@echo ""
	@echo "Ports:"
	@echo "  LDAP:        389"
	@echo "  LDAPS:       636"
	@echo "  phpLDAPadmin: 8080"

# Lint bash scripts
lint:
	@echo "$(BLUE)Linting bash scripts...$(NC)"
	@if command -v shellcheck >/dev/null; then \
		shellcheck scripts/*.sh monitoring/*.sh testing/*.sh security/*.sh; \
		echo "$(GREEN)✓ Lint complete$(NC)"; \
	else \
		echo "$(YELLOW)shellcheck not installed, skipping lint$(NC)"; \
	fi

# Setup manual instructions
setup-manual:
	@cat README.md | grep -A 200 "Full Manual Setup" | head -100

# Convenience targets for common workflows
quick-start: setup init populate status
	@echo ""
	@echo "$(GREEN)✓ Quick start complete!$(NC)"
	@echo "  LDAP Server: ldap://localhost:389"
	@echo "  phpLDAPadmin: http://localhost:8080"

dev-setup: setup init populate test
	@echo ""
	@echo "$(GREEN)✓ Development setup complete!$(NC)"

prod-check: health test verify-backup
	@echo ""
	@echo "$(GREEN)✓ Production checks complete$(NC)"

.PHONY: quick-start dev-setup prod-check

# Print version info
version:
	@echo "LDAP Enterprise Linux Project"
	@echo "Author: Dominic Taylor"
	@echo "Date: 2026-04-15"
	@echo ""
	@echo "OpenLDAP: $(shell slapd -V 2>&1 | head -1 || echo 'Not installed')"
	@echo "Docker: $(shell docker --version 2>/dev/null || echo 'Not installed')"
	@echo "Docker Compose: $(shell docker-compose --version 2>/dev/null || echo 'Not installed')"
