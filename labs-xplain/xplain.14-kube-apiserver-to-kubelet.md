```
+-------------+     HTTPS      +-------------+     HTTPS      +-------------+
|  kubectl    | ─────────────▶ | API Server  | ─────────────▶ |   Kubelet   |
| (your cmd)  |                | (control)   |                | (on worker) |
+-------------+                +-------------+                +-------------+
      │                              1. Authentication & Authorization         │
      │                              2. Admission Control (RBAC, etc.)         │
      │                                                                        │
      ▼                                                                    CRI ▼
                                                          3. Kubelet performs SubjectAccessReview
                                                                        +-------------+
                                                                        | containerd  |
                                                                        +-------------+
                                                                            │
                                                         Execute command    |
                                                                            ▼
                                                                        +-------------+
                                                                        | container   |


[API Server]
    |
    | --(uses client cert as "kube-apiserver")-->
    |
  [Kubelet on Node]
    |
    | <-- checks RBAC via Webhook to API server
    |
  [RBAC API Server]
    |
    | -- finds ClusterRoleBinding: system:kube-apiserver
    | -- finds ClusterRole: system:kube-apiserver-to-kubelet
    |
    Authorized!


[You: kubectl apply -f pod.yaml]
           │
           ▼
  ┌────────────────────────┐
  │    Kubernetes API      │
  │        Server          │◄─── AuthN/AuthZ + Admission Control
  └────────────────────────┘
           │
           ▼
  ┌────────────────────────┐
  │        etcd            │   <- stores the pod spec
  └────────────────────────┘
           │
           ▼
  ┌────────────────────────┐
  │      Scheduler         │  <- assigns a node (e.g., node01)
  └────────────────────────┘
           │
           ▼
  ┌────────────────────────┐
  │   Updated Pod Spec     │  <- now includes nodeName: node01
  └────────────────────────┘
           │
           ▼
  ~ Pod assigned to node01 ~

                       (Worker Node: node01)
                            │
                            ▼
                    ┌────────────────┐
                    │    kubelet     │◄── polls API server
                    └────────────────┘
                            │
        ┌───────────────────┴───────────────────┐
        ▼                                       ▼
  ┌─────────────┐                      ┌────────────────┐
  │  containerd │◄───via CRI──────────│  Pod sandbox    │
  └─────────────┘                      └────────────────┘
        │                                       │
        ▼                                       ▼
  ┌─────────────┐                      ┌────────────────┐
  │ Pull images │                      │  App container │
  └─────────────┘                      └────────────────┘
                                                ▲
                                                │
                                       ┌────────┴───────┐
                                       │   CNI (Weave)  │ <- pod network
                                       └────────────────┘

```