```
╔══════════════════════════════════════════════════════════════════════╗
║                         CONTROL PLANE (controlplane01)               ║
╚══════════════════════════════════════════════════════════════════════╝

 [Step 1] Create Bootstrap Token
 ┌────────────────────────────────────────────────────────────┐
 │ bootstrap-token-07401b (07401b.f395accd246ae52d)           │
 │ - Authenticates kubelet to API server                      │
 │ - Belongs to group: system:bootstrappers:worker            │
 └────────────────────────────────────────────────────────────┘

 [Step 2–4] Create ClusterRoleBindings
 ┌────────────────────────────────────────────────────────────┐
 │ ClusterRoleBinding: create-csrs-for-bootstrapping          │
 │   Group: system:bootstrappers                              │
 │   Role: system:node-bootstrapper                           │
 │   Purpose: Allow submitting CSR                            │
 └────────────────────────────────────────────────────────────┘

 ┌────────────────────────────────────────────────────────────┐
 │ ClusterRoleBinding: auto-approve-csrs-for-group            │
 │   Group: system:bootstrappers                              │
 │   Role: certificatesigningrequests:nodeclient              │
 │   Purpose: Auto-approve kube-apiserver-client-kubelet CSR  │
 └────────────────────────────────────────────────────────────┘

 ┌────────────────────────────────────────────────────────────┐
 │ ClusterRoleBinding: auto-approve-renewals-for-nodes        │
 │   Group: system:nodes                                      │
 │   Role: certificatesigningrequests:selfnodeclient          │
 │   Purpose: Auto-approve renewals (once joined)             │
 └────────────────────────────────────────────────────────────┘

 [Controller Components]
 ┌────────────────────────────────────────────────────────────┐
 │ API Server:                                                │
 │   - Exposes Certificates API                               │
 │   - Token auth enabled (--enable-bootstrap-token-auth)     │
 └────────────────────────────────────────────────────────────┘

 ┌────────────────────────────────────────────────────────────┐
 │ Controller Manager:                                        │
 │   - Signs CSRs with CA cert/key                            │
 │   - Uses:                                                  │
 │       --cluster-signing-cert-file                          │
 │       --cluster-signing-key-file                           │
 └────────────────────────────────────────────────────────────┘

                        ▼ Authenticates using token
╔══════════════════════════════════════════════════════════════════════╗
║                            WORKER NODE (node02)                      ║
╚══════════════════════════════════════════════════════════════════════╝

 [Step 5] Install binaries
 ┌────────────────────────────┐
 │ kubelet, kube-proxy        │
 └────────────────────────────┘

 [Step 6] Create bootstrap-kubeconfig
 ┌────────────────────────────────────────────────────┐
 │ bootstrap-kubeconfig:                              │
 │ - Contains CA cert and token                       │
 │ - Server: https://${LOADBALANCER}:6443             │
 └────────────────────────────────────────────────────┘

 [Step 7] kubelet-config.yaml
 ┌────────────────────────────────────────────────────┐
 │ Key settings:                                      │
 │ - serverTLSBootstrap: true                         │
 │ - rotateCertificates: true                         │
 └────────────────────────────────────────────────────┘

 [Step 8] Start kubelet
 ┌────────────────────────────────────────────────────┐
 │ kubelet.service:                                   │
 │ - Uses bootstrap-kubeconfig                        │
 │ - Generates CSR (client & serving cert)            │
 │ - Stores certs in /var/lib/kubelet/pki             │
 └────────────────────────────────────────────────────┘

                        ▼
       Sends CSR to Certificates API via API server

                       ◄── Auto-approved (client CSR)
                       │
                       └── Manual approval (serving CSR)
                             by admin:
                             kubectl certificate approve csr-XXXX

 [Step 9] kube-proxy Setup
 ┌────────────────────────────────────────────────────┐
 │ kube-proxy-config.yaml & kube-proxy.service        │
 │ - Uses static kubeconfig                           │
 └────────────────────────────────────────────────────┘

 [Step 10] Start services
 ┌────────────────────────────────────────┐
 │ sudo systemctl start kubelet kube-proxy│
 └────────────────────────────────────────┘

 [Step 11] Admin approves serving CSR manually
 ┌────────────────────────────────────────────────────┐
 │ kubectl get csr --kubeconfig admin.kubeconfig      │
 │ kubectl certificate approve csr-7k8nh              │
 └────────────────────────────────────────────────────┘

 Final Verification:
 ┌────────────────────────────────────────────────────┐
 │ kubectl get nodes                                  │
 │ Shows node02 registered (may be NotReady)          │
 └────────────────────────────────────────────────────┘
```