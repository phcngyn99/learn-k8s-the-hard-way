```
┌────────────────────────────────────┐
│           controlplane01           │
└────────────────────────────────────┘
        |
        | 1. Generate TLS certificate and key for node01
        |    - node01.key  (private key)
        |    - node01.crt  (certificate signed by ca.crt)
        |    - Identity: CN=system:node:node01, O=system:nodes
        |
        | 2. Generate kubelet kubeconfig:
        |    - Includes node01.crt, node01.key, and ca.crt
        |
        | 3. Generate kube-proxy certificate and kubeconfig
        |    - Similar process: signed with ca.crt
        |
        | 4. Copy to node01:
        |    - node01.crt, node01.key, node01.kubeconfig
        |    - kube-proxy.crt, kube-proxy.key, kube-proxy.kubeconfig
        |    - ca.crt (cluster Certificate Authority)
        V
┌────────────────────────────────────┐
│               node01               │
└────────────────────────────────────┘
        |
        | 5. Install kubelet and kube-proxy binaries
        |
        | 6. Move certs and configs to correct paths:
        |    - /var/lib/kubelet/kubelet.kubeconfig
        |    - /var/lib/kube-proxy/kube-proxy.kubeconfig
        |    - /var/lib/kubernetes/pki/ for all certs and keys
        |
        | 7. Configure and start systemd services:
        |    - kubelet.service
        |    - kube-proxy.service
        |
        | 8. kubelet and kube-proxy use certificates to:
        |    - Authenticate to the API server
        |    - Be authorized by the control plane
        V
┌────────────────────────────────────┐
│           controlplane01           │
└────────────────────────────────────┘
        |
        | 9. Verify node join:
        |    - kubectl get nodes --kubeconfig admin.kubeconfig
        |    - node01 appears as "NotReady" (waiting for networking)

```


Load balancer
```
                         +----------------------+
                         |  Load Balancer (LB)  |
                         |  ${LOADBALANCER}:6443 |
                         +----------+-----------+
                                    |
           +------------------------+------------------------+
           |                        |                        |
+-------------------+   +-------------------+   +-------------------+
|   control01        |   |   control02        |   |   control03        |
|  kube-apiserver    |   |  kube-apiserver    |   |  kube-apiserver    |
|  CA signer (PKI)   |   |     (same CA)      |   |     (same CA)      |
+-------------------+   +-------------------+   +-------------------+

                 ^                                         
                 |  HTTPS (authenticated via client cert signed by CA)
                 |
          +------+------+
          |   node01     |
          | kubelet +    |   ← uses `node01.kubeconfig`
          | kube-proxy   |
          +--------------+
```