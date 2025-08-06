```
                         ┌────────────────────────┐
                         │   External Clients     │
                         │  (kubectl, curl, etc)  │
                         └──────────┬─────────────┘
                                    │ HTTPS (port 6443)
                                    ▼
                         ┌────────────────────────┐
                         │   Load Balancer (LB)   │
                         │   [haproxy:6443/tcp]   │
                         └──────────┬─────────────┘
                   ┌───────────────┴───────────────┐
                   ▼                               ▼
       ┌─────────────────────┐           ┌─────────────────────┐
       │  controlplane01     │           │  controlplane02     │
       │  ────────────────   │           │  ────────────────   │
       │  /usr/local/bin     │           │  /usr/local/bin     │
       │   ├─ kube-apiserver │           │   ├─ kube-apiserver │
       │   ├─ kube-scheduler │           │   ├─ kube-scheduler │
       │   └─ kube-ctrl-mgr  │           │   └─ kube-ctrl-mgr  │
       │                     │           │                     │
       │  /etc/systemd/system│           │  /etc/systemd/system│
       │   ├─ kube-*.service │           │   ├─ kube-*.service │
       │                     │           │                     │
       │  /var/lib/kubernetes│           │  /var/lib/kubernetes│
       │   ├─ pki/*.crt/key  │           │   ├─ pki/*.crt/key  │
       │   └─ *.kubeconfig   │           │   └─ *.kubeconfig   │
       │                     │           │                     │
       └─────────────────────┘           └─────────────────────┘
                   │                               │
                   └─────────┬─────────┬───────────┘
                             │         │
                             ▼         ▼
                      ┌────────────────────┐
                      │      etcd (on      │
                      │ controlplane01/02) │
                      └────────────────────┘
```


Loadbalancer

```

                        ┌──────────────────────────────┐
                        │         curl https://...     │
                        │         (to port 6443)       │
                        └─────────────┬────────────────┘
                                      │
                         Client sends TCP request
                                      │
                                      ▼
                     ┌────────────────────────────────┐
                     │         HAProxy (Load Balancer)│
                     │  - Listens on :6443            │
                     │  - option tcp-check            │
                     │  - balance roundrobin          │
                     └─────┬─────────────┬────────────┘
                           │             │
              Health Check ▼             ▼ Health Check
                       ┌───────┐     ┌────────┐
                       │ CP01 │     │  CP02  │   (Control Planes)
                       └───────┘     └────────┘
                          ↑              ↑
       ┌──────────┐       └────┬──┬──────┘       ┌──────────┐
       │ rise 2   │            │  │              │ fall 3   │
       │ fall 3   │◄───────────┘  └──────────────► (DOWN)   │
       └──────────┘                              └──────────┘

   HAProxy chooses healthy server (e.g., CP01) based on roundrobin
                     and forwards the client's TCP request.
```