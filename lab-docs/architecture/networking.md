---
doc_id: "arch-k8s-networking"
title: "Arquitectura: Networking Kubernetes (CNI, Service Mesh, Ingress)"
version: "1.8"
date: "2026-01-12"
owner: "platform-team"
domain: "kubernetes"
classification: "internal"
tags: ["architecture", "networking", "cni", "service-mesh", "ingress"]
source_url: "https://confluence/wiki/spaces/ARCH/pages/200002"
review_date: "2026-07-12"
doc_type: "architecture"
product: "kubernetes"
audience: "developer,oncall"
status: "current"
---

# Arquitectura: Networking Kubernetes

## CNI: Cilium (Estándar de Organización)

### Por qué Cilium
- **eBPF-based**: Performance nativo kernel, sin overhead de iptables
- **NetworkPolicy**: Soporte completo L3/L4/L7 (HTTP/gRPC/Kafka)
- **Service Mesh**: Cilium Service Mesh (basado en Istio/Envoy) sin sidecars
- **Observabilidad**: Hubble (flow logs, service map, metrics)
- **Multi-cluster**: ClusterMesh nativo
- **BGP**: Integración con routers físicos / cloud load balancers

### Configuración Producción
```yaml
# Helm values cilium (cilium/cilium)
cluster:
  name: prod-cluster
  id: 1

ipam:
  mode: kubernetes  # o eni para AWS, cluster-pool para on-prem

kubeProxyReplacement: strict  # eBPF reemplaza kube-proxy completo

bpf:
  masquerade: true
  hostRouting: true

hubble:
  enabled: true
  relay:
    enabled: true
  ui:
    enabled: true
  metrics:
    enabled:
    - dns:query;ignoreAAAA
    - drop
    - tcp
    - flow
    - port-distribution
    - icmp
    - httpV2:exemplars=true;labelsContext=source_ip,destination_ip,source_namespace,destination_namespace,source_workload,destination_workload,traffic_direction

operator:
  replicas: 2
  rollOutPods: true

ipv4NativeRoutingCIDR: "10.0.0.0/8"  # Rango cluster + peers

bgp:
  enabled: true
  announce:
    loadbalancerIP: true
    podCIDR: true

encryption:
  enabled: true
  type: wireguard  # Encriptación pod-to-pod cross-node

l7Proxy: true  # Habilita L7 policy (HTTP/gRPC)
```

### NetworkPolicy L7 (Ejemplo)
```yaml
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: api-allow-get-only
  namespace: production
spec:
  endpointSelector:
    matchLabels:
      app: platform-api
  ingress:
  - fromEndpoints:
    - matchLabels:
        app: frontend
    toPorts:
    - ports:
      - port: "8080"
        protocol: TCP
      rules:
        http:
        - method: "GET"
          path: "/api/v1/health"
        - method: "GET"
          path: "/api/v1/users/*"
  - fromEndpoints:
    - matchLabels:
        app: monitoring
    toPorts:
    - ports:
      - port: "8080"
        protocol: TCP
      rules:
        http:
        - method: "GET"
          path: "/metrics"
```

## Service Mesh: Cilium Service Mesh (Sidecar-less)

### Arquitectura
```
┌─────────────────────────────────────────────────────────────────┐
│                    CILIUM SERVICE MESH                          │
│                                                                 │
│  ┌─────────────┐    ┌─────────────┐    ┌─────────────┐         │
│  │   Pod A     │    │   Pod B     │    │   Pod C     │         │
│  │ (sidecar-   │    │ (sidecar-   │    │ (sidecar-   │         │
│  │  less)      │    │  less)      │    │  less)      │         │
│  └──────┬──────┘    └──────┬──────┘    └──────┬──────┘         │
│         │                  │                  │                 │
│         ▼                  ▼                  ▼                 │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │              Cilium eBPF Datapath (per node)            │   │
│  │  • mTLS automático (SPIFFE/SPIRE)                       │   │
│  │  • L7 policy enforcement (Envoy filters embebidos)      │   │
│  │  • Retry, timeout, circuit breaker (config via CRD)     │   │
│  │  • Telemetry: metrics, traces, access logs              │   │
│  └─────────────────────────────────────────────────────────┘   │
│                              │                                  │
│                              ▼                                  │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │              Cilium Control Plane (clustermesh)         │   │
│  │  • Service discovery multi-cluster                      │   │
│  │  • Certificate rotation (24h default)                   │   │
│  │  • Policy distribution                                  │   │
│  └─────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────┘
```

### Configuración mTLS (Automática)
```yaml
# Habilitado por defecto en Cilium 1.13+
# Configuración opcional para customización:
apiVersion: cilium.io/v2alpha1
kind: CiliumConfig
metadata:
  name: mesh-config
spec:
  encryption:
    nodeEncryption: true  # WireGuard pod-to-pod
  mesh:
    enabled: true
    auth:
      mutual:
        spiffe:
          trustDomain: cluster.local
```

### Traffic Management (CRDs)
```yaml
# Retry policy
apiVersion: cilium.io/v2alpha1
kind: CiliumRetryPolicy
metadata:
  name: api-retry
  namespace: production
spec:
  retry:
    attempts: 3
    perTryTimeout: 2s
    retryOn: "connect-failure,refused-stream,unavailable,cancelled,retriable-status-codes"
    retriableStatusCodes: [503, 504]

---
# Circuit Breaker
apiVersion: cilium.io/v2alpha1
kind: CiliumCircuitBreakerPolicy
metadata:
  name: api-circuit-breaker
  namespace: production
spec:
  circuitBreaker:
    consecutive5xx: 5
    interval: 10s
    baseEjectionTime: 30s
    maxEjectionPercent: 50
```

## Ingress: NGINX Ingress Controller + WAF

### Arquitectura Ingress
```
                    Internet
                       │
                       ▼
              ┌────────────────┐
              │  Cloud LB      │  (AWS ALB / GCP GLB / Azure Front Door)
              │  (L4/L7)       │  TLS termination opcional
              └───────┬────────┘
                      │
                      ▼
              ┌────────────────┐
              │  NGINX Ingress │  DaemonSet / Deployment (3+ replicas)
              │  Controller    │  - TLS termination (cert-manager)
              │                │  - Rate limiting
              │                │  - WAF (ModSecurity + OWASP CRS)
              │                │  - Canary/Blue-Green (annotations)
              └───────┬────────┘
                      │
        ┌─────────────┼─────────────┐
        ▼             ▼             ▼
   ┌────────┐    ┌────────┐    ┌────────┐
   │Service │    │Service │    │Service │
   │  A     │    │  B     │    │  C     │
   └────────┘    └────────┘    └────────┘
```

### Configuración Producción (Helm values)
```yaml
controller:
  replicaCount: 3
  autoscaling:
    enabled: true
    minReplicas: 3
    maxReplicas: 20
    targetCPUUtilizationPercentage: 70
    targetMemoryUtilizationPercentage: 80

  resources:
    limits:
      cpu: 1000m
      memory: 512Mi
    requests:
      cpu: 100m
      memory: 128Mi

  config:
    # Rate limiting
    limit-req: "100"
    limit-req-zone: "zone=one:10m rate=100r/s"
    limit-connections: "1000"
    limit-connections-zone: "zone=conn:10m"

    # WAF (ModSecurity)
    enable-modsecurity: "true"
    modsecurity-snippet: |
      SecRuleEngine On
      Include /etc/nginx/owasp-crs/crs-setup.conf
      Include /etc/nginx/owasp-crs/rules/*.conf

    # Proxy
    proxy-body-size: "10m"
    proxy-read-timeout: "60"
    proxy-send-timeout: "60"

    # Health
    health-check-path: "/healthz"

  service:
    type: LoadBalancer
    annotations:
      service.beta.kubernetes.io/aws-load-balancer-type: "nlb"
      service.beta.kubernetes.io/aws-load-balancer-cross-zone-load-balancing-enabled: "true"
      service.beta.kubernetes.io/aws-load-balancer-backend-protocol: "tcp"

  admissionWebhooks:
    enabled: true
    certManager:
      enabled: true

  metrics:
    enabled: true
    serviceMonitor:
      enabled: true
      interval: 30s
```

### Ingress Resource Estándar
```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: platform-api
  namespace: production
  annotations:
    cert-manager.io/cluster-issuer: letsencrypt-prod
    nginx.ingress.kubernetes.io/rate-limit: "100"
    nginx.ingress.kubernetes.io/rate-limit-window: "1s"
    nginx.ingress.kubernetes.io/proxy-body-size: "10m"
    nginx.ingress.kubernetes.io/canary: "false"
    nginx.ingress.kubernetes.io/configuration-snippet: |
      more_set_headers "X-Content-Type-Options: nosniff";
      more_set_headers "X-Frame-Options: DENY";
spec:
  ingressClassName: nginx
  tls:
  - hosts:
    - api.platform.company.com
    secretName: platform-api-tls
  rules:
  - host: api.platform.company.com
    http:
      paths:
      - path: /api/v1
        pathType: Prefix
        backend:
          service:
            name: platform-api
            port:
              number: 8080
```

## DNS: External DNS + CoreDNS

### External DNS (Sync automático a Route53/CloudDNS)
```yaml
# Helm values external-dns
provider: aws  # o google, azure
policy: upsert-only  # sync: upsert+delete (cuidado en prod)
domainFilter: platform.company.com
txtOwnerId: prod-cluster
txtPrefix: k8s-
sources:
- ingress
- service
- crd
crd:
  sources:
  - DNSEndpoint
  - DNSEndpointList
```

### CoreDNS Custom Config
```yaml
# ConfigMap coredns-custom
apiVersion: v1
kind: ConfigMap
metadata:
  name: coredns-custom
  namespace: kube-system
data:
  custom.server: |
    # Resolución interna para servicios legacy on-prem
    forward . 10.100.0.10 10.100.0.11 {
      prefer_udp
      max_fails 2
      expire 10s
    }
    
    # Cache agresivo para reducir latencia
    cache 30 {
      success 9984 30
      denial 9984 5
      prefetch 5 10 50%
    }
    
    # Métricas Prometheus
    prometheus :9153
    
    # Health checks
    health :8080
    
    # Loop detection
    loop
    
    # Reload automático
    reload 2s
```

## Referencias
- [Cilium Documentation](https://docs.cilium.io/)
- [Cilium Service Mesh](https://docs.cilium.io/en/stable/service-mesh/)
- [NGINX Ingress Controller](https://kubernetes.github.io/ingress-nginx/)
- [External DNS](https://github.com/kubernetes-sigs/external-dns)
- [CoreDNS Customization](https://coredns.io/manual/toc/)