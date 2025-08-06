```
+-------------------------------------------+
|   Kubernetes Worker Node Setup (node01,   |
|              node02)                     |
+-------------------------------------------+
              |
              v
+------------------------------+
| Step 1: System Preparation   |
+------------------------------+
| - Update apt packages        |
| - Install prereqs:           |
|   apt-transport-https,       |
|   ca-certificates, curl      |
+------------------------------+
              |
              v
+-------------------------------------------+
| Step 2: Kernel Modules & Sysctl Settings  |
+-------------------------------------------+
| Enable container networking support:      |
| - Load modules: overlay, br_netfilter     |
| - Set sysctl for bridge traffic & IP fwd  |
|   net.bridge.bridge-nf-call-iptables=1    |
|   net.bridge.bridge-nf-call-ip6tables=1   |
|   net.ipv4.ip_forward=1                   |
+-------------------------------------------+
              |
              v
+--------------------------------+
| Step 3: Add Kubernetes Repo    |
+--------------------------------+
| - Get latest stable K8s version|
| - Add GPG signing key          |
| - Add apt repo for K8s tools   |
+--------------------------------+
              |
              v
+-------------------------------------------------+
| Step 4: Install Required Packages               |
+-------------------------------------------------+
| - containerd         (container runtime)        |
| - kubernetes-cni     (networking)               |
| - kubectl            (for kubeconfig init)      |
| - ipvsadm, ipset     (for network management)   |
+-------------------------------------------------+
              |
              v
+-------------------------------------------------------------+
| Step 5: Configure containerd                                |
+-------------------------------------------------------------+
| - Create default config:                                    |
|   containerd config default                                 |
| - Replace: SystemdCgroup = false --> true                   |
|   (use sed to modify config.toml)                           |
| - Reason: Kubernetes uses systemd for cgroup mgmt           |
|   If skipped → pods crashloop, kubelet fails to talk to API |
+-------------------------------------------------------------+
              |
              v
+------------------------------+
| Step 6: Restart containerd   |
+------------------------------+
| - Apply new configuration    |
+------------------------------+
              |
              v
+------------------------------+
| Next: Bootstrap Worker Node  |
+------------------------------+
```