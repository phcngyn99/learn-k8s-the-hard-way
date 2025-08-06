STEP 1: Create CA (Root of Trust)
```
─────────────────────────────────────────────────────────────
Command:                 Output File:       Meaning:
--------                 ------------       -------
openssl genrsa -out ca.key 2048
                        └── ca.key          CA private key (secret stamp)

openssl req -new -key ca.key -subj "/CN=KUBERNETES-CA/O=Kubernetes" -out ca.csr
                        └── ca.csr          CA applies for its own ID (CSR)

openssl x509 -req -in ca.csr -signkey ca.key -CAcreateserial -out ca.crt -days 1000
                        └── ca.crt          CA self-issues certificate (passport)
```

```
ASCII view:
   ┌───────────┐       creates       ┌────────┐
   │  ca.key   │ ─────────────────▶ │ ca.csr │
   └───────────┘                    └────────┘
        │                               │
        └── signs ──────────────────────┘
                       ▼
                  ┌────────┐
                  │ ca.crt │   ◀── Trusted CA cert
                  └────────┘
```

STEP 2: Create Admin User Certificate
```
─────────────────────────────────────────────────────────────
Command:                 Output File:       Meaning:
--------                 ------------       -------
openssl genrsa -out admin.key 2048
                        └── admin.key       Admin private key (user’s seal)

openssl req -new -key admin.key -subj "/CN=admin/O=system:masters" -out admin.csr
                        └── admin.csr       Admin applies for cert

openssl x509 -req -in admin.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out admin.crt -days 1000
                        └── admin.crt       Admin gets signed cert (passport)
```
```
ASCII view:
   ┌────────────┐    ┌───────────┐
   │ admin.key  │──▶ │ admin.csr │──┐
   └────────────┘    └───────────┘  │
                                    ▼
        Signed using:         ┌────────┐
        ca.crt + ca.key ───▶  │admin.crt│
                              └────────┘

```
Final Structure in Your Folder:
```
─────────────────────────────────────────────────────────────
Directory:
├── ca.key        ← CA private key (DO NOT share)
├── ca.crt        ← CA public cert (shared with others)
├── ca.csr        ← CA's request (optional to keep)
├── admin.key     ← Admin's private key
├── admin.csr     ← Admin's cert request
├── admin.crt     ← Admin's signed cert
```