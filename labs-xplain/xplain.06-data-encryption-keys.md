```
                                    [ You (admin) ]
                                           │
                      Step 1: Generate a 32-byte base64 encryption key
                            ENCRYPTION_KEY=$(head -c 32 /dev/urandom | base64)
                                           │
                                           ▼
                           Step 2: Create encryption-config.yaml
   ┌───────────────────────────────────────────────────────────────────────┐
   │ encryption-config.yaml                                                │
   │                                                                       │
   │ kind: EncryptionConfig                                                │
   │ apiVersion: v1                                                        │
   │ resources:                                                            │
   │ - resources:                                                          │
   │     - secrets                                                         │
   │   providers:                                                          │
   │     - aescbc:                                                         │
   │         keys:                                                         │
   │         - name: key1                                                  │
   │           secret: <your generated key>                                │
   │     - identity: {} (fallback, no encryption)                          │
   └───────────────────────────────────────────────────────────────────────┘
                                           │
                    Step 3: Copy config to all controller nodes
                    ┌───────────────────────────┬───────────────────────────┐
                    ▼                           ▼                           ▼
           [ controlplane01 ]          [ controlplane02 ]           (...future nodes)
                                          
                    Each gets: `encryption-config.yaml` in home dir

                    Step 4: Move file to system path on each controller
                    ┌───────────────────────────┬───────────────────────────┐
                    ▼                           ▼
     /var/lib/kubernetes/encryption-config.yaml   /var/lib/kubernetes/encryption-config.yaml
     (used later by kube-apiserver via --encryption-provider-config flag)

```