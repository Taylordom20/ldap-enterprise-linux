# LDAP Security Hardening Guide

## Table of Contents

1. [TLS/SSL Configuration](#tlsssl-configuration)
2. [Authentication Security](#authentication-security)
3. [Access Control Lists](#access-control-lists)
4. [Password Policies](#password-policies)
5. [Audit Logging](#audit-logging)
6. [Network Security](#network-security)
7. [DoS Protection](#dos-protection)
8. [Regular Maintenance](#regular-maintenance)

---

## TLS/SSL Configuration

### Enable STARTTLS (Recommended)

STARTTLS upgrades unencrypted connections to TLS on port 389.

**Server Configuration (slapd.conf):**
```
TLSCertificateFile /etc/ldap/certs/ldap.crt
TLSCertificateKeyFile /etc/ldap/certs/ldap.key
TLSCACertificateFile /etc/ldap/certs/ca.crt
TLSVerifyClient never
```

**Client Configuration (ldap.conf):**
```
ssl start_tls
tls_checkpeer no
tls_cacertdir /etc/ssl/certs
```

**Testing:**
```bash
ldapsearch -x -H ldap://localhost:389 -Z \
  -D "cn=admin,dc=enterprise,dc=local" \
  -w password -b "dc=enterprise,dc=local" "uid=*"
```

### Enable LDAPS (Direct TLS)

Direct TLS connection on port 636 (LDAPS).

**Server Configuration:**
- Add to slapd startup: `slapd -l ldaps:/// ...`
- Or configure in slapd.conf with TLS settings

**Client Configuration:**
```
uri ldaps://ldap.enterprise.local:636
ssl on
tls_checkpeer yes
tls_cacertfile /path/to/ca.crt
```

**Testing:**
```bash
ldapsearch -x -H ldaps://localhost:636 \
  -D "cn=admin,dc=enterprise,dc=local" \
  -w password -b "dc=enterprise,dc=local" "uid=*"
```

### Certificate Management

**Generate Self-Signed Certificates:**
```bash
bash security/tls-setup.sh
```

**For Production (CA-Signed):**
1. Generate CSR (Certificate Signing Request)
2. Submit to trusted CA
3. Install signed certificate and chain
4. Update TLS configuration with CA bundle

**Certificate Rotation:**
```bash
# Backup old certificates
cp /etc/ldap/certs /etc/ldap/certs.backup.2024

# Generate new certificates
bash security/tls-setup.sh

# Verify and test
openssl x509 -in /etc/ldap/certs/ldap.crt -text -noout

# Restart LDAP
systemctl restart slapd
```

**Certificate Expiration Monitoring:**
```bash
# Check expiration date
openssl x509 -in /etc/ldap/certs/ldap.crt -noout -enddate

# Add to cron for automated checks
0 0 1 * * openssl x509 -in /etc/ldap/certs/ldap.crt -noout -checkend 2592000 || send_alert
```

---

## Authentication Security

### Disable Anonymous Bind

Prevent unauthenticated access to sensitive data.

**Server Configuration (slapd.conf):**
```
disallow bind_anon
```

### Enforce Password-Based Authentication

Require authentication for directory access.

**Client Configuration Examples:**

```bash
# Correct: Authenticated bind
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" -w password

# Wrong: Anonymous (blocked if disallow bind_anon set)
ldapsearch -x -b "dc=enterprise,dc=local" "uid=*"
```

### Use Service Accounts (Not Admin)

Never use admin credentials in client applications.

**Create Service Account:**
```ldif
dn: cn=ldapuser,ou=systems,dc=enterprise,dc=local
objectClass: top
objectClass: person
objectClass: inetOrgPerson
uid: ldapuser
cn: LDAP Service User
sn: Service
userPassword: {CRYPT}$6$rounds=656000$salt$hash
```

**Restrict Service Account Permissions:**
```ldif
dn: cn=service-account-acl,ou=policies,dc=enterprise,dc=local
objectClass: device
cn: service-account-acl
olcAccess: {0}to filter="(objectClass=posixAccount)"
    attrs=uid,uidNumber,gidNumber,homeDirectory,loginShell,mail
    by dn="cn=ldapuser,ou=systems,dc=enterprise,dc=local" read
    by dn.exact="cn=admin,dc=enterprise,dc=local" manage
    by * none
```

### Multi-Factor Authentication (Optional)

For high-security deployments, integrate with MFA provider:
- RADIUS with OTP
- Kerberos integration
- Custom PAM modules

---

## Access Control Lists

### Principle of Least Privilege

Grant minimum necessary permissions. Default deny, allow specific cases.

**Rule Order Matters:**
```
# First rule wins - order is critical
olcAccess: {0}to attrs=userPassword by self write by * none
olcAccess: {1}to * by users read by * none
```

### Protect Sensitive Attributes

**Password and Account Information:**
```
olcAccess: {0}to attrs=userPassword,shadowMax,shadowMin,pwdFailureTime
    by self write
    by dn.exact="cn=admin,dc=enterprise,dc=local" manage
    by * none
```

**Policy Information:**
```
olcAccess: {0}to attrs=pwdMaxAge,pwdInHistory,pwdMaxFailure
    by dn.exact="cn=admin,dc=enterprise,dc=local" manage
    by * none
```

**Account Status:**
```
olcAccess: {0}to attrs=pwdAccountLockedTime
    by dn.exact="cn=admin,dc=enterprise,dc=local" manage
    by * none
```

### User Self-Service Limitations

Allow users to change only their own password:

```
olcAccess: {0}to attrs=userPassword
    by self write
    by dn.exact="cn=admin,dc=enterprise,dc=local" manage
    by anonymous auth
    by * none
```

### Test ACLs Before Deployment

```bash
# Test as admin (should see all attributes)
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" -w password \
  -b "uid=jsmith,ou=users,dc=enterprise,dc=local"

# Test as user (should see limited attributes)
ldapsearch -x -D "uid=jsmith,ou=users,dc=enterprise,dc=local" -w password \
  -b "uid=jsmith,ou=users,dc=enterprise,dc=local"

# Test as anonymous (should fail)
ldapsearch -x -b "dc=enterprise,dc=local" "uid=jsmith"
```

---

## Password Policies

### Password Policy Overlay

Enable RFC 2876 password policy for enforcement:

**Server Configuration (slapd.conf):**
```
overlay ppolicy
ppolicy_default "cn=default-password-policy,ou=policies,dc=enterprise,dc=local"
```

### Policy Configuration

**Recommended Settings:**

For Regular Users:
```
pwdMaxAge: 7776000          # 90 days
pwdExpireWarning: 604800    # 7 days before expiration
pwdInHistory: 5             # Remember 5 previous passwords
pwdMaxFailure: 3            # Lock after 3 failures
pwdLockoutDuration: 900     # 15 minute lockout
pwdMustChange: TRUE         # Force change on first login
pwdAllowUserChange: TRUE    # Allow self-service changes
pwdSafeModify: TRUE         # Require old password to set new
pwdMinLength: 12            # Minimum password length
```

For Administrative Accounts:
```
pwdMaxAge: 2592000          # 30 days (stricter)
pwdExpireWarning: 604800    # 7 days
pwdInHistory: 10            # Remember 10 passwords
pwdMaxFailure: 2            # Lock after 2 failures
pwdLockoutDuration: 1800    # 30 minute lockout
pwdMinLength: 16            # 16 character minimum
```

### Password Complexity

Enforce password complexity via PAM module:

**PAM Configuration (/etc/pam.d/common-password):**
```
password required pam_pwquality.so \
  minlen=12 \
  dcredit=-1 \
  ucredit=-1 \
  ocredit=-1 \
  lcredit=-1 \
  difok=3 \
  maxrepeat=3 \
  usercheck=1 \
  dictcheck=1 \
  enforcing=1 \
  retry=3
```

**Explanation:**
- minlen=12: Minimum 12 characters
- dcredit=-1: At least 1 digit
- ucredit=-1: At least 1 uppercase
- ocredit=-1: At least 1 special character
- lcredit=-1: At least 1 lowercase
- difok=3: At least 3 different from previous
- maxrepeat=3: No more than 3 consecutive same character

### Password Aging Monitoring

```bash
# Find users whose passwords are expiring soon
ldapsearch -x -b "ou=users,dc=enterprise,dc=local" \
  "(&(objectClass=shadowAccount)(shadowMax=*)(shadowLastChange=*))" \
  uid shadowLastChange shadowMax | awk '...'
```

---

## Audit Logging

### Enable Detailed Logging

**Server Configuration (slapd.conf):**
```
# Log levels (sum to combine):
# 1=Trace, 4=Debug, 16=Sync, 32=Filter, 64=Config
# 128=ACL, 256=Stats, 512=Timing, 16384=Detail, 32768=SyncDetail

loglevel 256                # Connection statistics
loglevel 256 | 128         # Stats + ACL processing
loglevel 256 | 512 | 128   # Stats + Timing + ACL (verbose)
```

### Log Rotation

**Syslog Configuration (/etc/rsyslog.d/ldap.conf):**
```
:programname, isequal, "slapd" /var/log/ldap/slapd.log
& stop
```

**Logrotate Configuration (/etc/logrotate.d/ldap):**
```
/var/log/ldap/*.log {
    daily
    rotate 30
    compress
    delaycompress
    notifempty
    create 0640 openldap adm
    sharedscripts
    postrotate
        systemctl reload slapd > /dev/null 2>&1 || true
    endscript
}
```

### Monitor Critical Events

```bash
# Failed authentication attempts
grep "invalid credentials" /var/log/slapd.log

# ACL violations
grep "DENIED" /var/log/slapd.log

# Database errors
grep "error\|ERR" /var/log/slapd.log

# Connection issues
grep "conn=" /var/log/slapd.log | grep "closed\|disconnect"
```

### Alert on Security Events

```bash
#!/bin/bash
# /usr/local/bin/monitor-ldap-security.sh

ALERT_EMAIL="admin@enterprise.local"

# Check for failed binds
failed_binds=$(grep -c "invalid credentials" /var/log/slapd.log)
if [[ ${failed_binds} -gt 10 ]]; then
    echo "Multiple failed authentication attempts detected" | \
    mail -s "LDAP Security Alert" "${ALERT_EMAIL}"
fi

# Check for ACL violations
acl_denied=$(grep -c "DENIED" /var/log/slapd.log)
if [[ ${acl_denied} -gt 5 ]]; then
    echo "Multiple ACL violations detected" | \
    mail -s "LDAP Security Alert" "${ALERT_EMAIL}"
fi
```

---

## Network Security

### Firewall Configuration

**Restrict LDAP Access:**
```bash
# Allow LDAP from specific subnets only
ufw allow from 10.0.0.0/8 to any port 389
ufw allow from 10.0.0.0/8 to any port 636

# Deny all other LDAP access
ufw deny 389
ufw deny 636
```

### Rate Limiting

**Limit Connections per IP:**
```bash
# UFW rate limiting
ufw limit from any to any port 389
```

**TCP Wrapper Configuration (/etc/hosts.allow, /etc/hosts.deny):**
```
# /etc/hosts.allow
slapd: 10.0.0.0/8 192.168.1.0/24

# /etc/hosts.deny
slapd: ALL
```

### Network Segmentation

- Place LDAP server on isolated subnet
- Restrict client access to LDAP subnet
- Use VPN for remote authentication
- Monitor LDAP traffic for anomalies

---

## DoS Protection

### Limit Concurrent Connections

**Server Configuration (slapd.conf):**
```
maxconn 1000                # Maximum connections
threads 32                  # Worker threads
```

**Protect Specific Operations:**
```
# Limit search results
sizelimit 500000

# Limit operation time
timelimit 3600              # 1 hour

# Limit idle connections
idletimeout 600             # 10 minutes
```

### Rate Limiting Search Queries

```
# Limit searches per second per user
# (Implemented via firewall or proxy)
```

### Detect DoS Attempts

```bash
#!/bin/bash
# Monitor for DoS patterns

# Count connections per IP
netstat -anp | grep slapd | awk '{print $5}' | \
  cut -d: -f1 | sort | uniq -c | sort -rn

# Alert if single IP has >10 connections
if [[ $(netstat -anp | grep slapd | \
    awk '{print $5}' | cut -d: -f1 | \
    sort | uniq -c | sort -rn | head -1 | awk '{print $1}') -gt 10 ]]; then
    echo "Potential DoS detected" | mail -s "Alert" admin@example.local
fi
```

---

## Regular Maintenance

### Security Patches

Keep OpenLDAP updated:

```bash
# Ubuntu/Debian
sudo apt-get update && sudo apt-get upgrade

# RHEL/CentOS
sudo yum update

# Check version
slapd -V

# Changelog
cat /usr/share/doc/slapd/CHANGES
```

### Quarterly Audits

- Review access control rules
- Test disaster recovery procedures
- Audit failed authentication logs
- Review user account list for stale accounts
- Check certificate expiration dates
- Verify backup integrity

### Annual Security Review

1. Penetration testing (if budget allows)
2. Security policy review
3. Compliance verification (HIPAA, PCI-DSS, etc.)
4. Incident response plan review
5. Staff security training

### Vulnerability Scanning

```bash
# Scan LDAP server configuration
nmap -p 389,636 ldap.enterprise.local -sV

# Check for known OpenLDAP vulnerabilities
# Subscribe to: https://www.openldap.org/its/index.cgi
```

---

## Security Checklist

- [ ] TLS/SSL encryption enabled (STARTTLS or LDAPS)
- [ ] Anonymous bind disabled
- [ ] Admin account password is strong (>16 chars, mixed case)
- [ ] Service accounts have limited permissions
- [ ] ACLs protect sensitive attributes (passwords, policies)
- [ ] Password policies enforced (expiration, complexity, history)
- [ ] Audit logging enabled and monitored
- [ ] Firewall restricts LDAP access to known subnets
- [ ] Rate limiting enabled to prevent DoS
- [ ] Regular backups tested and verified
- [ ] Certificate expiration dates monitored
- [ ] OpenLDAP updated to latest stable version
- [ ] Failed login attempts monitored and alerted
- [ ] Regular security audits scheduled quarterly
- [ ] Disaster recovery procedures documented and tested

---

## References

- RFC 4876 - LDAP Authentication Password Schema
- RFC 2876 - Password Policy Control
- OpenLDAP Security Considerations
- NIST Cybersecurity Framework
- OWASP Authentication Cheat Sheet
