# MinIO Deployment Topology (Kubernetes — 3 Nodes, 4 Drives)

```
┌─────────────────────┐
│   Namespace: minio  │
└─────────┬───────────┘
          │
┌─────────┴──────────────────────────────────────────────────────────────┐
│                             Secret (minio-secret)                      │
└─────────┬──────────────────────────────────────────────────────────────┘
          │
┌─────────┴─────────────────────────────────────────────────────────────┐
│                         Headless Service: minio-headless              │
└─────────┬───────────────┬────────────────────────┬────────────────────┘
          │               │                        │
          ▼               ▼                        ▼
 ┌────────────────┐ ┌────────────────┐ ┌────────────────┐
 │ Deployment     │ │ Deployment     │ │ Deployment     │
 │ minio-node01   │ │ minio-node02   │ │ minio-node03   │
 │ nodeSelector=  │ │ nodeSelector=  │ │ nodeSelector=  │
 │ node01         │ │ node02         │ │ node03         │
 ├────────────────┤ ├────────────────┤ ├────────────────┤
 │ hostPath mount │ │ hostPath mount │ │ hostPath mount │
 │ /minio/storage │ │ /minio/storage │ │ /minio/storage │
 │ /mnt/disk2/... │ └────────────────┘ └────────────────┘
 └────────────────┘
          │
   Distributed MinIO server endpoints:
   http://node01:9000/minio/storage
   http://node01:9000/mnt/disk2/minio/storage
   http://node02:9000/minio/storage
   http://node03:9000/minio/storage

┌───────────────────────────────────────────────────────────────┐
│ Service: minio-api      (ClusterIP) port 9000 → Pod:9000       │
│ Service: minio-console  (NodePort)   port 9001/node → Pod:9001 │
└───────────────────────────────────────────────────────────────┘

┌───────────────────────────────────────────────────────────────┐
│ Ingress: minio-api-ingress       →  minio-api      port:9000  │
│ Ingress: minio-console-ingress   →  minio-console  port:9001  │
└───────────────────────────────────────────────────────────────┘
```

---

# MinIO Deployment Guide (Startup + Teardown)

> **Environment**: 3 Kubernetes nodes (`node01`, `node02`, `node03`) with the following host-path disks:
> - node01 → `/minio/storage`, `/mnt/disk2/minio/storage`  
> - node02 → `/minio/storage`  
> - node03 → `/minio/storage`  

---

## Start the MinIO Cluster

### Step 0 — SSH to each node and prepare disks

```bash
for n in node01 node02 node03; do
  echo "=== $n ==="
  if [ "$n" = "node01" ]; then
    ssh "$n" 'sudo mkdir -p /minio/storage /mnt/disk2/minio/storage && sudo chown -R 1000:1000 /minio/storage /mnt/disk2/minio/storage'
  else
    ssh "$n" 'sudo mkdir -p /minio/storage && sudo chown -R 1000:1000 /minio/storage'
  fi
done

```

Verify it with:
```bash
for n in node01 node02 node03; do
  echo "=== $n ==="
  if [ "$n" = "node01" ]; then
    ssh "$n" '
      ls -ld /minio/storage /mnt/disk2/minio/storage
    '
  else
    ssh "$n" '
      ls -ld /minio/storage
    '
  fi
done

```

### Step 1 — Apply your Kubernetes manifests

```bash
kubectl apply -f minio-cluster.yaml 
```

### Step 2 — Verify resources

```bash
kubectl get pods -n minio -o wide
kubectl get svc -n minio
kubectl get ingress -n minio
```

Expected:
- Pods: `minio-node01`, `minio-node02`, `minio-node03` (Running)
- Services: `minio-api` (ClusterIP), `minio-console` (NodePort), `minio-headless`
- Ingresses: `minio-api-ingress`, `minio-console-ingress`

```bash
kubectl logs -n minio -l app=minio
```

### Step 3 — Access Console / API

```text
API:     http://<node-ip>:9000        or via Ingress host: minio-api.local
Console: http://<node-ip>:<nodeport>  or via Ingress host: minio-console.local
```

Default login:

```
Username: minioadmin
Password: minioadmin
```

---

## Teardown Options

### Option A — Soft stop (keep data on disks)

```bash
kubectl delete deployment minio-node01 -n minio
kubectl delete deployment minio-node02 -n minio
kubectl delete deployment minio-node03 -n minio
kubectl delete svc minio-api minio-console minio-headless -n minio
```

### Option B — Full wipe (remove all + delete data)

```bash
kubectl delete deployments --all -n minio
kubectl delete svc --all -n minio
kubectl delete secret --all -n minio
kubectl delete ingress --all -n minio
kubectl delete namespace minio
```

_Wipe host disks manually:_

```bash
for n in node01 node02 node03; do echo "=== $n ==="; ssh vagrant@$n 'sudo rm -rf /minio/storage/.minio.sys /mnt/disk2/minio/storage/.minio.sys'; done
```


---

## Summary Commands

| Action              | Command                                               |
|---------------------|-------------------------------------------------------|
| Deploy              | `kubectl apply -f minio.yaml`                          |
| Check pods/services | `kubectl get all -n minio`                             |
| Stop (keep data)    | Delete Deployments + Services only                     |
| Destroy everything  | Delete Namespace + wipe host directories manually      |

---