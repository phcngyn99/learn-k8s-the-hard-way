# K8s Installation

1. Check available port

nc 127.0.0.1 6443 -zv -w 2

2. Disable mem swap

Temporary:
sudo swapoff -a 
Persistence:
sudo sed -i '/ swap / s/^/#/' /etc/fstab

Verify:
free -h
Expected output: Swap: 0B  0B  0B

    (For WSL)
    echo [wsl2] > "%UserProfile%\.wslconfig"
    echo swap^=0 >> "%UserProfile%\.wslconfig"

    type "%UserProfile%\.wslconfig"
    Expected output
    [wsl2]
    swap=0

    wsl --shutdown
    wsl

    Check Resources
    powershell "Get-CimInstance Win32_Processor | Select-Object Name,NumberOfCores,NumberOfLogicalProcessors"

    systeminfo | findstr /C:"Total Physical Memory" 

    echo memory=6GB >> "%UserProfile%\.wslconfig"
    echo processors=4 >> "%UserProfile%\.wslconfig"

3. Containerd
Prerequisites
# sysctl params required by setup, params persist across reboots
cat <<EOF | sudo tee /etc/sysctl.d/k8s.conf
net.ipv4.ip_forward = 1
EOF

# Apply sysctl params without reboot
sudo sysctl --system


containerd --version

(Usually works if installed Docker )

    (For WSL)
    # Add Docker repo (if not done)
    sudo apt update
    sudo apt install -y ca-certificates curl gnupg lsb-release

    sudo mkdir -p /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg

    echo \
    "deb [arch=amd64 signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" | \
    sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

    sudo apt update
    sudo apt install containerd.io
    
    which containerd
    containerd --version

    sudo systemctl enable containerd --now

Verify:
systemctl status containerd

Expected output: Active: active (running)

-------

Note:
Docker Engine does not implement the CRI which is a requirement for a container runtime to work with Kubernetes. For that reason, an additional service cri-dockerd has to be installed. cri-dockerd is a project based on the legacy built-in Docker Engine support that was removed from the kubelet in version 1.24.

Check for suitable version here: https://github.com/Mirantis/cri-dockerd/releases/tag/v0.3.17

Example:
wget https://github.com/Mirantis/cri-dockerd/releases/download/v0.3.17/cri-dockerd_0.3.17.3-0.ubuntu-jammy_amd64.deb
sudo apt-get install ./cri-dockerd_0.3.17.3-0.ubuntu-jammy_amd64.deb

sudo systemctl enable cri-docker.socket
sudo systemctl start cri-docker.socket

Verify:
systemctl status cri-docker

Expected output: Active: active (running)

sudo systemctl is-active containerd && ls -l /var/run/containerd/containerd.sock

Expected output: active
srw-rw---- 1 root root 0 May 22 11:38 /var/run/containerd/containerd.sock

-------
Configuring the systemd cgroup driver

Check cgroup version
stat -fc %T /sys/fs/cgroup/

Expected output:
- For cgroup v2, the output is cgroup2fs. (Recommend)
- For cgroup v1, the output is tmpfs. (Need to upgrade if capable)

(For v2 cgroup)
Add this in the /etc/containerd/config.toml

[plugins."io.containerd.grpc.v1.cri".containerd.runtimes.runc]
  ...
  [plugins."io.containerd.grpc.v1.cri".containerd.runtimes.runc.options]
    SystemdCgroup = true


Note:
If you installed containerd from a package (for example, RPM or .deb), you may find that the CRI integration plugin is disabled by default.
You need CRI support enabled to use containerd with Kubernetes. Make sure that cri is not included in thedisabled_plugins list within /etc/containerd/config.toml; if you made changes to that file, also restart containerd.

sudo nano /etc/containerd/config/toml
  if nothing shows up: 
    sudo mkdir -p /etc/containerd
    containerd config default | sudo tee /etc/containerd/config.toml > /dev/null


comment this line: disabled_plugins = ["cri"]
or remove cri from the list

sudo systemctl restart containerd

Verify:
sudo systemctl status containerd

Check logs:
journalctl -u containerd -f

-------
For a stable K8s setup, overide the sandbox (pause) img

sudo ctr image pull registry.k8s.io/pause:3.10

sudo nano /etc/containerd/config/toml

Add this
[plugins."io.containerd.grpc.v1.cri"]
  sandbox_image = "registry.k8s.io/pause:3.10"

sudo systemctl restart containerd

-------
  (If using CRI-O as container runtime)
  CRI-O

  (If installed)
  Check k8s version:
  kubectl version

  Set env var for later installation
  (Temporary)
  export KUBERNETES_VERSION=v1.33
  export CRIO_VERSION=v1.33
  (Persistence)
  -> nano /etc/bash.bashrc (or your shell) and add the above lines

  Install the dependencies for adding repositories
  sudo apt-get update
  sudo apt-get install -y software-properties-common curl

  Add the Kubernetes repository
  curl -fsSL https://pkgs.k8s.io/core:/stable:/$KUBERNETES_VERSION/deb/Release.key | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg

  echo "deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/$KUBERNETES_VERSION/deb/ /" | \
      sudo tee /etc/apt/sources.list.d/kubernetes.list

  curl -fsSL https://download.opensuse.org/repositories/isv:/cri-o:/stable:/$CRIO_VERSION/deb/Release.key | sudo gpg --dearmor -o /etc/apt/keyrings/cri-o-apt-keyring.gpg

  Add the CRI-O repository
  echo "deb [signed-by=/etc/apt/keyrings/cri-o-apt-keyring.gpg] https://download.opensuse.org/repositories/isv:/cri-o:/stable:/$CRIO_VERSION/deb/ /" | \
    sudo tee /etc/apt/sources.list.d/cri-o.list

  Install the packages
  sudo apt-get update
  sudo apt-get install -y cri-o kubelet kubeadm kubectl

  systemctl start crio.service


# Check 
systemctl is-active containerd
systemctl is-active crio
systemctl is-active docker


4. Tools
kubeadm: the command to bootstrap the cluster.

kubelet: the component that runs on all of the machines in your cluster and does things like starting pods and containers.

kubectl: the command line util to talk to your cluster.

sudo apt-get update
# apt-transport-https may be a dummy package; if so, you can skip that package
sudo apt-get install -y apt-transport-https ca-certificates curl gpg

# If the directory `/etc/apt/keyrings` does not exist, it should be created before the curl command, read the note below.
# sudo mkdir -p -m 755 /etc/apt/keyrings
curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.33/deb/Release.key | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg

# This overwrites any existing configuration in /etc/apt/sources.list.d/kubernetes.list
echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.33/deb/ /' | sudo tee /etc/apt/sources.list.d/kubernetes.list

sudo apt-get update
sudo apt-get install -y kubelet kubeadm kubectl
sudo apt-mark hold kubelet kubeadm kubectl

sudo systemctl enable --now kubelet

Verify:
which kubeadm
which kubectl
which kubelet

5. Verification 
Run the verify


---

6. Run

sudo kubeadm init
  mkdir -p $HOME/.kube
  sudo cp -i /etc/kubernetes/admin.conf $HOME/.kube/config
  sudo chown $(id -u):$(id -g) $HOME/.kube/config

kubectl apply -f https://docs.projectcalico.org/manifests/calico.yaml


  Remove: 
  sudo kubeadm reset
  sudo rm -rf /etc/cni/net.d
  docker run --privileged --rm registry.k8s.io/kube-proxy:v1.33.0 sh -c "kube-proxy --cleanup && echo DONE"
  rm -rf $HOME/.kube


  DO NOT DO THIS
  sudo iptables -F && sudo iptables -t nat -F && sudo iptables -t mangle -F && sudo iptables -X
  sudo systemctl restart docker  
  



chmod -R 777 /var/lib/etcd