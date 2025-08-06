```
                    ┌───────────────────────────────┐
                    │       controlplane01          │
                    │  IP: 192.168.56.11            │
                    │  Hostname: controlplane01     │
                    │-------------------------------│
                    │ - etcd                        │
                    │   - name=controlplane01       │
                    │   - peer: https://<IP>:2380   │
                    │   - client: https://<IP>:2379 │
                    │ - TLS certs in /etc/etcd/     │
                    └────────────▲──────────────────┘
                                 │
             peer connection     │
             (mutual TLS)        │
                                 ▼
                    ┌──────────────────────────────┐
                    │       controlplane02         │
                    │  IP: 192.168.56.12           │
                    │  Hostname: controlplane02    │
                    │------------------------------│
                    │ - etcd                       │
                    │   - name=controlplane02      │
                    │   - peer: https://<IP>:2380  │
                    │   - client: https://<IP>:2379│
                    │ - TLS certs in /etc/etcd/    │
                    └──────────────────────────────┘

```