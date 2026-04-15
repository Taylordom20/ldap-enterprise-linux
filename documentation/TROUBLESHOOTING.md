# LDAP Troubleshooting Guide

## Table of Contents

1. [Connection Issues](#connection-issues)
2. [Authentication Failures](#authentication-failures)
3. [Search and Query Problems](#search-and-query-problems)
4. [Performance Issues](#performance-issues)
5. [Replication Problems](#replication-problems)
6. [Certificate/TLS Issues](#certificatetls-issues)
7. [Database Corruption](#database-corruption)
8. [Log Interpretation](#log-interpretation)

---

## Connection Issues

### Cannot Connect to LDAP Server

**Symptom:** `Can't contact LDAP server` or `Connection refused`

**Diagnosis:**

```bash
# Check if slapd is running
systemctl status slapd
ps aux | grep slapd

# Check listening ports
netstat -lntp | grep slapd
ss -lntp | grep slapd

# Check firewall
sudo ufw status
sudo iptables -L -n | grep 389

# Check network connectivity
ping ldap.enterprise.local
telnet ldap.enterprise.local 389
```

**Solutions:**

```bash
# Start LDAP service
systemctl start slapd

# Enable on boot
systemctl enable slapd

# Check for port conflicts
lsof -i :389
lsof -i :636

# Verify LDAP is listening
netstat -lntp | grep :389
```

### Connection Timeout

**Symptom:** `ldapsearch` hangs or times out

**Diagnosis:**

```bash
# Check with timeout
timeout 5 ldapsearch -x -H ldap://localhost:389 \
  -b "dc=enterprise,dc=local" "uid=*"

# Check network path to server
mtr -c 1 ldap.enterprise.local
traceroute ldap.enterprise.local
```

**Solutions:**

```bash
# Increase client timeout
ldapsearch -x -H ldap://ldap.enterprise.local:389 \
  -b "dc=enterprise,dc=local" \
  -W timeout=10 "uid=*"

# Check server resources
top -p $(pgrep slapd)
df -h /var/lib/ldap

# Restart LDAP
systemctl restart slapd
```

### DNS Resolution Issues

**Symptom:** `Can't contact LDAP server` when using hostname

**Diagnosis:**

```bash
# Check DNS resolution
nslookup ldap.enterprise.local
dig ldap.enterprise.local
getent hosts ldap.enterprise.local

# Check /etc/resolv.conf
cat /etc/resolv.conf

# Test with IP instead of hostname
ldapsearch -x -H ldap://10.0.0.10:389 "uid=*"
```

**Solutions:**

```bash
# Add to /etc/hosts if DNS unavailable
echo "10.0.0.10 ldap.enterprise.local" >> /etc/hosts

# Use IP address in ldap.conf
echo "uri ldap://10.0.0.10:389" > /etc/ldap/ldap.conf
```

---

## Authentication Failures

### Invalid Credentials

**Symptom:** Error 49 - `Invalid Credentials`

**Common Causes:**
- Wrong password
- Wrong DN format
- Case sensitivity in username

**Diagnosis:**

```bash
# Test with correct admin credentials
ldapwhoami -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123

# Find user to verify exists
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "ou=users,dc=enterprise,dc=local" \
  "uid=jsmith"

# Check user account status
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "uid=jsmith,ou=users,dc=enterprise,dc=local" \
  "objectClass=*"
```

**Solutions:**

```bash
# Verify username format (case-sensitive)
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "ou=users,dc=enterprise,dc=local" \
  "uid=jsmith"    # lowercase

# Reset user password if forgotten
ldappasswd -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -s NewPassword123! \
  "uid=jsmith,ou=users,dc=enterprise,dc=local"
```

### User Cannot Log In

**Symptom:** `su - jsmith` or `ssh jsmith@host` fails

**Diagnosis:**

```bash
# Check user exists in LDAP
getent passwd jsmith

# Check user is in LDAP directory
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "ou=users,dc=enterprise,dc=local" \
  "uid=jsmith"

# Check PAM configuration
cat /etc/pam.d/common-auth
cat /etc/nsswitch.conf

# Check NSS is finding users
getent passwd

# Test PAM directly
pamtester -v -t sss login jsmith authenticate

# Check home directory
ls -la /home/jsmith
```

**Solutions:**

```bash
# Ensure user has loginShell set
ldapmodify -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 <<EOF
dn: uid=jsmith,ou=users,dc=enterprise,dc=local
changetype: modify
replace: loginShell
loginShell: /bin/bash
EOF

# Create home directory
mkdir -p /home/jsmith
chown jsmith:jsmith /home/jsmith
chmod 700 /home/jsmith

# Restart NSS cache
nscd -i passwd
nscd -i group

# Restart PAM service
systemctl restart sss      # if using sssd
systemctl restart nscd     # if using nscd
```

### Account Locked

**Symptom:** User cannot authenticate after multiple failed attempts

**Diagnosis:**

```bash
# Check account lock status
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "uid=jsmith,ou=users,dc=enterprise,dc=local" \
  "objectClass=*" pwdAccountLockedTime pwdFailureTime

# Check password policy
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "cn=default-password-policy,ou=policies,dc=enterprise,dc=local" \
  "objectClass=pwdPolicy"
```

**Solutions:**

```bash
# Unlock account
ldapmodify -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 <<EOF
dn: uid=jsmith,ou=users,dc=enterprise,dc=local
changetype: modify
delete: pwdAccountLockedTime
EOF

# Reset failure counter
ldappasswd -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -s NewPassword123! \
  "uid=jsmith,ou=users,dc=enterprise,dc=local"
```

---

## Search and Query Problems

### No Results Returned

**Symptom:** Search returns 0 results even though entry exists

**Diagnosis:**

```bash
# Try broader search
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "dc=enterprise,dc=local" \
  "objectClass=*" | grep -c "dn:"

# Check search base exists
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "ou=users,dc=enterprise,dc=local" \
  -s base "objectClass=*"

# Verify entry with specific DN
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "uid=jsmith,ou=users,dc=enterprise,dc=local" \
  -s base "objectClass=*"
```

**Solutions:**

```bash
# Use correct search base
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "ou=users,dc=enterprise,dc=local" \
  "uid=jsmith"

# Verify filter syntax
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "ou=users,dc=enterprise,dc=local" \
  "(&(objectClass=posixAccount)(uid=jsmith))"

# Check object class
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "ou=users,dc=enterprise,dc=local" \
  "objectClass=posixAccount"
```

### Partial Results Returned

**Symptom:** Only partial attributes returned, some missing

**Diagnosis:**

```bash
# Request all attributes with *
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "uid=jsmith,ou=users,dc=enterprise,dc=local" \
  "objectClass=*" \*

# Get operational attributes (+)
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "uid=jsmith,ou=users,dc=enterprise,dc=local" \
  "objectClass=*" \+ 

# Check ACLs preventing attribute access
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "uid=jsmith,ou=users,dc=enterprise,dc=local" \
  "objectClass=*" \
  userPassword   # May be restricted
```

**Solutions:**

```bash
# Review ACL rules
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "cn=config" \
  "olcAccess"

# Check if using correct user context
ldapsearch -x -D "uid=jsmith,ou=users,dc=enterprise,dc=local" \
  -w UserPassword \
  -b "uid=jsmith,ou=users,dc=enterprise,dc=local" \
  "objectClass=*"
```

---

## Performance Issues

### Slow Searches

**Symptom:** LDAP searches taking >1 second

**Diagnosis:**

```bash
# Time a search
time ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "ou=users,dc=enterprise,dc=local" \
  "uid=*" > /dev/null

# Check database size
du -h /var/lib/ldap

# Monitor system resources during search
watch 'top -p $(pgrep slapd) -b -n 1'

# Check indices
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "cn=config" \
  "olcDbIndex"

# Check log for slow operations
grep "conn.*op" /var/log/slapd.log | grep -E "elapsed=[0-9]{6}"
```

**Solutions:**

```bash
# Add missing indices
ldapmodify -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 <<EOF
dn: olcDatabase={1}mdb,cn=config
changetype: modify
add: olcDbIndex
olcDbIndex: cn eq,sub
olcDbIndex: mail eq
EOF

# Rebuild indices
slapindex

# Increase cache size (in slapd.conf)
dbconfig set_cachesize 0 536870912 1  # 512MB

# Check for unindexed searches in log
grep "unindexed" /var/log/slapd.log

# Restart LDAP after making changes
systemctl restart slapd
```

### High Memory Usage

**Symptom:** slapd consuming excessive memory

**Diagnosis:**

```bash
# Check memory usage
ps aux | grep slapd | grep -v grep
top -p $(pgrep slapd)

# Check cache configuration
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "cn=config" \
  "olcDbCachesize"

# Monitor over time
watch -n 1 'ps aux | grep slapd | grep -v grep'
```

**Solutions:**

```bash
# Reduce cache size (in slapd.conf)
dbconfig set_cachesize 0 268435456 1  # 256MB (default)

# Enable connection timeout
idletimeout 600      # 10 minutes

# Limit concurrent connections
maxconn 500          # Default 1000

# Rebuild database (clears memory)
systemctl stop slapd
slapindex
systemctl start slapd
```

---

## Replication Problems

### Replication Not Synchronizing

**Symptom:** Changes on primary not appearing on secondary

**Diagnosis:**

```bash
# Check replication status on primary
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "cn=config" \
  "olcSyncrepl"

# Check contextCSN on primary
ldapsearch -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "dc=enterprise,dc=local" \
  -s base "objectClass=*" contextCSN

# Check contextCSN on secondary
ldapsearch -x -H ldap://secondary.enterprise.local:389 \
  -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  -b "dc=enterprise,dc=local" \
  -s base "objectClass=*" contextCSN

# Check replication logs
tail -f /var/log/slapd.log | grep -i repl
```

**Solutions:**

```bash
# Force resync from primary
ldapdelete -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 \
  "cn=syncrepl-consumer,cn=config"

# Re-add syncrepl consumer configuration
ldapadd -x -D "cn=admin,dc=enterprise,dc=local" \
  -w adminPassword123 <<EOF
dn: cn=syncrepl-consumer,cn=config
objectClass: olcSyncRepl
cn: syncrepl-consumer
olcSyncrepl: rid=001
  provider=ldap://primary.enterprise.local:389
  type=refreshAndPersist
  binddn="cn=admin,dc=enterprise,dc=local"
  bindcred=adminPassword123
  searchbase="dc=enterprise,dc=local"
EOF

# Restart secondary
systemctl restart slapd
```

### Replication Lag

**Symptom:** Changes appear after delay on secondary

**Diagnosis:**

```bash
# Check replication status
ldapsearch -x -b "cn=config" -D "cn=admin,cn=config" \
  -w configPassword "olcSyncrepl" olcSyncrepl

# Check connection between servers
ping secondary.enterprise.local
nc -zv secondary.enterprise.local 389

# Monitor replication traffic
tcpdump -i any -n 'tcp port 389' | head -20
```

**Solutions:**

```bash
# Increase replication timeout
ldapmodify -x -D "cn=admin,cn=config" -w configPassword <<EOF
dn: cn=syncrepl-consumer,cn=config
changetype: modify
replace: olcSyncrepl
olcSyncrepl: rid=001
  provider=ldap://primary.enterprise.local:389
  type=refreshAndPersist
  binddn="cn=admin,dc=enterprise,dc=local"
  bindcred=adminPassword123
  searchbase="dc=enterprise,dc=local"
  timeout=10000
EOF

# Monitor log for details
grep "sync:" /var/log/slapd.log | tail -20
```

---

## Certificate/TLS Issues

### TLS Connection Fails

**Symptom:** `ldapsearch -Z` fails or hangs

**Diagnosis:**

```bash
# Test TLS connection
openssl s_client -connect localhost:636

# Check certificate
openssl x509 -in /etc/ldap/certs/ldap.crt -text -noout

# Check certificate expiration
openssl x509 -in /etc/ldap/certs/ldap.crt -noout -enddate

# Test STARTTLS
openssl s_client -connect localhost:389 -starttls ldap
```

**Solutions:**

```bash
# Regenerate self-signed certificate
bash security/tls-setup.sh

# Verify certificate chain
openssl verify -CAfile /etc/ldap/certs/ca.crt \
  /etc/ldap/certs/ldap.crt

# Update slapd.conf with correct paths
grep "TLSCertificate" /etc/ldap/slapd.conf

# Restart LDAP
systemctl restart slapd
```

### Certificate Not Found

**Symptom:** `can't open certificate` error

**Diagnosis:**

```bash
# Verify certificate files exist
ls -la /etc/ldap/certs/

# Check permissions
stat /etc/ldap/certs/ldap.crt /etc/ldap/certs/ldap.key

# Check LDAP process can read them
sudo -u openldap cat /etc/ldap/certs/ldap.crt
```

**Solutions:**

```bash
# Set correct permissions
chmod 644 /etc/ldap/certs/ldap.crt
chmod 400 /etc/ldap/certs/ldap.key
chown openldap:openldap /etc/ldap/certs/*

# Verify slapd.conf paths
cat /etc/ldap/slapd.conf | grep TLS

# Test configuration
slaptest -f /etc/ldap/slapd.conf
```

---

## Database Corruption

### Slapd Won't Start

**Symptom:** `systemctl start slapd` fails

**Diagnosis:**

```bash
# Check error messages
journalctl -u slapd -n 50

# Test configuration
slaptest -f /etc/ldap/slapd.conf

# Check database integrity
slapd -Tt -f /etc/ldap/slapd.conf

# Check disk space
df -h /var/lib/ldap

# Check file permissions
ls -la /var/lib/ldap/
```

**Solutions:**

```bash
# Recover from corruption
systemctl stop slapd

# Backup corrupted database
cp -r /var/lib/ldap /var/lib/ldap.corrupted.$(date +%s)

# Rebuild from backup
slapadd -l /path/to/backup.ldif

# Fix permissions
chown -R openldap:openldap /var/lib/ldap
chmod 700 /var/lib/ldap

# Restart
systemctl start slapd
```

### Slapd Crashes

**Symptom:** LDAP service keeps stopping

**Diagnosis:**

```bash
# Check for segfault
journalctl -u slapd | grep -i segfault

# Run in debug mode
slapd -d 256 -f /etc/ldap/slapd.conf

# Check system logs
dmesg | tail -20

# Monitor memory
watch -n 1 'ps aux | grep slapd'
```

**Solutions:**

```bash
# Update OpenLDAP
apt-get update && apt-get upgrade openldap-servers

# Reduce load
- Increase cache size
- Optimize queries
- Reduce concurrent connections

# Restart cleanly
systemctl stop slapd
sleep 2
systemctl start slapd
```

---

## Log Interpretation

### Understanding LDAP Logs

**Common Log Messages:**

```
# Successful bind
conn=1000 op=0 BIND dn="cn=admin,dc=enterprise,dc=local" mech=SIMPLE [0 ms]

# Failed authentication
conn=1001 op=0 BIND dn="uid=jsmith,ou=users,dc=enterprise,dc=local" 
  mech=SIMPLE [0 ms] err=49 (Invalid Credentials)

# Search operation
conn=1002 op=1 SRCH base="ou=users,dc=enterprise,dc=local" 
  scope=2 filter="(uid=*)" [2 ms]

# Modify operation
conn=1003 op=2 MOD dn="uid=jsmith,ou=users,dc=enterprise,dc=local" 
  [1 ms] result=0 (Success)

# Connection closed
conn=1000 fd=12 closed
```

**Error Codes:**

| Code | Meaning | Solution |
|---|---|---|
| 0 | Success | Normal operation |
| 1 | Operations Error | Server error, check configuration |
| 2 | Protocol Error | Client protocol error |
| 32 | No Such Object | Entry doesn't exist |
| 34 | Invalid DN Syntax | Bad DN format |
| 49 | Invalid Credentials | Wrong password |
| 50 | Insufficient Access | ACL denied access |
| 52 | Unavailable | Server unavailable |
| 53 | Unwilling to Perform | Server refused operation |

### Monitoring Tools

```bash
# Monitor log in real-time
tail -f /var/log/slapd.log

# Count connection attempts
grep "BIND" /var/log/slapd.log | wc -l

# Find slow operations
grep "elapsed" /var/log/slapd.log | grep -oP 'elapsed=\K[0-9]+' | sort -rn

# Alert on errors
tail -f /var/log/slapd.log | grep -i error

# Analyze failed binds
grep "err=49" /var/log/slapd.log | awk '{print $3}' | sort | uniq -c
```

---

## Getting Help

If issues persist:

1. Check OpenLDAP documentation: https://www.openldap.org/doc/
2. Review logs with increased verbosity: `loglevel 16384`
3. Test with ldapsearch directly with verbose flags
4. Consult OpenLDAP mailing lists or community forums
5. Contact system administrator or OpenLDAP support
