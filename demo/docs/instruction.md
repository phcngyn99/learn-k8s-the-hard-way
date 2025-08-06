### 0. Intro

This is a setup with 3 machines. 1 acts as Control Plane, Worker and Load Balancer (Optional) for the cluster - node01 in this situation. The rest are Workers

Install Cockpit for eaiser monitoring
```bash
sudo apt install cockpit -y
sudo systemctl enable --now cockpit.socket
sudo ufw allow 9090/tcp
```


### 1.Passwordless login between the nodes

In each node:

Install SSH
```bash
sudo apt update
sudo apt install openssh-client openssh-server -y
```

Start SSH as system service
```bash
sudo systemctl enable ssh
sudo systemctl start ssh
sudo systemctl status ssh
```

Create SSH Private Key
```bash
ssh-keygen -t rsa -N "" -f ~/.ssh/id_rsa
ls ~/.ssh/id_rsa
```

Create passwordless login to a target machine
```bash
ssh-copy-id -o StrictHostKeyChecking=no <user>@<ip>
```

After successfuly login into each node, we should save the IP somewhere for querying to insert as certificate Subject Alternative Names (SANs) later

In each node:

Save the IP to the shell environment *(Bash in this case)*
```bash
sudo nano /etc/bash.bashrc
```
Then export the env for persistence. The IP of each node should match your IP
```bash
export NODE01=192.168.56.101
export NODE02=192.168.56.102
export NODE03=192.168.56.103

# Optional
export LOADBALANCER=192.168.56.101

export SERVICE_CIDR=10.96.0.0/24
export API_SERVICE=$(echo $SERVICE_CIDR | awk 'BEGIN {FS="."} ; { printf("%s.%s.%s.1", $1, $2, $3) }')
```


### 2. Create the CA certificate

What we will do:
```bash
+------------------------+
|     Your Private Key   |
|       (ca.key)         |
+-----------+------------+
            |
            v
+------------------------+
|   CSR (ca.csr)         |
+-----------+------------+
            |
            v
+------------------------+
| Self-Signed Cert (ca.crt) ← Valid for X days
+------------------------+
```

**This is a crudential step to sign the core component services later**

In master node:

Generate Private Key, algrorithm RSA, bit length 2048 and save to `ca.key`
```bash
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out ca.key
```

Create a new Certificate Signing Request using the previous key under and save to `ca.csr`. We will use the CN (Common Name) KUBERNETES-CA and Organization (O) Kubernetes for consistence purpose
```bash
openssl req -new -key ca.key -subj "/CN=KUBERNETES-CA/O=Kubernetes" -out ca.csr
```

Verify it with
```bash
openssl req -in ca.csr -noout -text
```

Create a Certificate by signing the Request using the created Key and save to `ca.crt`. Since we're self signing we're going to use `x509`, if not specify the *-days* flag, it's default to a short term 30 days


```bash
openssl x509 -req -in ca.csr -key ca.key -out ca.crt -days 1000
```

Verify again with
```bash
openssl x509 -in ca.crt -noout -text
```

| Method                                | Who Signs                      | Trust Level                          | Pros                                       | Cons                                               | Common Use Cases                      |
| ------------------------------------- | ------------------------------ | ------------------------------------ | ------------------------------------------ | -------------------------------------------------- | ------------------------------------- |
| **Self-Signed (`x509 -signkey`)**     | Same entity (you)              | Not trusted by clients               | Simple, fast, no CA setup                  | Not chainable, not trusted by browsers/clients     | Local dev, quick internal services    |
| **Internal CA (`openssl ca`)**        | Your own CA cert/key           | Trusted only if root CA is installed | Policy support, scalable, real CA behavior | Needs CA infra (index.txt, openssl.cnf, etc.)      | Internal PKI, private services        |
| **Intermediate CA (`x509 -CA`)**      | An intermediate CA cert        | Trusted if root CA is trusted        | Delegation, supports certificate chains    | Requires correct chain handling                    | Realistic multi-tier PKI setup        |
| **External CA (Let’s Encrypt, etc.)** | Public CA (e.g. Let's Encrypt) | Globally trusted                     | Automatically trusted, industry-standard   | Must use CA’s process, can take time or cost money | Public websites, external-facing apps |

We will then use the CA to sign the core components below

| Component                 | Common CN / O                       | Notes                                                            |
| ------------------------- | ----------------------------------- | ---------------------------------------------------------------- |
| `admin`                   | `CN=admin, O=system:masters`        | Needed for `kubectl` admin access                                |
| `kube-controller-manager` | `CN=system:kube-controller-manager` | Used by the controller manager                                   |
| `kube-scheduler`          | `CN=system:kube-scheduler`          | Used by the scheduler                                            |
| `kubelet`                 | `CN=system:node:<node-name>`        | Used by kubelets                                                 |
| `apiserver` (server cert) | `CN=kube-apiserver` (with SANs)     | Used by API server, has SANs like `localhost`, `127.0.0.1`, etc. |


### 3. The `kubectl` certificate

Generate the ADMIN cert for the core components communication: `admin.key`, `admin.csr`, `admin.crt`. Since K8S is strictly in naming, we must pass in the *-subj "/CN=admin/O=system:masters"* to make sure the admin permission

This helps us perform ADMIN privillege when using `kubectl`. **Also we must use the CA cert and key to sign this ADMIN cert**
```bash
{
    openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out admin.key

    openssl req -new -key admin.key -subj "/CN=admin/O=system:masters" -out admin.csr

    openssl x509 -req -in admin.csr -CA ca.crt -CAkey ca.key -out admin.crt -days 1000
}
```

### 4. The `kubeblet` certificate

-- tobe

### 5. The `kube-controller-manager` certificate

```bash
{
    openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out kube-controller-manager.key

    openssl req -new -key kube-controller-manager.key -subj "/CN=system:kube-controller-manager/O=system:kube-controller-manager" -out kube-controller-manager.csr

    openssl x509 -req -in kube-controller-manager.csr -CA ca.crt -CAkey ca.key -out kube-controller-manager.crt -days 1000
}
```

### 6. The `kube-proxy` certificate

```bash
{
    openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out kube-proxy.key

    openssl req -new -key kube-proxy.key -subj "/CN=system:kube-proxy/O=system:node-proxier" -out kube-proxy.csr

    openssl x509 -req -in kube-proxy.csr -CA ca.crt -CAkey ca.key -out kube-proxy.crt -days 1000
}
```

### 7. The `kube-scheduler` certificate

```bash
{
    openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out kube-scheduler.key

    openssl req -new -key kube-scheduler.key -subj "/CN=system:kube-scheduler/O=system:kube-scheduler" -out kube-scheduler.csr

    openssl x509 -req -in kube-scheduler.csr -CA ca.crt -CAkey ca.key -out kube-scheduler.crt -days 1000
}
```

### 8. The `kube-apiserver` certificate

Openssl can not take the command line param, so we will use a config file (openssl.cnf) for convinence. In the IP section, this should be an incremental number indicating the services that can point to `API Server`

```bash
cat > openssl.cnf <<EOF
[req]
req_extensions = v3_req
distinguished_name = req_distinguished_name
[req_distinguished_name]
[v3_req]
basicConstraints = critical, CA:FALSE
keyUsage = critical, nonRepudiation, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName = @alt_names
[alt_names]
DNS.1 = kubernetes
DNS.2 = kubernetes.default
DNS.3 = kubernetes.default.svc
DNS.4 = kubernetes.default.svc.cluster
DNS.5 = kubernetes.default.svc.cluster.local
IP.1 = ${API_SERVICE}
IP.2 = ${NODE01}
IP.3 = ${LOADBALANCER}
IP.4 = 127.0.0.1
EOF
```

```bash
{
    openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out kube-apiserver.key

    openssl req -new -key kube-apiserver.key  -subj "/CN=kube-apiserver/O=Kubernetes" -out kube-apiserver.csr -config openssl.cnf

    openssl x509 -req -in kube-apiserver.csr -CA ca.crt -CAkey ca.key -out kube-apiserver.crt -extensions v3_req -extfile openssl.cnf -days 1000
}
```

### 9. The `apiserver-kublet` certificate

```bash
cat > openssl-kubelet.cnf <<EOF
[req]
req_extensions = v3_req
distinguished_name = req_distinguished_name
[req_distinguished_name]
[v3_req]
basicConstraints = critical, CA:FALSE
keyUsage = critical, nonRepudiation, digitalSignature, keyEncipherment
extendedKeyUsage = clientAuth
EOF
```

```bash
{
    openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out apiserver-kubelet-client.key

    openssl req -new -key apiserver-kubelet-client.key -subj "/CN=kube-apiserver-kubelet-client/O=system:masters" -out apiserver-kubelet-client.csr -config openssl-kubelet.cnf

    openssl x509 -req -in apiserver-kubelet-client.csr -CA ca.crt -CAkey ca.key -out apiserver-kubelet-client.crt -extensions v3_req -extfile openssl-kubelet.cnf -days 1000
}
```

### 10. The `etcd` certificate

The IP section should be the same logic as the `API Server`. Since `ETCD` is a distributed key-pair storage. We must address all the IPs that are part of the `ETCD` cluster

```bash
cat > openssl-etcd.cnf <<EOF
[req]
req_extensions = v3_req
distinguished_name = req_distinguished_name
[req_distinguished_name]
[ v3_req ]
basicConstraints = CA:FALSE
keyUsage = nonRepudiation, digitalSignature, keyEncipherment
subjectAltName = @alt_names
[alt_names]
IP.1 = ${NODE01}
IP.2 = 127.0.0.1
EOF
```

```bash
{
    openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out etcd-server.key

    openssl req -new -key etcd-server.key -subj "/CN=etcd-server/O=Kubernetes" -out etcd-server.csr -config openssl-etcd.cnf

    openssl x509 -req -in etcd-server.csr -CA ca.crt -CAkey ca.key -out etcd-server.crt -extensions v3_req -extfile openssl-etcd.cnf -days 1000
}
```

### 11. The `service-account` certificate
The Kubernetes Controller Manager leverages a key pair to generate and sign service account tokens
```bash
{
    openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out service-account.key

    openssl req -new -key service-account.key -subj "/CN=service-accounts/O=Kubernetes" -out service-account.csr

     openssl x509 -req -in service-account.csr -CA ca.crt -CAkey ca.key -out service-account.crt -days 1000
}
```

### 12. Distribute the certificate
The Control Plane will have the following certificates and keys:
- `ca.crt`, `ca.key`  
- `kube-apiserver.crt`, `kube-apiserver.key`  
- `apiserver-kubelet-client.crt`, `apiserver-kubelet-client.key`  
- `service-account.crt`, `service-account.key`  
- `etcd-server.crt`, `etcd-server.key`  
- `kube-controller-manager.crt`, `kube-controller-manager.key`  
- `kube-scheduler.crt`, `kube-scheduler.key`  

The Worker node will have the following:
- `ca.crt`  
- `kube-proxy.crt`, `kube-proxy.key`

```bash
for instance in node02 node03 ; do
  scp ca.crt kube-proxy.crt kube-proxy.key ${instance}:~/
done
```

---

### 13. The `kubeconfig` files

In master node:

Install `kubectl`
```bash
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
chmod +x kubectl
sudo mv kubectl /usr/local/bin/

kubectl version --client
```

In this section, we will create the kubeconfig using kubectl first, later on we will move the certificate to the right directory according to the configs. 

So currently we will use the path `/var/lib/kubernetes` alots. For the core components, the certificate will mainly placed at `/var/lib/kubernetes/pki`

`kube-proxy.kubeconfig`
```bash
{
  kubectl config set-cluster kubernetes-the-hard-way \
    --certificate-authority=/var/lib/kubernetes/pki/ca.crt \
    --server=https://${LOADBALANCER}:6443 \
    --kubeconfig=kube-proxy.kubeconfig

  kubectl config set-credentials system:kube-proxy \
    --client-certificate=/var/lib/kubernetes/pki/kube-proxy.crt \
    --client-key=/var/lib/kubernetes/pki/kube-proxy.key \
    --kubeconfig=kube-proxy.kubeconfig

  kubectl config set-context default \
    --cluster=kubernetes-the-hard-way \
    --user=system:kube-proxy \
    --kubeconfig=kube-proxy.kubeconfig

  kubectl config use-context default --kubeconfig=kube-proxy.kubeconfig
}
```

`kube-controller-manager.kubeconfig`
```bash
{
  kubectl config set-cluster kubernetes-the-hard-way \
    --certificate-authority=/var/lib/kubernetes/pki/ca.crt \
    --server=https://127.0.0.1:6443 \
    --kubeconfig=kube-controller-manager.kubeconfig

  kubectl config set-credentials system:kube-controller-manager \
    --client-certificate=/var/lib/kubernetes/pki/kube-controller-manager.crt \
    --client-key=/var/lib/kubernetes/pki/kube-controller-manager.key \
    --kubeconfig=kube-controller-manager.kubeconfig

  kubectl config set-context default \
    --cluster=kubernetes-the-hard-way \
    --user=system:kube-controller-manager \
    --kubeconfig=kube-controller-manager.kubeconfig

  kubectl config use-context default --kubeconfig=kube-controller-manager.kubeconfig
}
```

`kube-scheduler.kubeconfig`
```bash
{
  kubectl config set-cluster kubernetes-the-hard-way \
    --certificate-authority=/var/lib/kubernetes/pki/ca.crt \
    --server=https://127.0.0.1:6443 \
    --kubeconfig=kube-scheduler.kubeconfig

  kubectl config set-credentials system:kube-scheduler \
    --client-certificate=/var/lib/kubernetes/pki/kube-scheduler.crt \
    --client-key=/var/lib/kubernetes/pki/kube-scheduler.key \
    --kubeconfig=kube-scheduler.kubeconfig

  kubectl config set-context default \
    --cluster=kubernetes-the-hard-way \
    --user=system:kube-scheduler \
    --kubeconfig=kube-scheduler.kubeconfig

  kubectl config use-context default --kubeconfig=kube-scheduler.kubeconfig
}
```

`admin.kubeconfig`
```bash
{
  kubectl config set-cluster kubernetes-the-hard-way \
    --certificate-authority=ca.crt \
    --embed-certs=true \
    --server=https://127.0.0.1:6443 \
    --kubeconfig=admin.kubeconfig

  kubectl config set-credentials admin \
    --client-certificate=admin.crt \
    --client-key=admin.key \
    --embed-certs=true \
    --kubeconfig=admin.kubeconfig

  kubectl config set-context default \
    --cluster=kubernetes-the-hard-way \
    --user=admin \
    --kubeconfig=admin.kubeconfig

  kubectl config use-context default --kubeconfig=admin.kubeconfig
}
```

After generate the `kubeconfig` files, we need to populate the files among the nodes

The Control Plane will have the following configs:
- `admin.kubeconfig`
- `kube-controller-manager.kubeconfig`
- `kube-scheduler.kubeconfig`  

The Worker node will have the following:
- `kube-proxy.kubeconfig`

```bash
for instance in node02 node03; do
  scp kube-proxy.kubeconfig ${instance}:~/
done
```

### 14. The `etcd` config files

`etcd` is the place where K8s stores a variety of data like  cluster state, application configurations, and secrets. To use it we will need to create the config with secure encryption

```bash
ENCRYPTION_KEY=$(head -c 32 /dev/urandom | base64)

cat > encryption-config.yaml <<EOF
kind: EncryptionConfig
apiVersion: v1
resources:
  - resources:
      - secrets
    providers:
      - aescbc:
          keys:
            - name: key1
              secret: ${ENCRYPTION_KEY}
      - identity: {}
EOF
```

Move it to the desired directory
```bash
{
    sudo mkdir -p /var/lib/kubernetes/
    sudo mv encryption-config.yaml /var/lib/kubernetes/
}
```

*Note that if you have multiple control plane, each has a running etcd, you must move the config to each control plane*

In the previous section, we have config the `kubeconfig` but have not create the real directory for holding the certificate. Now we will create the directory to hold `etcd` config and `ca`

Create the directory `/var/lib/kubernetes/pki`,`/etc/etcd` and `/var/lib/etcd`. Then place the `ca.crt` certificate in that directory
```bash
{
    sudo mkdir -p /etc/etcd /var/lib/etcd /var/lib/kubernetes/pki
    sudo cp etcd-server.key etcd-server.crt /etc/etcd/
    sudo cp ca.crt /var/lib/kubernetes/pki/
}
```

Granting the root permission for secure and create the shortcut of `ca.crt` from `/var/lib/kubernetes/pki` to `/etc/etcd/ca.crt`
```bash
{
    sudo chown root:root /etc/etcd/*
    sudo chmod 600 /etc/etcd/*
    sudo chown root:root /var/lib/kubernetes/pki/*
    sudo chmod 600 /var/lib/kubernetes/pki/*

    sudo ln -s /var/lib/kubernetes/pki/ca.crt /etc/etcd/ca.crt
}
```

After this step, we should have something like this
```bash
ls -R -l /var/lib/kubernetes
ls -R -l /etc/etcd
```

Expected output
```bash
/var/lib/kubernetes:
total 8
-rw-rw-r-- 1 vagrant vagrant  240 Jul 29 13:34 encryption-config.yaml
drwxr-xr-x 2 root    root    4096 Jul 29 13:52 pki

/var/lib/kubernetes/pki:
total 4
-rw------- 1 root root 1058 Jul 29 13:52 ca.crt
/etc/etcd:
total 8
lrwxrwxrwx 1 root root   30 Jul 29 13:52 ca.crt -> /var/lib/kubernetes/pki/ca.crt
-rw------- 1 root root 1289 Jul 29 13:52 etcd-server.crt
-rw------- 1 root root 1704 Jul 29 13:52 etcd-server.key
```

### 15. Boostrapping the `etcd`

We will use the `etcd` version v3.5.9. If install this in multiple control plane, the environment variable `ETCD_NAME` is needed to distinguish between the control plane

Install `etcd` binary file

```bash
{
    ETCD_VERSION="v3.5.9"
    ETCD_NAME=$(hostname -s)

    wget -q --show-progress --https-only --timestamping \
    "https://github.com/coreos/etcd/releases/download/${ETCD_VERSION}/etcd-${ETCD_VERSION}-linux-amd64.tar.gz"

    tar -xvf etcd-${ETCD_VERSION}-linux-amd64.tar.gz
    sudo mv etcd-${ETCD_VERSION}-linux-amd64/etcd* /usr/local/bin/
}
```

Create the systemd unit file. This unit file is placed at `/etc/systemd/system/` and will be run at daemon, the file requires a valid structure of unit file. 

*Note that the `--name` and `--initial-cluster` should be matched, or at least contains in the list of `--initial-cluster`. For this step, we only use one control plane, so only one etcd is deployed. Thus, the 2 mentioned params is set to the host name of the machine using $(hostname -s). Also the port `2379` is used for client communication and `2380` is used for peer communication - aka communication between `etcd` node in an `etcd` cluster*


```bash
cat <<EOF | sudo tee /etc/systemd/system/etcd.service
[Unit]
Description=etcd
Documentation=https://github.com/coreos

[Service]
ExecStart=/usr/local/bin/etcd \\
  --name $(hostname -s) \\
  --cert-file=/etc/etcd/etcd-server.crt \\
  --key-file=/etc/etcd/etcd-server.key \\
  --peer-cert-file=/etc/etcd/etcd-server.crt \\
  --peer-key-file=/etc/etcd/etcd-server.key \\
  --trusted-ca-file=/etc/etcd/ca.crt \\
  --peer-trusted-ca-file=/etc/etcd/ca.crt \\
  --peer-client-cert-auth \\
  --client-cert-auth \\
  --initial-advertise-peer-urls https://${NODE01}:2380 \\
  --listen-peer-urls https://${NODE01}:2380 \\
  --listen-client-urls https://${NODE01}:2379,https://127.0.0.1:2379 \\
  --advertise-client-urls https://${NODE01}:2379 \\
  --initial-cluster-token etcd-cluster-0 \\
  --initial-cluster $(hostname -s)=https://${NODE01}:2380 \\
  --initial-cluster-state new \\
  --data-dir=/var/lib/etcd
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
```

The Restart Options
| Restart   | When                               |
|-------------------|----------------------------------------------------|
| no                | Never (default)                                    |
| always            | Always, regardless of exit reason                  |
| on-success        | Only on clean exit (exit code 0)                   |
| on-failure        | On non-zero exit or signal                         |
| on-abnormal       | On signal or core dump                             |
| on-watchdog       | On watchdog timeout                                |
| on-abort          | On uncaught signal kill                            |


Start the systemctl service and enable it at boot time
```bash
{
  sudo systemctl daemon-reload
  sudo systemctl enable etcd
  sudo systemctl start etcd
}
```

Verify it with
```
sudo systemctl status etcd.service
sudo ETCDCTL_API=3 etcdctl member list \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/etcd/ca.crt \
  --cert=/etc/etcd/etcd-server.crt \
  --key=/etc/etcd/etcd-server.key
```

Expected output similar to
```bash
d94f291ab88a467c, started, demo-node01, https://192.168.56.101:2380, https://192.168.56.101:2379, false
```

### 16. Boostrapping the `control plane`

The Control Plane will have the following components:
- `kube-apiserver`
- `kube-controller-manager`
- `kube-scheduler`
- `kubectl`

Install the tools binary files
```bash
KUBE_VERSION=$(curl -L -s https://dl.k8s.io/release/stable.txt)

wget -q --show-progress --https-only --timestamping \
  "https://dl.k8s.io/release/${KUBE_VERSION}/bin/linux/amd64/kube-apiserver" \
  "https://dl.k8s.io/release/${KUBE_VERSION}/bin/linux/amd64/kube-controller-manager" \
  "https://dl.k8s.io/release/${KUBE_VERSION}/bin/linux/amd64/kube-scheduler" \
  "https://dl.k8s.io/release/${KUBE_VERSION}/bin/linux/amd64/kubectl"
```

```bash
{
  chmod +x kube-apiserver kube-controller-manager kube-scheduler kubectl
  sudo mv kube-apiserver kube-controller-manager kube-scheduler kubectl /usr/local/bin/
}
```

In the previous section we have created and moved `ca.crt` to the `/var/lib/kubernetes/pki` directory. Now we'll move the related certificates and keys for starting up the component of a `control plane`

```bash
{
  sudo mkdir -p /var/lib/kubernetes/pki

  sudo cp ca.crt ca.key /var/lib/kubernetes/pki
  for c in kube-apiserver service-account apiserver-kubelet-client etcd-server kube-scheduler kube-controller-manager
  do
    sudo mv "$c.crt" "$c.key" /var/lib/kubernetes/pki/
  done
  sudo chown root:root /var/lib/kubernetes/pki/*
  sudo chmod 600 /var/lib/kubernetes/pki/*
}
```

Moving the `kubeconfig` to `/var/lib/kubernetes/`
```bash
  sudo mv kube-controller-manager.kubeconfig kube-scheduler.kubeconfig /var/lib/kubernetes/
  sudo chmod 600 /var/lib/kubernetes/*.kubeconfig
```

After moving the needed stuffs and granting secure permission
```bash
ls -R -l /var/lib/kubernetes
```

Expected output
```bash
/var/lib/kubernetes:
total 16
-rw-rw-r-- 1 vagrant vagrant  240 Jul 29 13:34 encryption-config.yaml
-rw------- 1 vagrant vagrant  528 Jul 30 08:26 kube-controller-manager.kubeconfig
-rw------- 1 vagrant vagrant  492 Jul 29 13:14 kube-scheduler.kubeconfig
drwxr-xr-x 2 root    root    4096 Jul 30 04:17 pki

/var/lib/kubernetes/pki:
total 56
-rw------- 1 root root 1326 Jul 29 09:22 apiserver-kubelet-client.crt
-rw------- 1 root root 1704 Jul 29 09:20 apiserver-kubelet-client.key
-rw------- 1 root root 1058 Jul 30 04:17 ca.crt
-rw------- 1 root root 1708 Jul 30 04:17 ca.key
-rw------- 1 root root 1289 Jul 29 09:37 etcd-server.crt
-rw------- 1 root root 1704 Jul 29 09:33 etcd-server.key
-rw------- 1 root root 1525 Jul 29 09:14 kube-apiserver.crt
-rw------- 1 root root 1704 Jul 29 09:02 kube-apiserver.key
-rw------- 1 root root 1111 Jul 29 07:59 kube-controller-manager.crt
-rw------- 1 root root 1704 Jul 29 07:58 kube-controller-manager.key
-rw------- 1 root root 1086 Jul 29 08:16 kube-scheduler.crt
-rw------- 1 root root 1704 Jul 29 08:12 kube-scheduler.key
-rw------- 1 root root 1062 Jul 29 09:44 service-account.crt
-rw------- 1 root root 1704 Jul 29 09:42 service-account.key
```

Next we're going to define the suitable IP range for Pod and Service, following the `RFC1918`

| CIDR Block       | Size        | Notes                 |
| ---------------- | ----------- | --------------------- |
| `10.0.0.0/8`     | \~16.7M IPs | Class A private range |
| `172.16.0.0/12`  | \~1M IPs    | Class B private range |
| `192.168.0.0/16` | 65k IPs     | Class C private range |

We will use a 16bits range for both POD_CIDR and SERVICE_CIDR

```bash
POD_CIDR=10.244.0.0/16
SERVICE_CIDR=10.96.0.0/16
```
Think of Service as a Load Balancer machine, when you deploy a container in K8s you should set up the Service resolving IP 

```bash
+--------------------------- Kubernetes Cluster ---------------------------+

      POD_CIDR = 10.244.0.0/16
      SERVICE_CIDR = 10.96.0.0/16

                         +------------------------------+
                         |   ClusterIP Service          |
                         |   Name: my-api               |
                         |   IP: 10.96.0.10             |  ← from SERVICE_CIDR
                         |   Port: 8080                 |
                         +--------------+---------------+
                                        |
                             Load balances requests to:
                                        |
        +--------------------+----------+--------------------+
        |                                             |
+------------------+                     +------------------+
| my-api Pod #1    |                     | my-api Pod #2    |
| IP: 10.244.1.5   |  ← from POD_CIDR    | IP: 10.244.2.6   |  ← from POD_CIDR
+------------------+                     +------------------+


         ▲                                           ▲
         |                                           |
         |                                           |
+------------------+                      +------------------+
| Pod A (caller)   |                      | Pod B (caller)   |
| curl 10.96.0.10  |                      | curl my-api:8080 |
+------------------+                      +------------------+

+------------------------------------------------------------------------+
```

Create `kube-apiserver.service` unit file
```bash
cat <<EOF | sudo tee /etc/systemd/system/kube-apiserver.service
[Unit]
Description=Kubernetes API Server
Documentation=https://github.com/kubernetes/kubernetes

[Service]
ExecStart=/usr/local/bin/kube-apiserver \\
  --advertise-address=${NODE01} \\
  --allow-privileged=true \\
  --apiserver-count=1 \\
  --audit-log-maxage=30 \\
  --audit-log-maxbackup=3 \\
  --audit-log-maxsize=100 \\
  --audit-log-path=/var/log/audit.log \\
  --authorization-mode=Node,RBAC \\
  --bind-address=0.0.0.0 \\
  --client-ca-file=/var/lib/kubernetes/pki/ca.crt \\
  --enable-admission-plugins=NodeRestriction,ServiceAccount \\
  --enable-bootstrap-token-auth=true \\
  --etcd-cafile=/var/lib/kubernetes/pki/ca.crt \\
  --etcd-certfile=/var/lib/kubernetes/pki/etcd-server.crt \\
  --etcd-keyfile=/var/lib/kubernetes/pki/etcd-server.key \\
  --etcd-servers=https://${NODE01}:2379 \\
  --event-ttl=1h \\
  --encryption-provider-config=/var/lib/kubernetes/encryption-config.yaml \\
  --kubelet-certificate-authority=/var/lib/kubernetes/pki/ca.crt \\
  --kubelet-client-certificate=/var/lib/kubernetes/pki/apiserver-kubelet-client.crt \\
  --kubelet-client-key=/var/lib/kubernetes/pki/apiserver-kubelet-client.key \\
  --runtime-config=api/all=true \\
  --service-account-key-file=/var/lib/kubernetes/pki/service-account.crt \\
  --service-account-signing-key-file=/var/lib/kubernetes/pki/service-account.key \\
  --service-account-issuer=https://${LOADBALANCER}:6443 \\
  --service-cluster-ip-range=${SERVICE_CIDR} \\
  --service-node-port-range=30000-32767 \\
  --tls-cert-file=/var/lib/kubernetes/pki/kube-apiserver.crt \\
  --tls-private-key-file=/var/lib/kubernetes/pki/kube-apiserver.key \\
  --v=2
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
```

Create `kube-controller-manager` unit file

```bash
cat <<EOF | sudo tee /etc/systemd/system/kube-controller-manager.service
[Unit]
Description=Kubernetes Controller Manager
Documentation=https://github.com/kubernetes/kubernetes

[Service]
ExecStart=/usr/local/bin/kube-controller-manager \\
  --allocate-node-cidrs=true \\
  --authentication-kubeconfig=/var/lib/kubernetes/kube-controller-manager.kubeconfig \\
  --authorization-kubeconfig=/var/lib/kubernetes/kube-controller-manager.kubeconfig \\
  --bind-address=127.0.0.1 \\
  --client-ca-file=/var/lib/kubernetes/pki/ca.crt \\
  --cluster-cidr=${POD_CIDR} \\
  --cluster-name=kubernetes \\
  --cluster-signing-cert-file=/var/lib/kubernetes/pki/ca.crt \\
  --cluster-signing-key-file=/var/lib/kubernetes/pki/ca.key \\
  --controllers=*,bootstrapsigner,tokencleaner \\
  --kubeconfig=/var/lib/kubernetes/kube-controller-manager.kubeconfig \\
  --leader-elect=true \\
  --node-cidr-mask-size=24 \\
  --requestheader-client-ca-file=/var/lib/kubernetes/pki/ca.crt \\
  --root-ca-file=/var/lib/kubernetes/pki/ca.crt \\
  --service-account-private-key-file=/var/lib/kubernetes/pki/service-account.key \\
  --service-cluster-ip-range=${SERVICE_CIDR} \\
  --use-service-account-credentials=true \\
  --v=2
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
```

Create `kube-scheduler` unit file

```bash
cat <<EOF | sudo tee /etc/systemd/system/kube-scheduler.service
[Unit]
Description=Kubernetes Scheduler
Documentation=https://github.com/kubernetes/kubernetes

[Service]
ExecStart=/usr/local/bin/kube-scheduler \\
  --kubeconfig=/var/lib/kubernetes/kube-scheduler.kubeconfig \\
  --leader-elect=true \\
  --v=2
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
```

Verify it with
```bash
ls -l /etc/systemd/system | grep kube-
```

Expected output
```bash
-rw-r--r-- 1 root root 1664 Jul 30 08:21 kube-apiserver.service
-rw-r--r-- 1 root root 1177 Jul 30 08:30 kube-controller-manager.service
-rw-r--r-- 1 root root  313 Jul 30 08:36 kube-scheduler.service
```

Start the services and enable start up
```bash
{
  sudo systemctl daemon-reload
  sudo systemctl enable kube-apiserver kube-controller-manager kube-scheduler
  sudo systemctl start kube-apiserver kube-controller-manager kube-scheduler
}
```

Verify it with
```bash
kubectl get componentstatuses --kubeconfig admin.kubeconfig
```
Expected output
```bash
Warning: v1 ComponentStatus is deprecated in v1.19+
NAME                 STATUS    MESSAGE   ERROR
scheduler            Healthy   ok        
controller-manager   Healthy   ok        
etcd-0               Healthy   ok 
```

### 17. The Load Balancer - Control Plane

This section only needed if you're implementing multiple Control Plane. With a single Control Plane, balancing requests to a single enpoint can lead to looping

Install
```bash
sudo apt-get update && sudo apt-get install -y haproxy
```

For multiple Control Plane
```bash
cat <<EOF | sudo tee /etc/haproxy/haproxy.cfg
frontend kubernetes
    bind ${LOADBALANCER}:6443
    option tcplog
    mode tcp
    default_backend kubernetes-controlplane-nodes

backend kubernetes-controlplane-nodes
    mode tcp
    balance roundrobin
    option tcp-check
    server demo-node01 ${NODE01}:6443 check fall 3 rise 2
    server demo-node02 ${NODE02}:6443 check fall 3 rise 2
EOF
```

```bash
sudo systemctl restart haproxy
```

### 18. The Container Runtime

Containers are ran by a service called Container Runtime. If you're familiar with Docker, yes, `containerd` is the Container Runtime Interface (CRI) for Docker. In this section, we will install `containerd` for the Worker Nodes

In the Worker Node:

```bash
{
    sudo apt-get update
    sudo apt-get install -y apt-transport-https ca-certificates curl
}
```

Load the kernel module
```bash
{
    cat <<EOF | sudo tee /etc/modules-load.d/k8s.conf
overlay
br_netfilter
EOF

    sudo modprobe overlay
    sudo modprobe br_netfilter
}
```

Enable IP forwarding
```bash
{
    cat <<EOF | sudo tee /etc/sysctl.d/k8s.conf
net.bridge.bridge-nf-call-iptables  = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward                 = 1
EOF

    sudo sysctl --system
}
```

Verify it with
```bash
lsmod | grep -E 'br_netfilter|overlay'
sysctl net.bridge.bridge-nf-call-iptables
sysctl net.ipv4.ip_forward
```

Expected output
```bash
br_netfilter           32768  0
bridge                311296  1 br_netfilter
overlay               151552  0
net.bridge.bridge-nf-call-iptables = 1
net.ipv4.ip_forward = 1
```

Install `containerd` and stuffs
```bash
  KUBE_LATEST=$(curl -L -s https://dl.k8s.io/release/stable.txt | awk 'BEGIN { FS="." } { printf "%s.%s", $1, $2 }')

  sudo mkdir -p /etc/apt/keyrings
  curl -fsSL https://pkgs.k8s.io/core:/stable:/${KUBE_LATEST}/deb/Release.key | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg

  echo "deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/${KUBE_LATEST}/deb/ /" | sudo tee /etc/apt/sources.list.d/kubernetes.list

  sudo apt update
  sudo apt-get install -y containerd kubernetes-cni kubectl ipvsadm ipset
```

Create the `containerd` config using the default one and change to suitable `containerd.runtimes.runc.options`
*This setup would prevent you from Error: The connection to the server x.x.x.x:6443 was refused - did you specify the right host or port?*
```bash
{
    sudo mkdir -p /etc/containerd
    containerd config default | sed 's/SystemdCgroup = false/SystemdCgroup = true/' | sudo tee /etc/containerd/config.toml
}
```

```bash
{
  sudo systemctl restart containerd

}
```

### 19. Boostrapping the `Worker Node` - The hard way

In simple term, you can think of `kubelet` as a service to run container using CRI and `kube-proxy` is use to route traffic for internal and external

```bash
               +---------------------------------------------------+
               |                  Worker Node                      |
               |                                                   |
               |   +--------------------+                          |
               |   |      kubelet       |                          |
               |   |  (manages pods)    |                          |
               |   +--------------------+                          |
               |             |                                     |
               |             v                                     |
               |     +----------------+        Container Runtime   |
               |     |     Pod A      | <----------------------+   |
               |     |  app: my-app   |                         |  |
               |     +----------------+                         |  |
               |                                                |  |
               |   +--------------------+                       |  |
               |   |     kube-proxy     |                       |  |
               |   | (manages traffic)  |                       |  |
               |   +--------------------+                       |  |
               |            |                                   |  |
               |            v                                   |  |
               |      iptables / ipvs rules                     |  |
               |      (Service IP -> Pod IP mapping)            |  |
               +--------------------------------------------------+
                            ^
                            |
                 +-----------------------+
                 |    Cluster Service    |
                 |  (e.g., ClusterIP)    |
                 +-----------------------+
                            ^
                            |
              +-----------------------------+
              | Other pod, node, or client  |
              +-----------------------------+

```

In node01:

Create the config file
```bash
cat > openssl-node01.cnf <<EOF
[req]
req_extensions = v3_req
distinguished_name = req_distinguished_name
[req_distinguished_name]
[ v3_req ]
basicConstraints = CA:FALSE
keyUsage = nonRepudiation, digitalSignature, keyEncipherment
subjectAltName = @alt_names
[alt_names]
DNS.1 = node01
IP.1 = ${NODE01}
EOF
```

Create the worker node certificate
```bash
  openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out node01.key

  openssl req -new -key node01.key -subj "/CN=system:node:node01/O=system:nodes" -out node01.csr -config openssl-node01.cnf

  openssl x509 -req -in node01.csr -CA ca.crt -CAkey ca.key -out node01.crt -extensions v3_req -extfile openssl-node01.cnf -days 1000
```

*Note that in the `-subj "/CN=system:node:<node name>/O=system:nodes"` , `node name` should match exact your hostname. Otherwise you gonna have to override it with the flag `--hostname-override=node01` in the unit file whenever you use the service that relates to node certificate*

Install `kubelet` and `kube-proxy`
```bash
KUBE_VERSION=$(curl -L -s https://dl.k8s.io/release/stable.txt)

wget -q --show-progress --https-only --timestamping \
  https://dl.k8s.io/release/${KUBE_VERSION}/bin/linux/amd64/kube-proxy \
  https://dl.k8s.io/release/${KUBE_VERSION}/bin/linux/amd64/kubelet 
```


```bash
{
  sudo mv node01.key node01.crt /var/lib/kubernetes/pki/
  sudo mv node01.kubeconfig /var/lib/kubelet/kubelet.kubeconfig
  sudo cp ca.crt /var/lib/kubernetes/pki/
  sudo mv kube-proxy.crt kube-proxy.key /var/lib/kubernetes/pki/
  sudo chown root:root /var/lib/kubernetes/pki/*
  sudo chmod 600 /var/lib/kubernetes/pki/*
  sudo chown root:root /var/lib/kubelet/*
  sudo chmod 600 /var/lib/kubelet/*
}
```

```bash
POD_CIDR=10.244.0.0/16
SERVICE_CIDR=10.96.0.0/16
CLUSTER_DNS=$(echo $SERVICE_CIDR | awk 'BEGIN {FS="."} ; { printf("%s.%s.%s.10", $1, $2, $3) }')
```

Config kubeblet

```bash
cat <<EOF | sudo tee /var/lib/kubelet/kubelet-config.yaml
kind: KubeletConfiguration
apiVersion: kubelet.config.k8s.io/v1beta1
authentication:
  anonymous:
    enabled: false
  webhook:
    enabled: true
  x509:
    clientCAFile: /var/lib/kubernetes/pki/ca.crt
authorization:
  mode: Webhook
containerRuntimeEndpoint: unix:///var/run/containerd/containerd.sock
clusterDomain: cluster.local
clusterDNS:
  - ${CLUSTER_DNS}
cgroupDriver: systemd
resolvConf: /run/systemd/resolve/resolv.conf
runtimeRequestTimeout: "15m"
tlsCertFile: /var/lib/kubernetes/pki/node01.crt
tlsPrivateKeyFile: /var/lib/kubernetes/pki/node01.key
registerNode: true
EOF
```

Enable kubeblet

```bash
cat <<EOF | sudo tee /etc/systemd/system/kubelet.service
[Unit]
Description=Kubernetes Kubelet
Documentation=https://github.com/kubernetes/kubernetes
After=containerd.service
Requires=containerd.service

[Service]
ExecStart=/usr/local/bin/kubelet \\
  --config=/var/lib/kubelet/kubelet-config.yaml \\
  --kubeconfig=/var/lib/kubelet/kubelet.kubeconfig \\
  --hostname-override=node01 \\
  --node-ip=${NODE01} \\
  --v=2
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
```

kube-proxy
```bash
sudo mv kube-proxy.kubeconfig /var/lib/kube-proxy/
```

```bash
cat <<EOF | sudo tee /var/lib/kube-proxy/kube-proxy-config.yaml
kind: KubeProxyConfiguration
apiVersion: kubeproxy.config.k8s.io/v1alpha1
clientConnection:
  kubeconfig: /var/lib/kube-proxy/kube-proxy.kubeconfig
mode: iptables
clusterCIDR: ${POD_CIDR}
EOF


cat <<EOF | sudo tee /etc/systemd/system/kube-proxy.service
[Unit]
Description=Kubernetes Kube Proxy
Documentation=https://github.com/kubernetes/kubernetes

[Service]
ExecStart=/usr/local/bin/kube-proxy \\
  --config=/var/lib/kube-proxy/kube-proxy-config.yaml \\
  --hostname-override=node01
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
```


Start the systemd service and enable start up boot
```bash
{
  sudo systemctl daemon-reload
  sudo systemctl enable kubelet kube-proxy
  sudo systemctl start kubelet kube-proxy
}
```

Verify it with
```bash
 kubectl get nodes --kubeconfig admin.kubeconfig
```

Expected output
```bash
NAME     STATUS     ROLES    AGE   VERSION
node01   NotReady   <none>   57s   v1.33.3
```

### 20. Boostrapping the `Worker Node` - The smart way

*Remmber to install Container Runtime Interface and setup the networking before continue*

In previous section, we have join the cluster using manual configs, but this is not ideal if you have 1000 nodes. We should have a way to make the worker node 
- Auto create the key
- Auto create the signing request

The `control plane` will have one job only, that is to:
- Sign the request of the worker node


In control plane:
```bash
EXPIRATION=$(date -u --date "+7 days" +"%Y-%m-%dT%H:%M:%SZ")
```

Create a boostrap token and store as secret
```bash

cat > bootstrap-token-07401b.yaml <<EOF
apiVersion: v1
kind: Secret
metadata:
  # Name MUST be of form "bootstrap-token-<token id>"
  name: bootstrap-token-07401b
  namespace: kube-system

# Type MUST be 'bootstrap.kubernetes.io/token'
type: bootstrap.kubernetes.io/token
stringData:
  # Human readable description. Optional.
  description: "The default bootstrap token generated by 'kubeadm init'."

  # Token ID and secret. Required.
  token-id: 07401b
  token-secret: f395accd246ae52d

  # Expiration. Optional.
  expiration: ${EXPIRATION}

  # Allowed usages.
  usage-bootstrap-authentication: "true"
  usage-bootstrap-signing: "true"

  # Extra groups to authenticate the token as. Must start with "system:bootstrappers:"
  auth-extra-groups: system:bootstrappers:worker
EOF

kubectl create -f bootstrap-token-07401b.yaml --kubeconfig admin.kubeconfig
```

Create CSR - ClusterRole to boostrap `kubelet`

```bash
cat > csrs-for-bootstrapping.yaml <<EOF
# enable bootstrapping nodes to create CSR
kind: ClusterRoleBinding
apiVersion: rbac.authorization.k8s.io/v1
metadata:
  name: create-csrs-for-bootstrapping
subjects:
- kind: Group
  name: system:bootstrappers
  apiGroup: rbac.authorization.k8s.io
roleRef:
  kind: ClusterRole
  name: system:node-bootstrapper
  apiGroup: rbac.authorization.k8s.io
EOF

kubectl create -f csrs-for-bootstrapping.yaml --kubeconfig admin.kubeconfig
```

Create CSR Approval - ClusterRole to boostrap `kubelet`
```bash
cat > auto-approve-csrs-for-group.yaml <<EOF
# Approve all CSRs for the group "system:bootstrappers"
kind: ClusterRoleBinding
apiVersion: rbac.authorization.k8s.io/v1
metadata:
  name: auto-approve-csrs-for-group
subjects:
- kind: Group
  name: system:bootstrappers
  apiGroup: rbac.authorization.k8s.io
roleRef:
  kind: ClusterRole
  name: system:certificates.k8s.io:certificatesigningrequests:nodeclient
  apiGroup: rbac.authorization.k8s.io
EOF

kubectl create -f auto-approve-csrs-for-group.yaml --kubeconfig admin.kubeconfig
```

Create CSR - Auto Approve Renew
```bash
cat > auto-approve-renewals-for-nodes.yaml <<EOF
# Approve renewal CSRs for the group "system:nodes"
kind: ClusterRoleBinding
apiVersion: rbac.authorization.k8s.io/v1
metadata:
  name: auto-approve-renewals-for-nodes
subjects:
- kind: Group
  name: system:nodes
  apiGroup: rbac.authorization.k8s.io
roleRef:
  kind: ClusterRole
  name: system:certificates.k8s.io:certificatesigningrequests:selfnodeclient
  apiGroup: rbac.authorization.k8s.io
EOF


kubectl create -f auto-approve-renewals-for-nodes.yaml --kubeconfig admin.kubeconfig
```

In node02 *(you will need to do this in every worker node)*:

Install 
```bash
KUBE_VERSION=$(curl -L -s https://dl.k8s.io/release/stable.txt)

wget -q --show-progress --https-only --timestamping \
  https://dl.k8s.io/release/${KUBE_VERSION}/bin/linux/amd64/kube-proxy \
  https://dl.k8s.io/release/${KUBE_VERSION}/bin/linux/amd64/kubelet

{
  chmod +x kube-proxy kubelet
  sudo mv kube-proxy kubelet /usr/local/bin/
}
```

Move the certificate and secure permission
```bash
sudo mkdir -p \
  /var/lib/kubelet/pki \
  /var/lib/kube-proxy \
  /var/lib/kubernetes/pki \
  /var/run/kubernetes

{
  sudo mv ca.crt kube-proxy.crt kube-proxy.key /var/lib/kubernetes/pki
  sudo chown root:root /var/lib/kubernetes/pki/*
  sudo chmod 600 /var/lib/kubernetes/pki/*
}
```

Config IP range
```bash
POD_CIDR=10.244.0.0/16
SERVICE_CIDR=10.96.0.0/16
CLUSTER_DNS=$(echo $SERVICE_CIDR | awk 'BEGIN {FS="."} ; { printf("%s.%s.%s.10", $1, $2, $3) }')
```

`kubelet`

Setup boostrap `kubeconfig`
```bash
cat <<EOF | sudo tee /var/lib/kubelet/bootstrap-kubeconfig
apiVersion: v1
clusters:
- cluster:
    certificate-authority: /var/lib/kubernetes/pki/ca.crt
    server: https://${LOADBALANCER}:6443
  name: bootstrap
contexts:
- context:
    cluster: bootstrap
    user: kubelet-bootstrap
  name: bootstrap
current-context: bootstrap
kind: Config
preferences: {}
users:
- name: kubelet-bootstrap
  user:
    token: 07401b.f395accd246ae52d
EOF
```

Create `kube-config.yaml`
```bash
cat <<EOF | sudo tee /var/lib/kubelet/kubelet-config.yaml
kind: KubeletConfiguration
apiVersion: kubelet.config.k8s.io/v1beta1
authentication:
  anonymous:
    enabled: false
  webhook:
    enabled: true
  x509:
    clientCAFile: /var/lib/kubernetes/pki/ca.crt
authorization:
  mode: Webhook
containerRuntimeEndpoint: unix:///var/run/containerd/containerd.sock
cgroupDriver: systemd
clusterDomain: "cluster.local"
clusterDNS:
  - ${CLUSTER_DNS}
registerNode: true
resolvConf: /run/systemd/resolve/resolv.conf
rotateCertificates: true
runtimeRequestTimeout: "15m"
serverTLSBootstrap: true
EOF
```

Create `kubelet.service` unit file
```bash
cat <<EOF | sudo tee /etc/systemd/system/kubelet.service
[Unit]
Description=Kubernetes Kubelet
Documentation=https://github.com/kubernetes/kubernetes
After=containerd.service
Requires=containerd.service

[Service]
ExecStart=/usr/local/bin/kubelet \\
  --bootstrap-kubeconfig="/var/lib/kubelet/bootstrap-kubeconfig" \\
  --config=/var/lib/kubelet/kubelet-config.yaml \\
  --kubeconfig=/var/lib/kubelet/kubeconfig \\
  --cert-dir=/var/lib/kubelet/pki/ \\
  --node-ip=${NODE02} \\
  --hostname-override=node02 \\
  --v=2
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
```

*Things to note here:*

*- `bootstrap-kubeconfig`: Location of the bootstrap-kubeconfig file.*

*- `cert-dir`: The directory where the generated certificates are stored.*

*- `kubeconfig`: We specify a location for this but we have not yet created it. Kubelet will create one itself upon successful bootstrap.*

`kube-proxy`

Move the kubeconfig and secure permission
```bash
{
  sudo mv kube-proxy.kubeconfig /var/lib/kube-proxy/
  sudo chown root:root /var/lib/kube-proxy/kube-proxy.kubeconfig
  sudo chmod 600 /var/lib/kube-proxy/kube-proxy.kubeconfig
}
```

Create config file
```bash
cat <<EOF | sudo tee /var/lib/kube-proxy/kube-proxy-config.yaml
kind: KubeProxyConfiguration
apiVersion: kubeproxy.config.k8s.io/v1alpha1
clientConnection:
  kubeconfig: /var/lib/kube-proxy/kube-proxy.kubeconfig
mode: iptables
clusterCIDR: ${POD_CIDR}
EOF
```

Create `kube-proxy.service` unit file
```bash
cat <<EOF | sudo tee /etc/systemd/system/kube-proxy.service
[Unit]
Description=Kubernetes Kube Proxy
Documentation=https://github.com/kubernetes/kubernetes

[Service]
ExecStart=/usr/local/bin/kube-proxy \\
  --config=/var/lib/kube-proxy/kube-proxy-config.yaml \\
  --hostname-override=node02
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
```

Verify it with
```bash
ls -l -R /var/lib/kubelet/pki   /var/lib/kube-proxy   /var/lib/kubernetes/pki   /var/run/kubernetes
```

Expected output
```bash/var/lib/kube-proxy:
total 8
-rw-r--r-- 1 root root 190 Aug  1 04:05 kube-proxy-config.yaml
-rw------- 1 root root 481 Jul 29 13:20 kube-proxy.kubeconfig

/var/lib/kubelet/pki:
total 0

/var/lib/kubernetes/pki:
total 12
-rw------- 1 root root 1058 Jul 29 09:57 ca.crt
-rw------- 1 root root 1078 Jul 29 09:57 kube-proxy.crt
-rw------- 1 root root 1704 Jul 29 09:57 kube-proxy.key

/var/run/kubernetes:
total 0
```

Run and enable boot time
```bash
{
  sudo systemctl daemon-reload
  sudo systemctl enable kubelet kube-proxy
  sudo systemctl start kubelet kube-proxy
}
```

After successfully run the two service, we have send the request to our `control plane`, so now we will back to it and approve the request

In control plane
```bash
kubectl get csr --kubeconfig admin.kubeconfig
```

Expected output
```bash
NAME        AGE     SIGNERNAME                                    REQUESTOR                 REQUESTEDDURATION   CONDITION
csr-92pst   7m19s   kubernetes.io/kube-apiserver-client-kubelet   system:bootstrap:07401b   <none>              Approved,Issued
csr-9sdhr   5m3s    kubernetes.io/kubelet-serving                 system:node:node02        <none>              Pending
vagrant@demo-node01:~$ 
```

Approve the pending request
```bash
kubectl certificate approve --kubeconfig admin.kubeconfig csr-9sdhr 
```

Check the nodes again
```bash
kubectl get nodes --kubeconfig admin.kubeconfig
```
```bash
NAME     STATUS     ROLES    AGE   VERSION
node01   NotReady   <none>   11h   v1.33.3
node02   NotReady   <none>   10m   v1.33.3
```

As seem, they're not NotReady yet, because we have not config the networking interface, we're going to do that, soon


Config `kubectl` for easier usage
```bash
{

  kubectl config set-cluster kubernetes-the-hard-way \
    --certificate-authority=ca.crt \
    --embed-certs=true \
    --server=https://${LOADBALANCER}:6443

  kubectl config set-credentials admin \
    --client-certificate=admin.crt \
    --client-key=admin.key

  kubectl config set-context kubernetes-the-hard-way \
    --cluster=kubernetes-the-hard-way \
    --user=admin

  kubectl config use-context kubernetes-the-hard-way
}
```

### 21. Getting the `Worker Nodes` ready with `Container Network Interface`

In this section, we will deploy the `Container Network Interface` (CNI) using `Weave` to make our worker nodes ready to use

In control plane:

Download the `Weave`CNI
```bash
wget "https://github.com/weaveworks/weave/releases/download/v2.8.1/weave-daemonset-k8s-1.11.yaml"
```

Deploy it. This command will deploy the CNI in every Worker Node. If there's a new Worker joins the Cluster, it will also get populated the CNI
```bash
kubectl apply -f weave-daemonset-k8s-1.11.yaml 
```

### 22. Getting the `kubelet` permission for `control plane`

Normaly, the command `kubectl logs <>` will not have enough permission for checking the `kubelet` in the worker node, so we gonna grant enough permission for it, including permissions:
  - nodes/proxy
  - nodes/stats
  - nodes/log
  - nodes/spec
  - nodes/metrics

```bash
cat <<EOF | kubectl apply --kubeconfig admin.kubeconfig -f -
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  annotations:
    rbac.authorization.kubernetes.io/autoupdate: "true"
  labels:
    kubernetes.io/bootstrapping: rbac-defaults
  name: system:kube-apiserver-to-kubelet
rules:
  - apiGroups:
      - ""
    resources:
      - nodes/proxy
      - nodes/stats
      - nodes/log
      - nodes/spec
      - nodes/metrics
    verbs:
      - "*"
EOF
```

```bash
cat <<EOF | kubectl apply --kubeconfig admin.kubeconfig -f -
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: system:kube-apiserver
  namespace: ""
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: system:kube-apiserver-to-kubelet
subjects:
  - apiGroup: rbac.authorization.k8s.io
    kind: User
    name: kube-apiserver
EOF
```

### 23. The core DNS

The Domain Name System in this section is used to resolve hostname into suitable ClusterIP. It deploys a DNS named `kubernetes` within the IP of 10.96.0.10. With this, you dont need to hard code the IP of API Server, the control plane.

Think of DNS as hostname, but it's a little more than that
```bash
┌─────────────────────┐
│       You           │
│    run a command    │
└─────────┬───────────┘
          │
          ▼
+---------------------------------------------------+
| If using a local hostname (e.g. "myserver"):       |
|                                                   |
|   ┌───────────────┐        ┌────────────┐        |
|   │  /etc/hosts   │ <----> │  local LAN │        |
|   │  (local file) │        │  resolver  │        |
|   └───────────────┘        └────────────┘        |
|   Result usually stays inside internal network   |
+---------------------------------------------------+

          │
          ▼
+----------------------------------------------------------+
| If using a DNS hostname (e.g. "example.com"):            |
|                                                          |
|   ┌────────────┐      ┌─────────────┐      ┌───────────┐ |
|   │  Local DNS │ ---> │  ISP DNS    │ ---> │ Root/Top  │ |
|   │  resolver  │      │  resolver   │      │ level DNS │ |
|   └────────────┘      └─────────────┘      └───────────┘ |
|   (may cache)          (may forward)          (global)    |
|                                                          |
|   Result may go out to Internet to resolve IP address    |
+----------------------------------------------------------+

```

In control plane

```bash
curl http://api
        ↓
DNS query → kube-dns Service (10.96.0.10) → CoreDNS pods
        ↓
CoreDNS looks at Kubernetes Services & Endpoints
        ↓
returns ClusterIP (e.g. 10.96.8.42)
```

Download the Yaml file, note that the CIDR range in this file should align with your current CIDR (10.96.0.10)
```bash
wget https://raw.githubusercontent.com/mmumshad/kubernetes-the-hard-way/master/deployments/coredns.yaml
```

Deploy the Pod and Service
```bash
kubectl apply -f coredns.yaml
```

Verify it with
```bash
kubectl get pods -l k8s-app=kube-dns -n kube-system
NAME                       READY   STATUS    RESTARTS   AGE
```

Expected output
```bash
coredns-77c6799757-ndqlv   1/1     Running   0          2m43s
coredns-77c6799757-qljfw   1/1     Running   0          2m43s
```

Congrats. The instruction ends here :D

---
*If you have any question. Go research yourself. Fuck you*