```
+----------------------------+
|  You inside Pod A         |
|  Namespace: default       |
|  Command: curl my-svc     |
+------------+--------------+
             |
             v
+----------------------------+
|       CoreDNS (DNS)        |
|    kube-system namespace   |
|  Resolves:                 |
|  my-svc.default.svc.local  |
|     -> 10.96.0.23          |
+------------+--------------+
             |
             v
+----------------------------+
|       Weave CNI (L3)       |
|  Finds actual Pod IP for   |
|  service behind 10.96.0.23 |
|  Routes packet to Pod B    |
+------------+--------------+
             |
             v
+----------------------------+
|  Pod B receives request    |
|  Namespace: default        |
|  Part of my-svc selector   |
+----------------------------+

```