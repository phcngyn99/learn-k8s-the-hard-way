```
                                      [ You (admin) ]
                                            │
                          Run `kubectl config set-*` commands
                                            │
                          Generates these kubeconfig files locally:
             ┌──────────────────────────────────────────────────────────────┐
             │    kube-proxy.kubeconfig                                     │
             │    kube-controller-manager.kubeconfig                        │
             │    kube-scheduler.kubeconfig                                 │
             │    admin.kubeconfig (with embedded certs)                    │
             └──────────────────────────────────────────────────────────────┘
                                            │
                          ┌─────────────────┴──────────────────┐
                          │                                    │
              Distribute to worker nodes             Distribute to controller nodes
        ┌───────────────────────────────┐       ┌────────────────────────────────────────┐
        │    node01                     │       │   controlplane01                        │
        │    node02                     │       │   controlplane02                        │
        └───────────────────────────────┘       └────────────────────────────────────────┘
                          │                                    │
        Each receives:                                    Each receives:
        - kube-proxy.kubeconfig                           - admin.kubeconfig
                                                          - kube-controller-manager.kubeconfig
                                                          - kube-scheduler.kubeconfig
                          │                                    │
        Worker connects to:                             Controllers connect to:
        https://${LOADBALANCER}:6443                    https://127.0.0.1:6443
```