---
doc_id: "faq-access-requests"
title: "FAQ: Cómo Solicitar Accesos (Kubernetes, Cloud, DB, Git)"
version: "1.2"
date: "2026-01-10"
owner: "platform-team"
domain: "operations"
classification: "internal"
tags: ["faq", "access", "rbac", "iam", "onboarding"]
source_url: "https://confluence/wiki/spaces/OPS/pages/123464"
review_date: "2026-07-10"
doc_type: "faq"
product: "kubernetes"
audience: "developer,manager,oncall"
status: "current"
---

# FAQ: Cómo Solicitar Accesos

## Proceso General
Todas las solicitudes de acceso siguen el mismo flujo:
1. **Ticket** en Jira/ServiceNow: `Access Request` → Template `Platform Access`
2. **Aprobación**: Manager + Owner del recurso (Platform Lead para K8s/Cloud)
3. **Provisión**: Equipo Platform (automatizado via Terraform/ArgoCD)
4. **Notificación**: Slack DM + email con credenciales/instrucciones
5. **Revisión**: Accesos revisados cada 90 días (auto-expiran si no se renuevan)

---

## Kubernetes (EKS/GKE/AKS)

### Tipos de Acceso
| Rol | Permisos | Uso Típico | Duración |
|-----|----------|------------|----------|
| **view** | Read-only: pods, svc, configmaps, secrets (no data) | Debug, monitoring, auditoría | 90 días |
| **developer** | Create/Update/Delete: deployments, pods, jobs, PVCs, secrets, configmaps | Desarrollo, CI/CD | 90 días |
| **admin** | Full cluster access (incluye nodes, CRDs, RBAC) | Platform team, emergencies | 30 días (renovable) |
| **break-glass** | Admin temporal con auditoría completa | Incidentes P1 | 4 horas (auto-expira) |

### Cómo Solicitar
```yaml
# Jira Template: Platform Access - Kubernetes
Summary: "[K8s Access] <Nombre> - <Rol> - <Cluster(s)>"
Description:
  - **Solicitante**: <usuario@company.com>
  - **Manager aprobador**: <manager@company.com>
  - **Cluster(es)**: prod-us-east-1, staging-us-east-1
  - **Namespace(s)**: production, staging (o * para todos)
  - **Rol solicitado**: view / developer / admin
  - **Justificación**: "Necesito debuggear deployments en staging para feature X"
  - **Duración**: 90 días (estándar) / 30 días (admin)
  - **Fecha fin prevista**: YYYY-MM-DD
```

### Provisión (Automatizada)
```bash
# Platform team ejecuta (o pipeline CI/CD):
# 1. Crear/actualizar ClusterRoleBinding
kubectl create clusterrolebinding <user>-<role> \
  --clusterrole=<role> \
  --user=<user@company.com>

# 2. O para namespace específico:
kubectl create rolebinding <user>-<role> -n <ns> \
  --clusterrole=<role> \
  --user=<user@company.com>

# 3. Configurar kubeconfig para usuario
# Generar token (service account) o usar OIDC/IRSA
# Entregar instrucciones: kubectl config set-credentials ...
```

### Verificación
```bash
# Usuario verifica su acceso:
kubectl auth can-i get pods -n production
kubectl auth can-i create deployments -n staging
kubectl auth can-i "*" "*"  # Para admin
```

---

## Cloud Provider (AWS / GCP / Azure)

### AWS - IAM Roles (Recomendado) vs Users
| Tipo | Uso | Gestión |
|------|-----|---------|
| **IAM Role (SSO)** | Acceso humano via AWS SSO / Identity Center | Grupos AD/Okta → Permission Sets |
| **IAM Role (IRSA)** | Pods en EKS accediendo a AWS (S3, DynamoDB, etc.) | Anotación en SA: `eks.amazonaws.com/role-arn` |
| **IAM User + Keys** | **SOLO** legacy/terceros sin SSO | Rotación 90 días, MFA obligatorio |

### Cómo Solicitar AWS
```yaml
# Jira Template: Platform Access - AWS
Summary: "[AWS Access] <Nombre> - <Permission Set> - <Account(s)>"
Description:
  - **Solicitante**: <usuario@company.com>
  - **Manager**: <manager@company.com>
  - **Account(s)**: prod-123456789012, staging-123456789012
  - **Permission Set**: PowerUserAccess / ReadOnlyAccess / Custom (adjuntar policy JSON)
  - **Justificación**: "Deploy de infraestructura via Terraform en staging"
  - **MFA**: Confirmado activado en Okta/AD
  - **Duración**: 90 días
```

### GCP - IAM Roles
```yaml
# Roles comunes:
# roles/viewer - Lectura
# roles/editor - Lectura/Escritura (proyectos)
# roles/owner - Full (solo platform leads)
# roles/container.developer - GKE developer
# roles/storage.objectAdmin - GCS
# roles/cloudsql.client - Cloud SQL
```

### Azure - RBAC
```yaml
# Roles comunes:
# Reader - Lectura
# Contributor - Lectura/Escritura (resource groups)
# Owner - Full (solo platform leads)
# Azure Kubernetes Service Cluster User Role - AKS access
# Storage Blob Data Contributor - Azure Storage
```

---

## Bases de Datos (PostgreSQL, MySQL, MongoDB, Redis)

### Tipos de Acceso
| Nivel | Permisos | Uso |
|-------|----------|-----|
| **readonly** | SELECT only | Reporting, analytics, debug |
| **readwrite** | SELECT, INSERT, UPDATE, DELETE | Aplicaciones, migraciones |
| **admin** | DDL, users, replication, backup | DBAs, platform team |

### Cómo Solicitar
```yaml
# Jira Template: Platform Access - Database
Summary: "[DB Access] <Nombre> - <DB Instance> - <Nivel>"
Description:
  - **Solicitante**: <usuario@company.com>
  - **Manager**: <manager@company.com>
  - **Instancia**: prod-postgres-primary (RDS/CloudSQL)
  - **Base de datos**: platform_db / analytics_db
  - **Nivel**: readonly / readwrite / admin
  - **IP origen**: <IP oficina/VPN> O "via bastion/SSM"
  - **Justificación**: "Análisis de datos para reporte mensual"
  - **Duración**: 30 días (readonly) / 90 días (readwrite)
```

### Provisión (Automatizada)
```bash
# PostgreSQL (RDS/CloudSQL):
# 1. Crear usuario via Terraform/CloudFormation
# 2. Grant permisos:
GRANT CONNECT ON DATABASE platform_db TO <user>;
GRANT USAGE ON SCHEMA public TO <user>;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO <user>;
# Para readwrite:
GRANT INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO <user>;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO <user>;

# 3. Entregar credenciales via Secrets Manager / Vault
# 4. Usuario conecta via:
psql "host=<endpoint> port=5432 dbname=platform_db user=<user> password=<secret>"
```

### Conexión Segura (Patrón Recomendado)
```bash
# 1. SSM Session Manager / Cloud SQL Proxy / Azure Bastion
# 2. Puerto local forwarding:
aws ssm start-session --target <bastion-instance-id> \
  --document-name AWS-StartPortForwardingSessionToRemoteHost \
  --parameters '{"host":["<db-endpoint>"],"portNumber":["5432"],"localPortNumber":["5432"]}'

# 3. Conectar localmente:
psql "host=localhost port=5432 dbname=platform_db user=<user> password=<secret>"
```

---

## Git (GitHub / GitLab / Bitbucket)

### Acceso a Repositorios
| Nivel | Permisos | Solicitud |
|-------|----------|-----------|
| **Read** | Clone, pull, issues | Auto via team membership |
| **Write** | Push, PR, merge | Manager approval |
| **Admin** | Settings, branch protection, secrets | Platform lead + security review |

### Cómo Solicitar
```yaml
# Jira Template: Platform Access - Git
Summary: "[Git Access] <Nombre> - <Org/Repo> - <Nivel>"
Description:
  - **Solicitante**: <usuario@company.com>
  - **Manager**: <manager@company.com>
  - **Organización**: company-org
  - **Repositorio(s)**: platform-infra, platform-api, *
  - **Nivel**: Read / Write / Admin
  - **Equipo GitHub**: @company/platform-developers (auto-add)
  - **Justificación**: "Contribuir a platform-api para feature X"
  - **GPG/SSH key**: Confirmada configurada
  - **2FA**: Confirmado activado
```

### Buenas Prácticas Git
- **SSH keys** preferidas sobre HTTPS + PAT
- **GPG signing** obligatorio para commits en `main`/`production`
- **Branch protection**: Requerir PR + 1 approval + CI pass
- **Secrets**: Nunca en código → usar GitHub Secrets / Vault / SealedSecrets

---

## Renovación y Revocación

### Renovación (Automática + Recordatorio)
- **30 días antes**: Email + Slack reminder al solicitante y manager
- **7 días antes**: Segundo reminder
- **Día de expiración**: Acceso revocado automáticamente
- **Renovar**: Responder al ticket original con "Renovar 90 días" + justificación actualizada

### Revocación Inmediata
- **Offboarding**: HR notifica → Platform revoca en < 1 hora
- **Cambio de rol**: Manager notifica → Ajuste de permisos en 24h
- **Incidente seguridad**: Security team → Revocación inmediata + auditoría

### Auditoría Trimestral
```bash
# Script auditoría (ejecutado por platform team):
# 1. Listar todos los ClusterRoleBindings / IAM policies / DB users
# 2. Cross-referenciar con directorio activo (Okta/AD)
# 3. Identificar: usuarios inactivos > 30d, accesos sin ticket, roles excesivos
# 4. Generar reporte → revisar con managers
# 5. Revocar accesos huérfanos
```

---

## Contactos y SLA

| Tipo Acceso | Equipo Responsable | SLA Provisión |
|-------------|-------------------|---------------|
| Kubernetes | Platform Team | 4 horas laborables |
| AWS/GCP/Azure | Cloud Platform Team | 4 horas laborables |
| Databases | Platform Team / DBA | 8 horas laborables |
| Git | Platform Team | 2 horas laborables |
| Break-glass K8s | Platform Lead (on-call) | 15 min |

**Canales Slack:**
- `#platform-access-requests` - Preguntas, seguimiento tickets
- `#platform-lead` - Escalaciones, break-glass, urgencias
- `#security-access` - Incidentes, auditorías, revocaciones

---

## Referencias
- [Access Control Policy](https://confluence/wiki/spaces/SEC/pages/123465)
- [Offboarding Checklist](https://confluence/wiki/spaces/HR/pages/123466)
- [Terraform Access Modules](https://github.com/company/terraform-modules/tree/main/access)
- [Break-glass Procedure](https://confluence/wiki/spaces/OPS/pages/123467)