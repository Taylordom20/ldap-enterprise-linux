# LDAP Enterprise Architecture Guide

## Table of Contents

1. [Directory Information Tree (DIT)](#directory-information-tree-dit)
2. [Schema and Object Classes](#schema-and-object-classes)
3. [Distinguished Names (DNs)](#distinguished-names-dns)
4. [Organizational Units (OUs)](#organizational-units-ous)
5. [User and Group Management](#user-and-group-management)
6. [Replication Architecture](#replication-architecture)
7. [Performance Optimization](#performance-optimization)
8. [Data Consistency](#data-consistency)

---

## Directory Information Tree (DIT)

The DIT is the hierarchical organization of all entries in the LDAP directory. This enterprise deployment uses a hybrid approach:

```
dc=enterprise,dc=local                          [Root/Base DN]
├── ou=departments                              [Organizational structure]
│   ├── ou=it
│   ├── ou=hr
│   ├── ou=finance
│   └── ou=operations
├── ou=users                                    [Flat user storage]
│   ├── uid=jsmith
│   ├── uid=alee
│   └── ... (all users)
├── ou=groups                                   [Group definitions]
│   ├── cn=admins
│   ├── cn=developers
│   └── ... (all groups)
├── ou=systems                                  [Service accounts]
│   ├── cn=backup-service
│   └── ... (service accounts)
└── ou=policies                                 [Policies and rules]
    ├── cn=default-password-policy
    └── cn=access-control-rules
```

### Design Rationale

**Flat User Structure (ou=users)**
- All users stored in single OU for performance
- Flat structure = faster searches
- Organizational hierarchy via departmentName attribute, not DN
- Allows users to be in multiple departments if needed

**Department OUs**
- Represents organizational hierarchy
- Useful for LDAP schema integration
- Can store department-level attributes
- Not used for user storage (keeps user searches fast)

**Group Container**
- Centralized group management
- Groups reference users via memberUid (POSIX) and member (DN)
- Better authorization model than OU-based access

**Systems OU**
- Isolates service accounts
- Easier to apply stricter ACLs
- Service account specific attributes

---

## Schema and Object Classes

### Core Object Classes Used

#### inetOrgPerson (RFC 2798)
Internet organization person - standard for enterprise users.

**Attributes:**
```
cn              - Common name (full name)
sn              - Surname (last name)
givenName       - First name
mail            - Email address
telephoneNumber - Office phone
mobile          - Mobile phone number
title           - Job title
department      - Department/division
manager         - DN of manager/supervisor
```

#### posixAccount (RFC 2307)
POSIX/Unix account information - required for Linux authentication.

**Attributes:**
```
uid             - Unix username (unique, immutable)
uidNumber       - Numeric Unix user ID (unique, >= 2000)
gidNumber       - Primary group GID number
homeDirectory   - Home directory path (/home/username)
loginShell      - Login shell (/bin/bash, /bin/nologin)
gecos           - User information (full name, office, etc.)
userPassword    - Password hash (hashed with slappasswd)
```

#### shadowAccount (RFC 2307)
Shadow password information - password aging and expiration.

**Attributes:**
```
shadowLastChange - Days since last password change (since 1970-01-01)
shadowMin        - Minimum days before password can be changed
shadowMax        - Maximum days before password must be changed
shadowWarning    - Days before expiration to warn user
shadowInactive   - Days after expiration account remains active
shadowExpire     - Days since 1970-01-01 account expires
shadowFlag       - Reserved for future use
```

#### posixGroup (RFC 2307)
POSIX/Unix group information - for group-based access control.

**Attributes:**
```
cn              - Group name (unique)
gidNumber       - Numeric group ID (unique)
memberUid       - Unix username of group members
member          - Full DN of group members
description     - Group purpose/documentation
```

#### organizationalUnit
Container for organizing directory entries.

**Attributes:**
```
ou              - Organizational unit name
description     - Unit purpose/documentation
```

#### device
Generic device object - used for policy entries.

**Attributes:**
```
cn              - Common name
description     - Device/policy description
```

### Attribute Mapping Reference

| inetOrgPerson | Value | Usage |
|---|---|---|
| cn | John Smith | Full name |
| sn | Smith | Last name |
| givenName | John | First name |
| mail | jsmith@enterprise.local | Email address |
| title | Senior Systems Administrator | Job title |
| department | IT | Department |
| manager | uid=manager,ou=users,... | Manager's DN |

| posixAccount | Value | Usage |
|---|---|---|
| uid | jsmith | Unix username |
| uidNumber | 2001 | Unix UID |
| gidNumber | 2001 | Primary group GID |
| homeDirectory | /home/jsmith | Home directory |
| loginShell | /bin/bash | Default shell |
| gecos | John Smith,IT Dept... | Comment field |

---

## Distinguished Names (DNs)

A DN uniquely identifies an entry in the directory. DN components are:
- **dc** - Domain Component (domain)
- **ou** - Organizational Unit (department/division)
- **uid** - User ID (username)
- **cn** - Common Name (generic identifier)

### DN Examples

```
dc=enterprise,dc=local
    Root of directory tree

cn=admin,dc=enterprise,dc=local
    Administrator user at root level

uid=jsmith,ou=users,dc=enterprise,dc=local
    User 'jsmith' in ou=users

cn=developers,ou=groups,dc=enterprise,dc=local
    'developers' group

ou=it,ou=departments,dc=enterprise,dc=local
    IT department organizational unit
```

### DN Construction Rules

1. **Base DN (root):** `dc=<domain>,dc=<tld>`
   - Example: `dc=enterprise,dc=local`

2. **User DN:** `uid=<username>,ou=users,<base-dn>`
   - Example: `uid=jsmith,ou=users,dc=enterprise,dc=local`

3. **Group DN:** `cn=<groupname>,ou=groups,<base-dn>`
   - Example: `cn=admins,ou=groups,dc=enterprise,dc=local`

4. **OU DN:** `ou=<name>,<parent-dn>`
   - Example: `ou=it,ou=departments,dc=enterprise,dc=local`

### Search Base Selection

**When searching for users:**
```bash
ldapsearch ... -b "ou=users,dc=enterprise,dc=local" "uid=jsmith"
```

**When searching for groups:**
```bash
ldapsearch ... -b "ou=groups,dc=enterprise,dc=local" "cn=developers"
```

**When searching entire directory:**
```bash
ldapsearch ... -b "dc=enterprise,dc=local" "cn=*"
```

---

## Organizational Units (OUs)

### ou=departments
Container for organizational hierarchy representing company structure.

```
ou=departments,dc=enterprise,dc=local
├── ou=it,ou=departments,dc=enterprise,dc=local
├── ou=hr,ou=departments,dc=enterprise,dc=local
├── ou=finance,ou=departments,dc=enterprise,dc=local
└── ou=operations,ou=departments,dc=enterprise,dc=local
```

**Purpose:**
- Represents company organizational chart
- Can store department-level attributes (budget, location, etc.)
- Not used for user storage (separate ou=users for performance)

### ou=users
Flat container storing all user accounts.

```
ou=users,dc=enterprise,dc=local
├── uid=jsmith
├── uid=alee
├── uid=kchen
├── uid=mgarcia
├── uid=pdavis
├── uid=rwilson
├── uid=sthompson
└── uid=dmartinez
```

**Advantages:**
- Faster user lookups (no nested OUs)
- Simple search base for authentication
- Organizational structure maintained via attributes, not DN
- Supports users in multiple departments

**Disadvantage:**
- Organizational hierarchy not reflected in DN structure
- Must use departmentName attribute for org reference

### ou=groups
Container for all group definitions.

```
ou=groups,dc=enterprise,dc=local
├── cn=admins
├── cn=all-users
├── cn=it-staff
├── cn=hr-staff
├── cn=finance-team
├── cn=operations-team
├── cn=developers
├── cn=dbas
├── cn=network-admins
├── cn=security-team
├── cn=vpn-users
├── cn=ssh-users
└── cn=sudo-users
```

**Group Categories:**
1. **Administrative Groups** - Control access to system resources
2. **Department Groups** - Organizational grouping
3. **Role-Based Groups** - Functional/skill-based grouping
4. **Access Control Groups** - Authorization boundaries

### ou=systems
Service accounts for applications and automated services.

```
ou=systems,dc=enterprise,dc=local
├── cn=backup-service
├── cn=monitoring-service
└── cn=app-service
```

**Characteristics:**
- Limited account privileges
- Read-only access typically
- Special ACLs for security
- Separate password policies

### ou=policies
Policy and authorization rule definitions.

```
ou=policies,dc=enterprise,dc=local
├── cn=default-password-policy
├── cn=strict-password-policy
├── cn=lenient-password-policy
├── cn=admin-access-rule
└── ... (ACL entries)
```

---

## User and Group Management

### User Entry Structure

```ldif
dn: uid=jsmith,ou=users,dc=enterprise,dc=local
objectClass: top
objectClass: person
objectClass: organizationalPerson
objectClass: inetOrgPerson
objectClass: posixAccount
objectClass: shadowAccount

# Core attributes
uid: jsmith
cn: John Smith
sn: Smith
givenName: John

# Contact information
mail: jsmith@enterprise.local
telephoneNumber: +1-555-0101
mobile: +1-555-0201

# Organization
department: IT
title: IT Manager

# POSIX attributes
uidNumber: 2001
gidNumber: 2001
homeDirectory: /home/jsmith
loginShell: /bin/bash

# Password
userPassword: {CRYPT}$6$rounds=656000$salt$hash

# Password aging (shadowAccount)
shadowMax: 90
shadowWarning: 7
```

### Group Entry Structure

```ldif
dn: cn=developers,ou=groups,dc=enterprise,dc=local
objectClass: top
objectClass: posixGroup
objectClass: groupOfNames

cn: developers
gidNumber: 3010
description: Application development team

# POSIX group membership
memberUid: alee
memberUid: kchen

# DN-based membership
member: uid=alee,ou=users,dc=enterprise,dc=local
member: uid=kchen,ou=users,dc=enterprise,dc=local
```

### Group Membership Strategies

**Method 1: memberUid (POSIX)**
- Stores username strings
- Simple, readable
- Used by NSS/PAM modules
- Limited to posixAccount objects

```
memberUid: jsmith
memberUid: alee
memberUid: kchen
```

**Method 2: member (DN-based)**
- Stores full DNs
- More flexible (supports any object type)
- Supports nested groups
- Requires full DN modifications

```
member: uid=jsmith,ou=users,dc=enterprise,dc=local
member: uid=alee,ou=users,dc=enterprise,dc=local
```

**Best Practice:** Use both for maximum compatibility
- memberUid for Unix/Linux authentication
- member for advanced directory operations

---

## Replication Architecture

### Single-Master Replication (Current)

All writes go to primary server; read queries distributed to secondaries.

```
┌─────────────────┐
│  Primary LDAP   │
│  (Read/Write)   │
└────────┬────────┘
         │
    Writes here
         │
    ┌────┴────┐
    │          │
    ▼          ▼
┌──────┐  ┌──────┐
│2ndary │ │2ndary │
│(RO)   │ │(RO)   │
└──────┘  └──────┘
```

**Setup:**
1. Configure primary with SyncRepl provider
2. Configure secondaries with SyncRepl consumer
3. Use contextCSN for consistency tracking

### Multi-Master Replication (Optional)

All servers accept reads and writes; automatic synchronization.

```
┌──────┐      ┌──────┐      ┌──────┐
│Server│◄────►│Server│◄────►│Server│
│  1   │      │  2   │      │  3   │
└──────┘      └──────┘      └──────┘
(RW)          (RW)          (RW)
```

**Configuration:**
```
# Enable on all servers
mirrormode on

# SyncRepl consumer pointing to peer servers
syncrepl rid=001
  provider=ldap://server2:389
  ...

# SyncRepl consumer pointing to other peer
syncrepl rid=002
  provider=ldap://server3:389
  ...
```

**Conflict Resolution:**
- Entry-level operations: last-write-wins
- contextCSN used to track sync state
- Manual intervention for true conflicts

---

## Performance Optimization

### Indexing Strategy

Indices speed up searches by creating searchable data structures.

**Current Indices:**
```
index objectClass eq
index uid eq
index cn eq,sub
index mail eq
index gidNumber eq
index uidNumber eq
index memberUid eq
index member eq
```

**Index Types:**
- **eq** (equality) - Fast exact matches
- **sub** (substring) - Wildcard searches
- **pres** (presence) - Attribute existence checks
- **approx** (approximate) - Phonetic matching

**High-Value Indices:**
- `uid` - User lookups (authentication)
- `cn` - Common name searches
- `mail` - Email lookups
- `objectClass` - Object type filtering

### Query Optimization

**Slow Queries:**
```bash
# Inefficient - searches entire subtree
ldapsearch -b "dc=enterprise,dc=local" "uid=jsmith"

# Efficient - searches only user OU
ldapsearch -b "ou=users,dc=enterprise,dc=local" "uid=jsmith"
```

**Filter Optimization:**
```bash
# Bad - OR at top level, searches both branches
(|(uid=*)(cn=*))

# Good - AND with specific match
(&(objectClass=posixAccount)(uid=j*))
```

### Caching

**Client-side Caching:**
- NSS caching daemon (nscd)
- Reduces server load
- Configurable TTL

```bash
# View cache stats
nscd -g
```

**Server-side Caching:**
- MDB (Memory-Mapped Database) caching
- Configurable cache size

```
dbconfig set_cachesize 0 268435456 1    # 256MB
```

---

## Data Consistency

### Backup and Recovery

**Full Backup:**
```bash
slapcat -b "dc=enterprise,dc=local" > backup.ldif
```

**Incremental Backup:**
```bash
# Backup entries modified since timestamp
ldapsearch ... "modifyTimestamp>=20240101000000Z"
```

**Recovery:**
```bash
systemctl stop slapd
rm -rf /var/lib/ldap/*
slapadd -l backup.ldif
systemctl start slapd
```

### Transaction Handling

- LDAP operations are atomic (all-or-nothing)
- Multi-operation transactions via transactions overlay
- Consistency maintained across simultaneous writes
- Replication uses contextCSN for ordering

### Data Validation

**Entry Validation:**
- Object class requirements enforced
- Attribute schema validation
- POSIX UID/GID uniqueness (configurable)

**Referential Integrity:**
- Group member references validated
- Manager references validated
- Cascade delete configurable

---

## Advanced Topics

### Schema Extensions

Adding custom attributes:
```
attributeType ( 1.3.6.1.4.1.12345.1.1
  NAME 'employeeID'
  DESC 'Employee unique identifier'
  EQUALITY caseIgnoreMatch
  SYNTAX 1.3.6.1.4.1.1466.115121.1.15
  SINGLE-VALUE
)

objectClass ( 1.3.6.1.4.1.12345.2.1
  NAME 'employeeRecord'
  STRUCTURAL
  SUP person
  MUST employeeID
  MAY department
)
```

### Overlays

Advanced functionality:
- **syncprov** - Replication support
- **refint** - Referential integrity
- **ppolicy** - Password policy enforcement
- **unique** - Attribute uniqueness
- **audit** - Audit logging

---

## References

- RFC 2307 - LDAP User/Group Schema
- RFC 2798 - Internet Organization Person Schema
- RFC 4876 - Access Control in LDAP
- OpenLDAP Admin Guide
