# LDAP Enterprise Linux Directory Service

A production-grade OpenLDAP deployment for enterprise Linux environments. This project provides a centralized directory service alternative to Active Directory for organizations running Linux-only or Linux-dominant infrastructure.

**Author:** Dominic Taylor | IT Infrastructure & Enterprise Systems

---

## Table of Contents

- [Project Overview](#project-overview)
- [Architecture](#architecture)
- [Features](#features)
- [Quick Start with Docker](#quick-start-with-docker)
- [Full Manual Setup](#full-manual-setup)
- [User & Group Management](#user--group-management)
- [Client Configuration](#client-configuration)
- [Security Hardening](#security-hardening)
- [Troubleshooting](#troubleshooting)
- [Production Considerations](#production-considerations)

---

## Project Overview

This project demonstrates enterprise-grade OpenLDAP configuration for a Linux-only organization. OpenLDAP serves as a centralized identity and access management system, providing:

- **Centralized User Management** — Single source of truth for user accounts across all Linux systems
- **Organizational Structure** — Department-based organizational units (OUs) reflecting real business hierarchy
- **Access Control** — Fine-grained ACLs for sensitive operations and attributes
- **Security** — TLS encryption, password policies, and audit logging
- **Scalability** — Multi-master replication support for high availability

**Use Cases:**
- Enterprise IT departments running primarily Linux
- Universities and research institutions
- Cloud-native organizations using container orchestration
- Organizations transitioning from proprietary directory services
- DevOps and infrastructure teams managing thousands of Linux systems

---

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                    Enterprise Linux Network                  │
├─────────────────────────────────────────────────────────────┤
│                                                               │
│  ┌────────────────────────────────────────────────────────┐ │
│  │         OpenLDAP Directory Server (Primary)            │ │
│  │  ┌─────────────────────────────────────────────────┐  │ │
│  │  │  dc=enterprise,dc=local (Base DN)              │  │ │
│  │  │  ├─ ou=departments                              │  │ │
│  │  │  │  ├─ ou=it,ou=departments,...                │  │ │
│  │  │  │  ├─ ou=hr,ou=departments,...                │  │ │
│  │  │  │  ├─ ou=finance,ou=departments,...           │  │ │
│  │  │  │  └─ ou=operations,ou=departments,...        │  │ │
│  │  │  ├─ ou=users                                    │  │ │
│  │  │  │  └─ uid=*,ou=users (User Entries)           │  │ │
│  │  │  ├─ ou=groups                                   │  │ │
│  │  │  │  └─ cn=*,ou=groups (Group Entries)          │  │ │
│  │  │  ├─ ou=systems                                  │  │ │
│  │  │  │  └─ cn=*,ou=systems (Service Accounts)      │  │ │
│  │  │  └─ ou=policies                                 │  │ │
│  │  │     └─ cn=*,ou=policies (Policies & Rules)     │  │ │
│  │  └─────────────────────────────────────────────────┘  │ │
│  │                                                         │ │
│  │  [MDB Backend] ─→ {Directory Data}                    │ │
│  │  [TLS/SSL] ──────→ Encrypted Connections             │ │
│  │  [Replication] ──→ Secondary Servers (Optional)       │ │
│  └────────────────────────────────────────────────────────┘ │
│           │                                                   │
│           │ LDAP Protocol (ports 389, 636)                   │
│           │                                                   │
│    ┌──────┴──────┬─────────────┬─────────────┐              │
│    │             │             │             │              │
│  ┌─────────┐ ┌─────────┐ ┌─────────┐ ┌─────────┐           │
│  │ Linux   │ │ Linux   │ │ Linux   │ │ Linux   │           │
│  │ Client 1│ │ Client 2│ │ Client 3│ │ Client N│           │
│  │ NSS/PAM │ │ NSS/PAM │ │ NSS/PAM │ │ NSS/PAM │           │
│  │ Auth    │ │ Auth    │ │ Auth    │ │ Auth    │           │
│  └─────────┘ └─────────┘ └─────────┘ └─────────┘           │
│                                                               │
│  ┌───────────────────────────────────────────────────────┐  │
│  │  phpLDAPadmin Web Interface (Management)              │  │
│  │  http://localhost:8080 (Development)                 │  │
│  └───────────────────────────────────────────────────────┘  │
│                                                               │
└─────────────────────────────────────────────────────────────┘
```

### Directory Information Tree (DIT)

```
dc=enterprise,dc=local (Root/Base DN)
│
├── ou=departments
│   ├── ou=it
│   │   ├── uid=jsmith
│   │   ├── uid=alee
│   │   └── uid=kchen
│   ├── ou=hr
│   │   └── uid=mgarcia
│   ├── ou=finance
│   │   └── uid=pdavis
│   └── ou=operations
│       └── uid=rwilson
│
├── ou=users (flat structure, references departments)
│   ├── uid=jsmith
│   ├── uid=alee
│   ├── uid=kchen
│   ├── uid=mgarcia
│   ├── uid=pdavis
│   └── uid=rwilson
│
├── ou=groups
│   ├── cn=admins
│   ├── cn=developers
│   ├── cn=finance-team
│   ├── cn=it-staff
│   └── cn=all-users
│
├── ou=systems
│   ├── cn=backup-service
│   ├── cn=monitoring-service
│   └── cn=app-service
│
└── ou=policies
    ├── cn=default-password-policy
    └── cn=access-control-rules
```

---

## Features

✅ **Production-Ready Components**
- OpenLDAP with MDB backend (high performance, thread-safe)
- TLS/SSL encryption support (self-signed certificates included)
- Multi-master replication configuration examples
- Comprehensive ACL framework
- Password policy enforcement (RFC 2876 ppolicy overlay)

✅ **User & Group Management**
- Realistic enterprise organizational structure (IT, HR, Finance, Operations)
- Sample users with proper attributes (uid, gidNumber, home directory, shell, etc.)
- Group memberships with member attributes
- Service account support for applications
- User-to-department associations

✅ **Security Features**
- TLS encryption for client-server communication
- Password policies with expiration and complexity rules
- Attribute-level access control
- Audit logging capabilities
- Self-signed certificate generation
- User password change restrictions

✅ **Management Tools**
- Docker Compose for instant deployment
- phpLDAPadmin web interface for GUI management
- Bash scripts for CLI operations (add users, groups, manage passwords)
- Automated backup and restore functionality
- Health monitoring and diagnostics

✅ **Comprehensive Documentation**
- Architecture and schema documentation
- Security hardening guide
- Troubleshooting common issues
- Client configuration examples
- Performance tuning recommendations

---

## Quick Start with Docker

### Prerequisites
- Docker and Docker Compose installed
- Minimum 512MB RAM, 1GB free disk space
- Ports 389, 636, 8080 available

### Start the Stack

```bash
# Clone or navigate to project directory
cd /path/to/ldap-enterprise-linux

# Start all services (OpenLDAP + phpLDAPadmin)
docker-compose up -d

# Verify services are running
docker-compose ps

# Check logs
docker-compose logs -f slapd
```

### Access the System

**phpLDAPadmin Web Interface:**
- URL: http://localhost:8080
- Login with: cn=admin,dc=enterprise,dc=local
- Password: adminPassword123 (configured in docker-compose.yml)

**LDAP Connection Details:**
- Host: localhost
- Port: 389 (plain) or 636 (TLS)
- Base DN: dc=enterprise,dc=local
- Admin DN: cn=admin,dc=enterprise,dc=local
- Admin Password: adminPassword123

### Test Basic Operations

```bash
# Search all users
ldapsearch -x -H ldap://localhost:389 \
  -b "dc=enterprise,dc=local" \
  -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  "(&(objectClass=posixAccount))"

# Search by username
ldapsearch -x -H ldap://localhost:389 \
  -b "ou=users,dc=enterprise,dc=local" \
  -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  "uid=jsmith"

# Search groups
ldapsearch -x -H ldap://localhost:389 \
  -b "ou=groups,dc=enterprise,dc=local" \
  -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  "objectClass=posixGroup"
```

### Stop the Stack

```bash
docker-compose down

# Remove all data (cleanup)
docker-compose down -v
```

---

## Full Manual Setup

For production deployments or deeper understanding, follow manual setup steps:

### 1. Install OpenLDAP

```bash
# Ubuntu/Debian
sudo apt-get update
sudo apt-get install slapd ldap-utils

# During installation, you'll be prompted for:
# - LDAP administrator password
# - Confirm password
# - Configure slapd database: "No" (we'll configure manually)
```

```bash
# RHEL/CentOS/Fedora
sudo yum install openldap-servers openldap-clients

# Enable and start service
sudo systemctl enable slapd
sudo systemctl start slapd
```

### 2. Configure OpenLDAP

```bash
# Backup original configuration
sudo cp /etc/ldap/slapd.conf /etc/ldap/slapd.conf.backup

# Copy example configuration
sudo cp config/slapd.conf.example /etc/ldap/slapd.conf
sudo chown openldap:openldap /etc/ldap/slapd.conf
sudo chmod 640 /etc/ldap/slapd.conf

# Test configuration
sudo slaptest -f /etc/ldap/slapd.conf
```

### 3. Initialize Base Directory

```bash
# Add base DN and organizational structure
sudo ldapadd -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -f ldap/ldif/base.ldif

# Verify
sudo ldapsearch -x -b "dc=enterprise,dc=local" \
  -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123
```

### 4. Populate Users and Groups

```bash
# Add organizational unit structure
sudo ldapadd -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -f ldap/ldif/base.ldif

# Add users
sudo ldapadd -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -f ldap/ldif/users.ldif

# Add groups
sudo ldapadd -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -f ldap/ldif/groups.ldif

# Apply password policies
sudo ldapadd -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -f ldap/ldif/policies.ldif
```

### 5. Configure TLS (Optional but Recommended)

```bash
# Generate self-signed certificate and key
bash security/tls-setup.sh

# Update slapd configuration to use TLS
# Edit /etc/ldap/slapd.conf and add:
# TLSCertificateFile /etc/ldap/certs/ldap.crt
# TLSCertificateKeyFile /etc/ldap/certs/ldap.key

# Restart slapd
sudo systemctl restart slapd
```

### 6. Set Up Access Controls

```bash
# Apply ACL rules
sudo ldapadd -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -f security/access-control.ldif
```

---

## User & Group Management

### Add a New User

Using the interactive script:
```bash
sudo bash scripts/user-management.sh add
```

Or manually with ldapadd:
```bash
ldapadd -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 << EOF
dn: uid=jdoe,ou=users,dc=enterprise,dc=local
objectClass: inetOrgPerson
objectClass: posixAccount
objectClass: shadowAccount
uid: jdoe
cn: Jane Doe
sn: Doe
givenName: Jane
mail: jdoe@enterprise.local
uidNumber: 2001
gidNumber: 2001
homeDirectory: /home/jdoe
loginShell: /bin/bash
userPassword: TempPassword123!
shadowMax: 90
shadowWarning: 7
EOF
```

### Add User to Group

```bash
bash scripts/user-management.sh add-to-group

# Or manually:
ldapmodify -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 << EOF
dn: cn=developers,ou=groups,dc=enterprise,dc=local
changetype: modify
add: memberUid
memberUid: jdoe
EOF
```

### Reset User Password

```bash
bash scripts/user-management.sh reset-password

# Or manually:
ldappasswd -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -s NewPassword123! \
  "uid=jdoe,ou=users,dc=enterprise,dc=local"
```

### List All Users

```bash
bash scripts/user-management.sh list-users

# Or manually:
ldapsearch -x -b "ou=users,dc=enterprise,dc=local" \
  -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  "uid=*" uid cn mail
```

### Delete User

```bash
bash scripts/user-management.sh delete

# Or manually:
ldapdelete -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  "uid=jdoe,ou=users,dc=enterprise,dc=local"
```

### Create New Group

```bash
ldapadd -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 << EOF
dn: cn=sysadmins,ou=groups,dc=enterprise,dc=local
objectClass: posixGroup
cn: sysadmins
gidNumber: 3000
description: System Administrators
memberUid: jsmith
memberUid: alee
EOF
```

---

## Client Configuration

### Prerequisites on Client System
```bash
# Ubuntu/Debian
sudo apt-get install libnss-ldap libpam-ldap ldap-utils nscd

# RHEL/CentOS/Fedora
sudo yum install nss-pam-ldapd
```

### Automated Client Setup

```bash
# Copy setup script to client system
scp scripts/client-setup.sh user@client-host:/tmp/

# SSH to client
ssh user@client-host

# Run setup (requires sudo)
sudo bash /tmp/client-setup.sh

# Follow prompts to enter LDAP server details
```

### Manual Client Configuration

**1. Configure NSS (Name Service Switch)**

Edit `/etc/nsswitch.conf`:
```ini
passwd:         files ldap
shadow:         files ldap
group:          files ldap
hosts:          files dns
```

**2. Configure PAM (Pluggable Authentication Modules)**

Edit `/etc/pam.d/common-auth`:
```
auth [success=1 default=ignore]      pam_unix.so nullok_secure
auth [success=1 default=ignore]      pam_ldap.so use_authtok
auth requisite                       pam_deny.so
auth required                        pam_permit.so
```

Edit `/etc/pam.d/common-password`:
```
password [success=1 default=ignore] pam_unix.so obscure use_authtok try_first_pass yescrypt
password [success=1 default=ignore] pam_ldap.so use_authtok
password requisite                  pam_deny.so
password required                   pam_permit.so
password required                   pam_pwquality.so retry=3
```

**3. Configure LDAP Client**

Edit `/etc/ldap.conf` (or `/etc/ldap/ldap.conf`):
```
# Server connection
uri ldap://ldap.enterprise.local:389
base dc=enterprise,dc=local

# Bind credentials (service account)
binddn cn=ldapuser,ou=systems,dc=enterprise,dc=local
bindpw LdapUserPassword123!

# SSL/TLS
ssl start_tls
tls_checkpeer no
tls_cacertdir /etc/ssl/certs

# Timeouts
bind_timelimit 30
timelimit 30
idle_timelimit 3600
```

**4. Test LDAP Connectivity**

```bash
# Test basic LDAP connection
ldapsearch -x -H ldap://ldap.enterprise.local:389 \
  -b "dc=enterprise,dc=local" \
  "uid=jsmith" uid cn mail

# Test user authentication
getent passwd jsmith

# Test group membership
getent group developers

# Attempt login
su - jsmith
```

### Create Home Directory on First Login

Edit `/etc/pam.d/common-session`:
```
session required pam_unix.so
session required pam_ldap.so
session optional pam_mkhomedir.so umask=0077
```

---

## Security Hardening

### TLS/SSL Encryption

Generate certificates:
```bash
sudo bash security/tls-setup.sh
```

Enable TLS in slapd configuration:
```
TLSCertificateFile /etc/ldap/certs/ldap.crt
TLSCertificateKeyFile /etc/ldap/certs/ldap.key
TLSCACertificateFile /etc/ldap/certs/ca.crt
```

Force TLS on port 636 (LDAPS):
```
# Client connections
ldapsearch -x -H ldaps://ldap.enterprise.local:636 \
  -b "dc=enterprise,dc=local" \
  "uid=*"
```

### Password Policies

Edit `ldap/ldif/policies.ldif`:
```
# Enforce minimum 12-character passwords
pwdMaxAge: 2592000 (30 days)
pwdInHistory: 5 (remember last 5 passwords)
pwdLockout: TRUE
pwdMaxFailure: 3 (lock after 3 failed attempts)
pwdLockoutDuration: 900 (lock for 15 minutes)
pwdMustChange: TRUE
pwdSafeModify: TRUE
```

### Access Control Lists (ACLs)

Review `security/access-control.ldif` for default rules:

- Admin users: full read/write
- Regular users: read own attributes, write password only
- Service accounts: limited read access
- Sensitive attributes (userPassword, shadowLastChange): restricted

### Audit Logging

Enable extensive logging in slapd.conf:
```
loglevel 256          # Connection activity
loglevel 512          # Timing
loglevel 16384        # Detailed statistics
```

Monitor logs:
```bash
sudo tail -f /var/log/slapd.log
```

### Rate Limiting & DoS Protection

Configure in slapd.conf:
```
maxconn 1000          # Maximum connections
threads 32            # Thread pool size
```

Use firewall rules:
```bash
# Limit connections per IP
sudo ufw limit from any to any port 389
```

### Regular Security Updates

```bash
# Ubuntu/Debian
sudo apt-get update && sudo apt-get upgrade

# RHEL/CentOS
sudo yum update
```

---

## Troubleshooting

### Connection Issues

**Problem:** Cannot connect to LDAP server
```bash
# Check if slapd is running
sudo systemctl status slapd

# Check listening ports
sudo netstat -lntp | grep slapd

# Check firewall
sudo ufw status
sudo ufw allow 389/tcp
sudo ufw allow 636/tcp
```

**Problem:** "Can't contact LDAP server"
```bash
# Test with verbose output
ldapsearch -H ldap://localhost:389 -v \
  -b "dc=enterprise,dc=local"

# Check DNS resolution
nslookup ldap.enterprise.local
```

### Authentication Failures

**Problem:** User cannot log in
```bash
# Verify user exists
ldapsearch -x -b "ou=users,dc=enterprise,dc=local" \
  -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  "uid=jsmith"

# Test user password
ldapwhoami -x -D "uid=jsmith,ou=users,dc=enterprise,dc=local" \
  -w UserPassword123!

# Check account status
ldapsearch -x -b "dc=enterprise,dc=local" \
  -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  "uid=jsmith" shadowExpire pwdAccountLockedTime
```

**Problem:** Group membership not working
```bash
# Verify group exists
ldapsearch -x -b "ou=groups,dc=enterprise,dc=local" \
  -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  "cn=developers"

# Check group members
ldapsearch -x -b "cn=developers,ou=groups,dc=enterprise,dc=local" \
  -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123

# Verify user is member
getent group developers
```

### Performance Issues

**Problem:** LDAP queries are slow
```bash
# Monitor performance
bash monitoring/health-check.sh

# Check database size
du -h /var/lib/ldap/

# Rebuild indices
sudo slapindex

# Check log level (reduce verbosity)
# Edit slapd.conf: loglevel 0
```

### Replication Problems

**Problem:** Replication is not synchronizing
```bash
# Check replication status
ldapsearch -x -H ldap://secondary-server:389 \
  -b "cn=config" \
  -D "cn=admin,cn=config" \
  -w adminPassword123 \
  "objectClass=olcSyncrepl"

# Monitor contextCSN (current sync state)
ldapsearch -x -H ldap://primary-server:389 \
  -b "dc=enterprise,dc=local" \
  -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  "contextCSN"
```

### Database Corruption

**Problem:** Slapd won't start or shows consistency errors
```bash
# Backup current database
sudo cp -r /var/lib/ldap /var/lib/ldap.backup

# Check database integrity
sudo slapd -Tt -f /etc/ldap/slapd.conf

# Rebuild database from LDIF backup
sudo systemctl stop slapd
sudo rm -rf /var/lib/ldap/*
sudo bash scripts/backup-restore.sh /path/to/backup.ldif
sudo systemctl start slapd
```

### Log Analysis

Common errors and meanings:
```
err=49 (Invalid Credentials)          - Wrong password
err=32 (No such object)               - User/object doesn't exist
err=1 (Operations Error)              - Server-side error, check logs
err=0 (Success)                       - Operation succeeded
```

---

## Production Considerations

### High Availability

**Multi-Master Replication:**
- Configure 2-3 LDAP servers in multi-master mode
- All servers can accept read/write operations
- Automatic synchronization using SyncRepl overlay
- See documentation/ARCHITECTURE.md for setup

### Backup and Disaster Recovery

**Automated Backups:**
```bash
# Full backup to LDIF
bash scripts/backup-restore.sh backup

# Schedule daily backups
0 2 * * * /path/to/scripts/backup-restore.sh backup
```

**Retention Policy:**
- Keep daily backups for 30 days
- Weekly backups for 90 days
- Monthly backups for 1 year

### Monitoring

**Health Checks:**
```bash
# Run monitoring script
bash monitoring/health-check.sh

# Monitor LDAP metrics
ldapsearch -x -b "cn=Monitor" \
  -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123
```

**Alerting:**
- Monitor slapd process status
- Alert on failed authentication attempts
- Monitor disk space on /var/lib/ldap
- Check replication lag (if configured)

### Capacity Planning

**For 10,000 Users:**
- Database size: 500MB - 1GB
- RAM: 4GB minimum, 8GB recommended
- CPU: 4 cores minimum
- Disk: 50GB (MDB size + backups)

**Scaling:**
- Vertical: Increase RAM for better caching
- Horizontal: Add read-only replicas for client distribution

### Integration Points

- PAM/NSS for Linux authentication
- RADIUS integration for network device access
- Application integration via LDAP binds
- Monitoring systems (Nagios, Prometheus via SNMP)
- Backup systems for automated backups

### Regular Maintenance

```bash
# Monthly index rebuild
sudo slapindex

# Quarterly backup restoration test
bash scripts/backup-restore.sh verify /path/to/backup.ldif

# Annual review of access control rules
sudo ldapsearch -x -b "cn=config" \
  -D "cn=admin,cn=config" \
  -w adminPassword123 \
  "olcAccess"
```

---

## Additional Resources

- **OpenLDAP Documentation:** https://www.openldap.org/doc/
- **RFC 4511:** LDAP Protocol Specification
- **RFC 2876:** Password Policy Control Schema
- **Linux PAM Documentation:** https://linux.die.net/man/5/pam.conf
- **NSS Configuration:** https://linux.die.net/man/5/nsswitch.conf

---

## Support & Contribution

For issues, questions, or improvements:
1. Check the troubleshooting section
2. Review logs: `docker logs ldap-slapd` or `/var/log/slapd.log`
3. Consult OpenLDAP documentation
4. Test with `ldapsearch` before troubleshooting client issues

---

**License:** MIT
**Last Updated:** 2026-04-15
**Maintainer:** Dominic Taylor
