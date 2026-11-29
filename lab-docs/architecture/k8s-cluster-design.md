---
doc_id: "arch-k8s-cluster-design"
title: "Arquitectura: Diseño de Clusters Kubernetes (Prod/Staging/Dev)"
version: "2.0"
date: "2026-01-05"
owner: "platform-team"
domain: "kubernetes"
classification: "internal"
tags: ["architecture", "cluster-design", "multi-env", "ha"]
source_url: "https://confluence/wiki/spaces/ARCH/pages/200001"
review_date: "2026-07-05"
doc_type: "architecture"
product: "kubernetes"
audience: "developer,manager,oncall"
status: "current"
---

# Arquitectura: Diseño de Clusters Kubernetes (Prod/Staging/Dev)

## Visión General
Estrategia multi-cluster para separar entornos con diferentes requisitos de disponibilidad, costo y aislamiento.

## Topología de Clusters

| Entorno | Clusters | Nodos | Control Plane | Propósito |
|---------|----------|-------|---------------|-----------|
| **Producción** | 2 (activo/pasivo) | 12-20 c5.2xlarge | 3 AZs, managed (EKS/GKE/AKS) | Tráfico real, SLA 99.95% |
| **Staging** | 1 | 6-8 c5.xlarge | 2 AZs, managed | Pre-prod, testing integración |
| **Desarrollo** | 1 por equipo (3-4) | 3-4 t3.medium | Single AZ, managed | Feature branches, experimentación |

## Diseño de Producción (HA Activo/Pasivo)

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                         PRODUCCIÓN - ACTIVO/PASIVO                          │
│                                                                             │
│   ┌──────────────┐     ┌──────────────┐     ┌──────────────┐               │
│   │   US-EAST-1  │     │   US-WEST-2  │     │   EU-WEST-1  │  (DR cold)    │
│   │  (Primary)   │◀───▶│  (Standby)   │     │  (Disaster)  │               │
│   │              │     │              │     │              │               │
│   │ ┌──────────┐ │     │ ┌──────────┐ │     │ ┌──────────┐ │               │
│   │ │ EKS CP   │ │     │ │ EKS CP   │ │     │ │ EKS CP   │ │               │
│   │ │ 3 AZs    │ │     │ │ 3 AZs    │ │     │ │ 1 AZ     │ │               │
│   │ └──────────┘ │     │ └──────────┘ │     │ └──────────┘ │               │
│   │              │     │              │     │              │               │
│   │ ┌────────┐   │     │ ┌────────┐   │     │ ┌────────┐   │               │
│   │ │ Node   │   │     │ │ Node   │   │     │ │ Node   │   │               │
│   │ │ Group  │   │     │ │ Group  │   │     │ │ Group  │   │               │
│   │ │ 3 AZs  │   │     │ │ 3 AZs  │   │     │ │ 1 AZ   │   │               │
│   │ │ 8-12   │   │     │ │ 4-6    │   │     │ │ 2-3    │   │               │
│   │ └────────┘   │     │ └────────┘   │     │ └────────┘   │               │
│   └──────────────┘     └──────────────┘     └──────────────┘               │
│          │                     │                     │                      │
│          └─────────────────────┼─────────────────────┘                      │
│                                ▼                                            │
│                    ┌───────────────────────┐                               │
│                    │   Global Load Balancer │                               │
│                    │   (Route53 / CloudArmor)│                              │
│                    │   Health checks →      │                               │
│                    │   Failover automático  │                               │
│                    └───────────────────────┘                               │
└─────────────────────────────────────────────────────────────────────────────┘
```

### Failover Strategy
- **RTO**: < 5 min (DNS TTL 60s + health check 30s)
- **RPO**: 0 (DB multi-AZ sync, object storage cross-region replication)
- **Trigger**: ALB health checks fallan 3 consecutivos → Route53 failover
- **Rollback**: Manual (evitar flapping)

## Configuración Común (Todos los Clusters)

### Add-ons Obligatorios
| Componente | Versión | Configuración Clave |
|------------|---------|---------------------|
| **CNI** | Cilium 1.15+ | NetworkPolicy, Hubble, BGP |
| **CSI** | AWS EBS CSI / GCP PD CSI | VolumeSnapshot, encryption |
| **Ingress** | NGINX Ingress Controller 1.10+ | WAF, rate limiting, TLS termination |
| **Cert Manager** | 1.14+ | Let's Encrypt prod/staging, DNS01 |
| **External DNS** | 0.14+ | Route53 / CloudDNS sync automático |
| **Monitoring** | Prometheus Stack 55+ | ServiceMonitors, PodMonitors, AlertManager |
| **Logging** | Fluent Bit + Loki | Multi-line, structured JSON, retention 30d |
| **Secrets** | External Secrets Operator | AWS Secrets Manager / GCP Secret Manager |

### Políticas de Seguridad Base
```yaml
# Pod Security Standards (restricted)
apiVersion: policy/v1beta1
kind: PodSecurityPolicy
metadata:
  name: restricted
spec:
  privileged: false
  allowPrivilegeEscalation: false
  requiredDropCapabilities:
    - ALL
  volumes:
    - configMap
    - emptyDir
    - projected
    - secret
    - downwardAPI
    - persistentVolumeClaim
  hostNetwork: false
  hostIPC: false
  hostPID: false
  runAsUser:
    rule: MustRunAsNonRoot
  seLinux:
    rule: RunAsAny
  fsGroup:
    rule: RunAsAny
```

### Resource Quotas por Namespace (Prod)
```yaml
apiVersion: v1
kind: ResourceQuota
metadata:
  name: compute-quota
  namespace: production
spec:
  hard:
    requests.cpu: "32"
    requests.memory: 64Gi
    limits.cpu: "64"
    limits.memory: 128Gi
    persistentvolumeclaims: "20"
    services.loadbalancers: "5"
    secrets: "50"
    configmaps: "50"
```

## Diferencias por Entorno

| Aspecto | Producción | Staging | Desarrollo |
|---------|------------|---------|------------|
| **Node Groups** | 3 AZs, spot + on-demand mix | 2 AZs, on-demand | 1 AZ, spot |
| **Autoscaling** | Cluster Autoscaler + Karpenter | Cluster Autoscaler | Manual / CA básico |
| **Backup/DR** | Velero diario + cross-region | Velero semanal | N/A |
| **NetworkPolicy** | Default-deny estricto | Default-deny básico | Permisivo (allow-all) |
| **PSP/PodSecurity** | Restricted | Restricted | Baseline |
| **Image Registry** | ECR/GAR con scan + cosign | ECR/GAR con scan | Docker Hub / GHCR |
| **Deployment** | ArgoCD (GitOps) + progressive | ArgoCD | kubectl / helm directo |
| **Cost Control** | Kubecost + budgets | Kubecost | Kubecost (alert only) |

## Staging: Espejo de Producción
- **Mismo Helm values** que prod (salvo replicas, resources, ingress class)
- **Datos**: Subset anonimizado de prod (pg_dump + anonymize script)
- **Acceso**: SSO corporativo + VPN, no público
- **Limpieza**: Cron job nocturno escala a 0 deployments no esenciales

## Desarrollo: Clusters por Equipo
- **Naming**: `dev-<team>-<region>` (ej: `dev-platform-us-east-1`)
- **Propiedad**: Equipo dueño gestiona via GitOps (ArgoCD app-of-apps)
- **TTL**: Auto-destroy tras 14 días inactividad (tag `ttl: 14d`)
- **Shared Services**: DB compartida en cluster `dev-shared` (PostgreSQL, Redis, Kafka)

## Networking Inter-Cluster
```
Prod (VPC 10.0.0.0/16)     Staging (VPC 10.1.0.0/16)     Dev (VPC 10.10.0.0/16)
       │                           │                          │
       └─────────── Transit Gateway / VPC Peering ────────────┘
                              │
                    ┌─────────┴─────────┐
                    │  Shared Services  │
                    │  (DB, Cache, MQ)  │
                    │  VPC 10.100.0.0/16│
                    └───────────────────┘
```

## Referencias
- [EKS Best Practices](https://aws.github.io/aws-eks-best-practices/)
- [GKE Enterprise Architecture](https://cloud.google.com/architecture/kubernetes-engine-enterprise-setup)
- [Multi-cluster Kubernetes](https://kubernetes.io/docs/concepts/cluster-administration/multi-cluster/)
- [Cilium Multi-cluster](https://docs.cilium.io/en/stable/network/clustermesh/)