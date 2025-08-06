```
                    +------------------------------+
                    |     Kubernetes Control Plane |
                    |        (controlplane01)      |
                    +------------------------------+
                              |             |
                              | kubectl apply -f weave-daemonset.yaml
                              v
            [ Weave DaemonSet instructs kubelet to run weave pod on each node ]

     ┌────────────────────────────┐                 ┌────────────────────────────┐
     |        Node: node01        |                 |        Node: node02        |
     |----------------------------|                 |----------------------------|
     |   weave-net Pod (2/2)      |<-- VXLAN -->    |   weave-net Pod (2/2)      |
     |  • weave container         |                 |  • weave container         |
     |  • weave-npc (network pol) |                 |  • weave-npc (network pol) |
     |----------------------------|                 |----------------------------|
     |   kube-proxy Pod           |                 |  kube-proxy Pod            |
     |----------------------------|                 |----------------------------|
     |   Other Pods w/ veth       |                 |   Other Pods w/ veth       |
     └────────────────────────────┘                 └────────────────────────────┘

                        ↕︎ CNI Plugin
      Weave is the Container Network Interface (CNI) plugin configured on each node.
```