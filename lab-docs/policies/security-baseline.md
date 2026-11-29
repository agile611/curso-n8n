---
doc_id: "policy-security-baseline"
title: "Política: Security Baseline (PSP, NetworkPolicy, RBAC, Secrets)"
version: "2.2"
date: "2026-01-08"
owner: "platform-team"
domain: "security"
classification: "internal"
tags: ["policy", "security", "psp", "networkpolicy", "rbac", "secrets", "baseline"]
source_url: "https://confluence/wiki/spaces/SEC/pages/123477"
review_date: "2026-07-08"
doc_type: "policy"
product: "kubernetes"
audience: "developer,platform,security,oncall"
status: "current"
---

# Política: Security Baseline

## Propósito
Definir la configuración mínima de seguridad obligatoria para todos los clusters Kubernetes y workloads en la organización. Cumplimiento requerido para pasar a producción.

## Alcance
- **Todos los clusters**: prod, staging, dev
- **Todos los namespaces**: system, platform, aplicaciones, equipos
- **Todos los workloads**: Deployments, StatefulSets, DaemonSets, Jobs, CronJobs
- **Excepciones**: Solo vía proceso de excepción documentado (Security Exception Request)

---

## 1. Pod Security Standards (PSS / PSA)

### Niveles por Entorno
| Entorno | Nivel PSS | Enforcement |
|---------|-----------|-------------|
| **Producción** | `restricted` | `enforce` |
| **Staging** | `restricted` | `enforce` |
| **Desarrollo** | `baseline` | `warn` + `audit` |

### Configuración Namespace (Obligatoria)
```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: <namespace>
  labels:
    # Pod Security Standards (K8s 1.25+)
    pod-security.kubernetes.io/enforce: restricted
    pod-security.kubernetes.io/audit: restricted
    pod-security.kubernetes.io/warn: restricted
    
    # Versión para compatibilidad (K8s 1.23-1.24)
    pod-security.kubernetes.io/enforce-version: v1.28
```

### Requisitos `restricted` (Resumen)
| Control | Requisito |
|---------|-----------|
| **Privileged containers** | Prohibido (`privileged: false`) |
| **Host namespaces** | Prohibido (`hostNetwork: false`, `hostPID: false`, `hostIPC: false`) |
| **Host filesystem** | Prohibido (`hostPath` volumes solo read-only specific paths) |
| **Capabilities** | Drop ALL, add solo `NET_BIND_SERVICE` si puerto < 1024 |
| **RunAsUser** | MustRunAsNonRoot (UID > 0) |
| **RunAsGroup** | MustRunAsNonRoot (GID > 0) |
| **FSGroup** | MustRunAs (GID > 0) |
| **SELinux** | RunAsAny (managed by platform) |
| **Seccomp** | RuntimeDefault o Localhost profile |
| **Volume types** | Solo: configMap, emptyDir, projected, secret, downwardAPI, PVC |

### Excepciones Comunes (Requieren Security Exception)
| Excepción | Justificación Típica | Alternativa Preferida |
|-----------|---------------------|----------------------|
| `hostNetwork: true` | CNI plugins, node monitoring | DaemonSet con hostNetwork solo para system pods |
| `privileged: true` | Storage drivers, device plugins | CSI drivers, device plugin framework |
| `runAsUser: 0` | Legacy apps, init containers | Rebuild image con non-root user |
| `capabilities: [SYS_ADMIN]` | Mount propagation, namespace ops | CSI sidecar, projected volumes |

---

## 2. NetworkPolicy (Default Deny)

### Principio: Zero Trust Network
**Todos los namespaces deben tener NetworkPolicy default-deny para Ingress y Egress.**

### Plantilla Base (Aplicar a cada namespace)
```yaml
# 1. Default Deny Ingress
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-ingress
  namespace: <namespace>
spec:
  podSelector: {}
  policyTypes:
  - Ingress
  # Sin reglas = deniega todo ingress

---
# 2. Default Deny Egress
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-egress
  namespace: <namespace>
spec:
  podSelector: {}
  policyTypes:
  - Egress
  # Sin reglas = deniega todo egress

---
# 3. Allow DNS (Obligatorio para resolución)
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-dns
  namespace: <namespace>
spec:
  podSelector: {}
  policyTypes:
  - Egress
  egress:
  - to:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: kube-system
    ports:
    - protocol: UDP
      port: 53
    - protocol: TCP
      port: 53

---
# 4. Allow Intra-namespace (Opcional, según arquitectura)
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-intra-namespace
  namespace: <namespace>
spec:
  podSelector: {}
  policyTypes:
  - Ingress
  - Egress
  ingress:
  - from:
    - podSelector: {}
  egress:
  - to:
    - podSelector: {}
```

### Reglas de Allow Específicas (Patrones)

#### Ingress: Frontend → Backend
```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-frontend-to-backend
  namespace: backend
spec:
  podSelector:
    matchLabels:
      app: backend
  policyTypes:
  - Ingress
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          name: frontend
    - podSelector:
        matchLabels:
          app: frontend
    ports:
    - protocol: TCP
      port: 8080
```

#### Egress: Backend → Database (External/Managed)
```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-backend-to-database
  namespace: backend
spec:
  podSelector:
    matchLabels:
      app: backend
  policyTypes:
  - Egress
  egress:
  - to:
    - ipBlock:
        cidr: 10.0.10.0/24  # RDS/CloudSQL subnet
        except:
        - 10.0.10.1/32  # Excluir bastion si en mismo rango
    ports:
    - protocol: TCP
      port: 5432
```

#### Egress: External APIs (Allowlist por CIDR/FQDN)
```yaml
# Para FQDN: usar Cilium FQDN policies (L7) o external-dns + IPBlock
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-egress-to-stripe
  namespace: payments
spec:
  podSelector:
    matchLabels:
      app: payment-processor
  policyTypes:
  - Egress
  egress:
  - to:
    - ipBlock:
        cidr: 3.135.0.0/16  # Stripe IP ranges (actualizar periódicamente)
    ports:
    - protocol: TCP
      port: 443
```

### Cilium NetworkPolicy (L7 - Recomendado para APIs)
```yaml
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: api-allow-get-health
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
          path: "/health"
        - method: "GET"
          path: "/api/v1/public/*"
```

---

## 3. RBAC (Principio de Menor Privilegio)

### Roles por Persona/Equipo

#### Desarrolladores (Developer Role)
```yaml
# ClusterRole (namespaced via RoleBinding)
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: developer
rules:
# Read access to workloads
- apiGroups: ["", "apps", "batch", "extensions"]
  resources: ["deployments", "statefulsets", "daemonsets", "jobs", "cronjobs", "pods", "replicasets"]
  verbs: ["get", "list", "watch"]
# Read access to config & secrets (no data)
- apiGroups: [""]
  resources: ["configmaps", "secrets"]
  verbs: ["get", "list", "watch"]
# Read access to networking
- apiGroups: ["networking.k8s.io"]
  resources: ["ingresses", "networkpolicies"]
  verbs: ["get", "list", "watch"]
# Read access to storage
- apiGroups: ["", "storage.k8s.io"]
  resources: ["persistentvolumeclaims", "storageclasses"]
  verbs: ["get", "list", "watch"]
# Create/update own workloads (via CI/CD SA, no directo)
# NO: delete, patch, create pods directly
```

#### Platform Engineers (Platform Role)
```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: platform-engineer
rules:
# Full workload management
- apiGroups: ["", "apps", "batch"]
  resources: ["deployments", "statefulsets", "daemonsets", "jobs", "cronjobs", "pods", "replicasets"]
  verbs: ["*"]
# Config & Secrets management
- apiGroups: [""]
  resources: ["configmaps", "secrets"]
  verbs: ["*"]
# Networking
- apiGroups: ["networking.k8s.io", "cilium.io"]
  resources: ["ingresses", "networkpolicies", "ciliumnetworkpolicies"]
  verbs: ["*"]
# Storage
- apiGroups: ["", "storage.k8s.io", "snapshot.storage.k8s.io"]
  resources: ["persistentvolumes", "persistentvolumeclaims", "storageclasses", "volumesnapshots", "volumesnapshotclasses"]
  verbs: ["*"]
# Custom resources (ArgoCD, Cert-Manager, External-Secrets, etc.)
- apiGroups: ["argoproj.io", "cert-manager.io", "external-secrets.io", "velero.io"]
  resources: ["*"]
  verbs: ["*"]
# NO: Cluster-admin, node management, RBAC management
```

#### On-Call (Oncall Role)
```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: oncall
rules:
# Read everything for debugging
- apiGroups: ["*"]
  resources: ["*"]
  verbs: ["get", "list", "watch"]
# Restart/scale/rollback (no create/delete)
- apiGroups: ["apps"]
  resources: ["deployments", "statefulsets", "daemonsets"]
  verbs: ["patch", "update"]
- apiGroups: [""]
  resources: ["pods"]
  verbs: ["delete"]  # Para forzar restart
# Logs access
- apiGroups: [""]
  resources: ["pods/log", "pods/exec"]
  verbs: ["get", "create"]
```

#### Break-Glass (Emergency Admin)
```yaml
# ClusterRoleBinding con expiración (4h) via script
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: break-glass-<user>-<timestamp>
  annotations:
    expires-at: "2026-01-15T14:00:00Z"
    incident-ref: "INC-12345"
subjects:
- kind: User
  name: <user@company.com>
  apiGroup: rbac.authorization.k8s.io
roleRef:
  kind: ClusterRole
  name: cluster-admin
  apiGroup: rbac.authorization.k8s.io
```

### Service Accounts para Workloads
```yaml
# Cada aplicación tiene su SA dedicado
apiVersion: v1
kind: ServiceAccount
metadata:
  name: platform-api
  namespace: production
  annotations:
    # IRSA (AWS) / Workload Identity (GCP) / Azure AD Workload Identity
    eks.amazonaws.com/role-arn: arn:aws:iam::123456789012:role/platform-api-prod
    # Automount token solo si necesario
    # automountServiceAccountToken: "false"
---
# RoleBinding namespace-scoped
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: platform-api-rbac
  namespace: production
subjects:
- kind: ServiceAccount
  name: platform-api
  namespace: production
roleRef:
  kind: Role
  name: platform-api-role
  apiGroup: rbac.authorization.k8s.io
---
# Role con permisos mínimos
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: platform-api-role
  namespace: production
rules:
- apiGroups: [""]
  resources: ["configmaps", "secrets"]
  resourceNames: ["platform-api-config", "platform-api-secret"]
  verbs: ["get", "watch"]
- apiGroups: [""]
  resources: ["pods"]
  verbs: ["get", "list"]  # Para service discovery interno
```

---

## 4. Gestión de Secretos

### Principios
1. **Nunca** secretos en código, ConfigMaps, Docker images, Helm values.yaml
2. **Siempre** External Secrets Operator + Vault/Secrets Manager/Parameter Store
3. **Rotación automática** cada 30-90 días según criticidad
4. **Acceso Just-In-Time** para humanos (break-glass, no standing access)

### Arquitectura
```
┌─────────────────────────────────────────────────────────────────┐
                    SECRETS MANAGEMENT FLOW                       
│                                                                 │
│  ┌──────────────┐     ┌─────────────────┐     ┌────────────┐   │
│  │  Vault /     │────▶│ External Secrets │────▶│ Kubernetes │   │
│  │  AWS SM /    │     │    Operator      │     │  Secrets   │   │
│  │  GCP SM /    │     │                  │     │            │   │
│  │  Azure KV    │     │  (ClusterScoped) │     │ (Namespace)│   │
│  └──────────────┘     └─────────────────┘     └────────────┘   │
│         │                      │                      │         │
│         │                      │                      ▼         │
│         │                      │              ┌────────────┐   │
│         │                      └─────────────▶│  Workload  │   │
│         │    (Sync cada 30s / on change)      │  (SA +     │   │
│         │                                     │  Volume)   │   │
│         │                                     └────────────┘   │
│         ▼                                                        
│  ┌─────────────────┐                                            
│  │  Rotation       │                                            
│  │  Engine         │                                            
│  │  (30-90 días)   │                                            
│  └─────────────────┘                                            
└─────────────────────────────────────────────────────────────────┘
```

### ExternalSecret Template (Estándar)
```yaml
apiVersion: external-secrets.io/v1beta1
kind: ExternalSecret
metadata:
  name: platform-api-secret
  namespace: production
spec:
  refreshInterval: 30s
  secretStoreRef:
    name: vault-backend
    kind: ClusterSecretStore
  target:
    name: platform-api-secret
    creationPolicy: Owner
    template:
      engineVersion: v2
      data:
        # Transformaciones comunes
        DATABASE_URL: "{{ .DATABASE_USER }}:{{ .DATABASE_PASSWORD }}@{{ .DATABASE_HOST }}:{{ .DATABASE_PORT }}/{{ .DATABASE_NAME }}"
        REDIS_URL: "redis://:{{ .REDIS_PASSWORD }}@{{ .REDIS_HOST }}:6379"
        JWT_SECRET: "{{ .JWT_SECRET }}"
  data:
  - secretKey: DATABASE_USER
    remoteRef:
      key: platform/api/prod
      property: database_user
  - secretKey: DATABASE_PASSWORD
    remoteRef:
      key: platform/api/prod
      property: database_password
  - secretKey: DATABASE_HOST
    remoteRef:
      key: platform/api/prod
      property: database_host
  - secretKey: DATABASE_PORT
    remoteRef:
      key: platform/api/prod
      property: database_port
  - secretKey: DATABASE_NAME
    remoteRef:
      key: platform/api/prod
      property: database_name
  - secretKey: REDIS_PASSWORD
    remoteRef:
      key: platform/redis/prod
      property: password
  - secretKey: REDIS_HOST
    remoteRef:
      key: platform/redis/prod
      property: host
  - secretKey: JWT_SECRET
    remoteRef:
      key: platform/api/prod
      property: jwt_secret
```

### ClusterSecretStore (AWS Secrets Manager)
```yaml
apiVersion: external-secrets.io/v1beta1
kind: ClusterSecretStore
metadata:
  name: aws-secretsmanager
spec:
  provider:
    aws:
      service: SecretsManager
      region: us-east-1
      auth:
        jwt:
          serviceAccountRef:
            name: external-secrets-sa
            namespace: external-secrets
```

### Rotación Automática
```yaml
# En Vault/AWS Secrets Manager: configurar rotación
# AWS Secrets Manager Rotation Lambda:
# - Schedule: 30 días (DB passwords), 90 días (API keys)
# - Lambda: genera nuevo secret, actualiza DB/users, actualiza secret
# - ExternalSecrets detecta cambio → actualiza K8s Secret → rolling restart pods

# Anotación en Deployment para restart automático:
annotations:
  secret.reloader.stakater.com/reload: "platform-api-secret"
  # O usar: kubectl rollout restart deployment/platform-api
```

### Acceso Humano (Break-Glass)
```bash
# 1. Solicitar via Jira: Security Exception - Secret Access
# 2. Aprobación: Security Lead + Platform Lead
# 3. Acceso temporal (1h) via:
#    - Vault UI (lease TTL 1h)
#    - AWS Console (session 1h)
#    - `kubectl get secret <name> -o jsonpath='{.data.key}' | base64 -d` (auditado)
# 4. Revocación automática tras expiración
# 5. Auditoría: CloudTrail / Vault Audit Log → SIEM
```

---

## 5. Admission Control (Validación en Admission)

### Kyverno Policies (Reemplazo PSP)
```yaml
# Requerir non-root user
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: require-non-root-user
spec:
  validationFailureAction: Enforce
  rules:
  - name: check-runAsUser
    match:
      any:
      - resources:
          kinds: ["Pod"]
    validate:
      message: "Container must run as non-root user (runAsUser > 0)"
      pattern:
        spec:
          containers:
          - securityContext:
              runAsUser: ">0"
          initContainers:
          - securityContext:
              runAsUser: ">0"

---
# Requerir drop ALL capabilities
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: drop-all-capabilities
spec:
  validationFailureAction: Enforce
  rules:
  - name: check-capabilities
    match:
      any:
      - resources:
          kinds: ["Pod"]
    validate:
      message: "All capabilities must be dropped (only NET_BIND_SERVICE allowed for ports < 1024)"
      pattern:
        spec:
          containers:
          - securityContext:
              capabilities:
                drop: ["ALL"]
                # add: ["NET_BIND_SERVICE"]  # Opcional si puerto < 1024

---
# Prohibir hostPath volumes (except system namespaces)
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: disallow-hostpath
spec:
  validationFailureAction: Enforce
  rules:
  - name: check-hostpath
    match:
      any:
      - resources:
          kinds: ["Pod"]
    exclude:
      any:
      - resources:
          namespaces: ["kube-system", "cilium", "monitoring", "ingress-nginx"]
    validate:
      message: "hostPath volumes are not allowed"
      deny:
        conditions:
        - key: "{{ has(volumes[*].hostPath) }}"
          operator: Equals
          value: true
```

### OPA Gatekeeper (Alternativa)
```yaml
# ConstraintTemplate + Constraint similar a Kyverno
# Ver: https://github.com/open-policy-agent/gatekeeper-library
```

---

## 6. Image Security

### Políticas de Imagen
| Requisito | Implementación |
|-----------|----------------|
| **Base images aprobadas** | Lista blanca en Kyverno: `registry.company.com/base/*`, `docker.io/library/*` (solo official) |
| **Image scanning** | Trivy/Grype en CI/CD → fail en HIGH/CRITICAL |
| **Signature verification** | Cosign + Sigstore → `cosign verify` en admission (Kyverno) |
| **Tag immutability** | No `latest`, solo semver tags (`v1.2.3`) o SHA digests |
| **Private registry only** | ImagePullSecrets obligatorio, no Docker Hub público en prod |

### Kyverno Image Verification
```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: verify-image-signature
spec:
  validationFailureAction: Enforce
  rules:
  - name: check-cosign-signature
    match:
      any:
      - resources:
          kinds: ["Pod"]
    verifyImages:
    - image: "*"
      key: |-
        -----BEGIN PUBLIC KEY-----
        MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE...
        -----END PUBLIC KEY-----
      # O usar keyless (fulcio/rekor)
      # keyless:
      #   issuer: "https://token.actions.githubusercontent.com"
      #   subject: "https://github.com/company/repo/.github/workflows/ci.yml@refs/heads/main"
```

---

## 7. Auditoría y Cumplimiento

### Controles Automatizados (CI/CD + Admission)
| Control | Herramienta | Frecuencia |
|---------|-------------|------------|
| PSS compliance | Kyverno/PSA | Admission (real-time) |
| NetworkPolicy coverage | Custom controller | Cada 1h |
| RBAC least privilege | Custom script | Diario |
| Secrets management | External Secrets + Vault audit | Real-time |
| Image signatures | Kyverno cosign | Admission |
| Vulnerability scan | Trivy | CI/CD pipeline |

### Reportes de Cumplimiento
```bash
# Script diario (ejecutado via CronJob)
# 1. Escanear todos los namespaces
# 2. Verificar: PSS labels, NetworkPolicy count, RBAC bindings, ExternalSecrets sync
# 3. Generar reporte: compliant / non-compliant / exceptions
# 4. Enviar a #security-compliance Slack
# 5. Crear tickets Jira para non-compliant sin excepción
```

### Excepciones de Seguridad
```yaml
# Proceso formal:
# 1. Ticket Jira: Security Exception Request
# 2. Campos obligatorios:
#    - Qué control se exceptúa
#    - Justificación técnica/negocio
#    - Mitigaciones compensatorias
#    - Fecha expiración (máx 90 días)
#    - Owner responsable
# 3. Aprobación: Security Lead + Platform Lead
# 4. Etiquetado en recursos:
annotations:
  security-exception: "SE-2026-001"
  security-exception-expires: "2026-04-15"
  security-exception-reason: "Legacy app requires runAsUser: 0 until refactor Q2"
# 5. Revisión automática 30 días antes de expiración
```

---

## Referencias
- [Kubernetes Pod Security Standards](https://kubernetes.io/docs/concepts/security/pod-security-standards/)
- [NetworkPolicy Documentation](https://kubernetes.io/docs/concepts/services-networking/network-policies/)
- [RBAC Best Practices](https://kubernetes.io/docs/reference/access-authn-authz/rbac/)
- [External Secrets Operator](https://external-secrets.io/)
- [Kyverno Policies](https://kyverno.io/policies/)
- [Cosign Keyless Signing](https://docs.sigstore.dev/cosign/keyless/)
- [CIS Kubernetes Benchmark](https://www.cisecurity.org/benchmark/kubernetes)
- [NIST SP 800-190](https://csrc.nist.gov/publications/detail/sp/800-190/final)