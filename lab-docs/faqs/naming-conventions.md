---
doc_id: "naming-conventions"
title: "Convenciones de Nombrado (Resources, Labels, Namespaces)"
version: "2.1"
date: "2026-01-15"
owner: "platform-team"
domain: "platform"
classification: "internal"
tags: ["naming", "conventions", "labels", "resources"]
source_url: "https://confluence/wiki/spaces/OPS/pages/123468"
review_date: "2026-07-15"
doc_type: "naming"
product: "kubernetes"
audience: "developer,platform,oncall"
status: "current"
---

# Convenciones de Nombrado

## Estilo General
- **Kebab-case** para nombres de recursos (recomendado por Kubernetes)
- **Snake_case** para variables de entorno y archivos de configuración
- **SCREAMING_SNAKE_CASE** para constantes y flags de línea de comando
- **UpperCamelCase** para tipos y structs (Go/Java)
- **LowerCamelCase** para parámetros y argumentos

> **Regla de oro:** "Si el nombre tiene más de 3 palabras, considerar refactorizar la entidad o dividir en sub-componentes."

---

## Recursos de Kubernetes

### Nombres de Namespace
```yaml
# Estructura organizativa por entorno y equipo
# {entorno}-{equipo}-{área}

# Ejemplos:
- production-platform
- production-analytics
- staging-platform
- staging-analytics
- dev-platform-team-a
- dev-platform-team-b
- dev-data-pipeline
- infra-internal
- security-monitoring

# Patrones prohibidos:
- Nombres con espacios: `prod cluster` ❌
- Nombres con guiones bajados para entorno: `prod_cluster` ❌ (usar kebab)
- Nombres muy largos (>24 chars): `production-primary-cluster-ns` ⚠️ (revisar)
```

### Nombres de Deployment/StatefulSet
```yaml
# Estructura: {aplicacion}-{entorno}-{rol}
# Ejemplos:
- platform-api-prod
- platform-api-staging
- platform-api-dev
- postgres-prod
- redis-staging
- nginx-ingress-prod
- backend-worker-dev

# Patrones:
- Prefijo de aplicación + guion + entorno
- Evitar: números sin sentido (ej: app-v2-3), fechas en nombre (ej: app-20240101)

# Helm chart naming:
apiVersion: v2
appVersion: "1.2.0"
name: "platform-api"
description: "Platform API service"
version: "1.2.0"
tappers: []
kubeVersion: ">=1.24.0"
type: application
```

### Nombres de Servicio (Service)
```yaml
# Estructura: {aplicacion}-{entorno}-{tipo}
# Ejemplos:
- platform-api-prod
- platform-api-staging
- postgres-prod-rw
- postgres-prod-ro  # Read-only replica service
- redis-staging
- nginx-ingress-prod
- backend-worker-prod

# Service types y naming:
- ClusterIP: nombre interno, no expuesto externamente
- NodePort: incluye "nodeport" o sufijo -np
- LoadBalancer: nombre estándar, annotations para LB name
- ExternalName: nombre canonicalico

# Annotations para LB name (AWS ALB):
metadata:
  annotations:
    alb.ingress.kubernetes.io/target-type: "ip"
    alb.ingress.kubernetes.io/certificate-arn: "arn:aws:acme:cert123"
    alb.ingress.kubernetes.io/scheme: "internet-facing"
    alb.ingress.kubernetes.io/security-groups: "sg-0123456789abcdef0"
```

### Nombres de ConfigMap/Secret
```yaml
# ConfigMap: {aplicacion}-{entorno}-config
# Ejemplos:
- platform-api-prod-config
- platform-api-staging-config
- postgres-prod-config

# Secret: {aplicacion}-{entorno}-secret
# Ejemplos:
- platform-api-prod-secret
- platform-api-staging-secret
- postgres-prod-secret

# Patrones especiales:
- Prefijo `tls-` para certificados: `tls-platform-api-prod-secret`
- Prefijo `db-` para credenciales BD: `db-platform-api-prod-secret`
- Prefijo `ssh-` para llaves SSH: `ssh-bastion-admin-secret`

# Rotación automática:
# - Secrets con anotación `rotate: "true"` → pipeline CI/CD cada 30 días
# - Secrets con `rotation-date: "2024-01-15"` → próxima rotación tracking
```

---

## Labels y Selectores

### Estructura de Labels (estándar organización)
```yaml
# Estructura obligatoria (todos los recursos deben tener estos 4 labels mínimos):
# {entorno}-{tipo}-{equipo}-{propiedad}

# Ejemplo completo:
metadata:
  labels:
    env: production      # Environment: production|staging|dev
    app: platform-api    # Application name
    team: platform       # Team: platform|data|infra|security
    tier: api            # Tier: api|db|cache|worker|infra

# Labels adicionales según necesidad:
# version: "2.1.0"
# release: "r20240115"  # Release tag/date
# version-semver: "2.1.0"  # Semantic version
# managed-by: "ArgoCD"   # Deployment tool
# owned-by: "team-platform"  # Team ownership
# cost-center: "CC-1234"  # Cost allocation

# Selectores comunes (usados en NP, HPA, RBAC):
# Solo recursos de producción del equipo platform:
kubectl get pods -l env=production,team=platform

# Recursos de staging con versión específica:
kubectl get deployments -l env=staging,version="2.3.1"

# Recursos con label no estándar (evitar si posible):
# Si usas labels custom, documentarlos en README o wiki
```

### Labels para NetworkPolicy
```yaml
# Patrones recomendados para NetworkPolicy podSelector/namespaceSelector:

# Por entorno (islamiento entre entornos):
namespaceSelector:
  matchLabels:
    env: production

# Por aplicación (quién puede hablar con quién):
podSelector:
  matchLabels:
    app: platform-api
    tier: api

# Combinado (entorno + aplicación):
podSelector:
  matchLabels:
    env: production
    app: platform-api
```

---

## Names de Archivos y Directorios

### Estructura de Repositorio (Git)
```
repo-root/
├── charts/
│   └── platform-api/
│       ├── Chart.yaml
│       ├── charts/
│       ├── templates/
│       │   ├── deployment.yaml
│       │   ├── service.yaml
│       │   └── ingress.yaml
│       ├── values.yaml
│       └── charts/  # Sub-charts si aplica
├── docs/
│   └── architecture/
│       ├── networking.md
│       ├── storage.md
│       └── naming-conventions.md
├── manifests/
│   ├── base/        # Recursos puros (kustomize base)
│   │   ├── namespace.yaml
│   │   ├── configmap-platform-api-prod-config
│   │   ├── secret-platform-api-prod-secret
│   │   ├── deployment-platform-api-prod
│   │   ├── service-platform-api-prod
│   │   └── ingress-platform-api-prod
│   └── overlays/
│       ├── prod/
│       │   └── kustomization.yaml
│       ├── staging/
│       │   └── kustomization.yaml
│       └── dev/
│           └── kustomization.yaml
├── scripts/
│   ├── deploy.sh
│   ├── backup.sh
│   └── rotate-secrets.sh
├── charts/  # Raíz (si helm plugin)
└── Makefile
```

### Nombres de Archivos (git-friendly)
```bash
# Buenas prácticas:
- kebab-case: deployment-platform-api-prod.yaml ⭐
- snake_case: deployment_platform_api_prod.yaml (alternativa)
- Evitar: camelCase, espacios, inicio con número

# Ejemplos aceptables:
- nginx-ingress-prod.yaml
- platform-api-service.yaml
- postgres-configmap.yaml
- rotate-secrets.sh
- backup-db-2024-01-15.sql (con fecha si necesario para versionado)

# Ejemplos a evitar:
- deploymentPlatformApiProd.yaml (camelCase)
- Mi archivo.doc (espacios)
- 1-deployment.yaml (inicio con número - Git permite pero confuso)
```

---

## Nombres de Entorno (Variables)

### Variables de Entorno en Aplicaciones
```bash
# Estructura: {CONTEXTO}_{TIPO}_{APLICACION}_{DETALLE}
# Ejemplos:
- DATABASE_URL=postgres://user:pass@host:port/db
- REDIS_HOST=redis-prod-1
- REDIS_PORT=6379
- NODE_ENV=production
- LOG_LEVEL=info
- JAVA_OPTS=-Xmx1024m -Xms512m
- PYTHONPATH=/app:/app/libs
- AWS_REGION=us-east-1
- CLUSTER_NAME=prod-cluster

# Patrones por categoría:

# Conexión a servicios
- {SERVICE}_HOST
- {SERVICE}_PORT
- {SERVICE}_USER
- {SERVICE}_PASSWORD  # Evitar - usar secretos / vault
- {SERVICE}_URI
- {SERVICE}_CA_CERT  # Para mTLS

# Configuración de aplicación
- {APP}_ENV
- {APP}_LOG_LEVEL
- {APP}_LOG_FORMAT=json  # json|text
- {APP}_TIMEZONE=UTC
- {APP}_MAX_CONNECTIONS=20

# Recursos de Kubernetes
- KUBERNETES_SERVICE_HOST  # Inyectado automáticamente por K8s
- KUBERNETES_SERVICE_PORT  # Inyectado automáticamente por K8s
- NODE_NAME  # Inyectado automáticamente por K8s
- POD_NAME  # Inyectado automáticamente por K8s
- POD_NAMESPACE  # Inyectado automáticamente por K8s

# Feature flags
- FEATURE_X_ENABLED=true
- IS_NEW_UI=true
- USE_NEW_API=v2
```

---

## Referencias y Herramientas

### Herramientas de Validación
```bash
# Verificar naming conventions en manifests
# Usar kustomize label normalization
kubectl get all -A --show-labels

# Scripts de validación (ejemplos)
# check-naming.sh - valida que todos los recursos sigan kebab-case
# check-labels.sh - verifica labels obligatorios en todos los pods

# Pre-commit hook (husky + lint-staged)
# validate-naming.js - valida nombres en archivos staged

# CI/CD integration
# GitHub Action: check-naming-convention.yml
# Fails PR si naming no es consistente
```

### Validación Automática (Ejemplo de script)
```bash
#!/bin/bash
# validate-naming.sh - Verifica que recursos K8s sigan kebab-case

ERRORS=0

# Buscar recursos sin .yaml extension o con nombres extraños
for file in $(find . -name "*.yaml" -o -name "*.yml" | sort); do
    # Extraer el nombre del recurso (primer campo después de ---)
    resource_name=$(head -1 "$file" | grep -oP '(?<=name: ).+' || true)
    
    if [[ -n "$resource_name" ]]; then
        # Verificar kebab-case (solo minúsculas, números, guiones; sin espacios ni mayúsculas)
        if [[ "$resource_name" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]]; then
            : # OK - nombre válido
            :
        else
            echo "❌ NOMBRE INVÁLIDO: $file -> $resource_name"
            ERRORS=$((ERRORS + 1))
        fi
    fi
done

if [[ $ERRORS -gt 0 ]]; then
    echo "Found $ERRORS naming errors"
    exit 1
else
    echo "✓ All resource names follow kebab-case convention"
    exit 0
fi
```

---

## Buenas Prácticas Resumen

| Categoría | Recomendación | Evitar |
|-----------|--------------|--------|
| **Namespaces** | `entorno-equipo-area` | Nombres largos, camelCase, espacios |
| **Recursos** | `{app}-{entorno}-{rol}` | Números sin sentido, fechas |
| **Labels** | `env, app, team, tier` + custom según necesidad | Labels sin estándar, duplicados |
| **Selectores** | MatchLabels por entorno + app | Selectores demasiado amplios |
| **Archivos** | kebab-case.yaml | camelCase, espacios, inicio número |
| **Variables** | {CONTEXTO}_{TIPO}_{APLICACION} | Nombres ambiguos, abreviaturas sin documentar |
| **Secrets** | Prefijos `tls-`, `db-`, `ssh-` | Nombres genéricos sin categoría |
| **NetworkPolicy** | namespaceSelector + podSelector combinados | Selectores sin restricción |

---

## Glosario de Términos

| Termino | Definición |
|---------|------------|
| **Kebab-case** | `lower-case-words-separated-by-hyphens` |
| **Snake_case** | `lower_case_words_separated_by_underscores` |
| **SCREAMING_SNAKE_CASE** | `UPPER_CASE_WORDS_SEPARATED_BY_UNDERSCORES` |
| **UpperCamelCase** | `PascalCase` - `EachWordCapitalized` |
| **LowerCamelCase** | `firstWordLowercaseEachWordCapitalized` |
| **Label** | Key-value pair en recursos K8s para organización/filter |
| **Selector** | Operación de filtrado sobre labels (matchLabels, matchExpressions) |
| **Annotation** | Metadato no identificador en recursos K8s (tool-specific) |
| **Tier** | Capa de aplicación: api, db, cache, worker, infra |
| **Env** | Entorno: production, staging, dev |
| **Tier** | Capa arquitectónica dentro de la aplicación |