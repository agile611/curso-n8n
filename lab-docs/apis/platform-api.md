---
doc_id: "api-platform-api"
title: "API Interna Platform (Resumen OpenAPI)"
version: "2.3"
date: "2026-01-10"
owner: "platform-team"
domain: "platform"
classification: "internal"
tags: ["api", "platform", "openapi", "rest"]
source_url: "https://confluence/wiki/spaces/ARCH/pages/200004"
review_date: "2026-07-10"
doc_type: "api"
product: "platform"
audience: "developer,platform"
status: "current"
---

# API Interna Platform - Resumen OpenAPI

## Información General
- **Base URL (Prod)**: `https://api.platform.company.com/v1`
- **Base URL (Staging)**: `https://api-staging.platform.company.com/v1`
- **Autenticación**: Bearer Token (OAuth2 / mTLS via Cilium Service Mesh)
- **Rate Limit**: 100 req/s por cliente (configurable por tier)
- **Formato**: JSON (request/response)
- **Versionado**: URL path `/v1/`, `/v2/` (backward compatible 12 meses)

## Autenticación y Autorización

### OAuth2 Client Credentials (Servicios)
```bash
# Obtener token
curl -X POST https://auth.platform.company.com/oauth2/token \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "grant_type=client_credentials&client_id=<client_id>&client_secret=<client_secret>&scope=platform:read platform:write"

# Usar token
curl -H "Authorization: Bearer <access_token>" https://api.platform.company.com/v1/users
```

### mTLS (Service Mesh - Cilium)
- Certificados SPIFFE rotados cada 24h
- No requiere header Authorization
- Identidad verificada via SPIFFE ID: `spiffe://cluster.local/ns/production/sa/platform-api`

### Scopes Disponibles
| Scope | Descripción |
|-------|-------------|
| `platform:read` | Lectura de recursos (GET, LIST) |
| `platform:write` | Escritura (POST, PUT, PATCH, DELETE) |
| `platform:admin` | Operaciones administrativas |
| `platform:metrics` | Acceso a `/metrics` endpoint |

---

## Endpoints Principales

### Usuarios (`/users`)

#### Listar Usuarios
```http
GET /v1/users
```
**Query Parameters:**
| Param | Tipo | Requerido | Descripción |
|-------|------|-----------|-------------|
| `page` | integer | No | Página (default: 1) |
| `limit` | integer | No | Items por página (default: 20, max: 100) |
| `search` | string | No | Búsqueda por email, nombre |
| `team` | string | No | Filtrar por team |
| `status` | string | No | `active`, `inactive`, `pending` |

**Response 200:**
```json
{
  "data": [
    {
      "id": "usr_abc123",
      "email": "user@company.com",
      "name": "Juan Pérez",
      "team": "platform",
      "role": "developer",
      "status": "active",
      "created_at": "2025-06-15T10:30:00Z",
      "last_login": "2026-01-10T08:15:00Z"
    }
  ],
  "pagination": {
    "page": 1,
    "limit": 20,
    "total": 150,
    "total_pages": 8
  }
}
```

#### Obtener Usuario
```http
GET /v1/users/{id}
```

#### Crear Usuario
```http
POST /v1/users
```
**Body:**
```json
{
  "email": "newuser@company.com",
  "name": "Nuevo Usuario",
  "team": "platform",
  "role": "developer"
}
```

#### Actualizar Usuario
```http
PATCH /v1/users/{id}
```

#### Eliminar Usuario (Soft Delete)
```http
DELETE /v1/users/{id}
```

---

### Equipos (`/teams`)

#### Listar Equipos
```http
GET /v1/teams
```

#### Obtener Equipo
```http
GET /v1/teams/{id}
```

#### Miembros de un Equipo
```http
GET /v1/teams/{id}/members
```

---

### Proyectos (`/projects`)

#### Listar Proyectos
```http
GET /v1/projects
```
**Query:** `status=active|archived`, `team=platform`

#### Obtener Proyecto
```http
GET /v1/projects/{id}
```

#### Crear Proyecto
```http
POST /v1/projects
```
**Body:**
```json
{
  "name": "platform-api-redesign",
  "description": "Rediseño de API platform v2",
  "team": "platform",
  "repository": "https://github.com/company/platform-api",
  "environment": "staging"
}
```

---

### Despliegues (`/deployments`)

#### Listar Despliegues
```http
GET /v1/deployments
```
**Query:** `project_id`, `environment`, `status=pending|running|success|failed`, `since=2026-01-01`

#### Obtener Despliegue
```http
GET /v1/deployments/{id}
```

#### Trigger Despliegue
```http
POST /v1/deployments
```
**Body:**
```json
{
  "project_id": "proj_xyz789",
  "environment": "staging",
  "version": "v2.3.1",
  "triggered_by": "user@company.com",
  "strategy": "rolling"
}
```

#### Logs de Despliegue
```http
GET /v1/deployments/{id}/logs
```
**Query:** `tail=100`, `follow=true`

#### Rollback
```http
POST /v1/deployments/{id}/rollback
```
**Body:**
```json
{
  "target_version": "v2.3.0"
}
```

---

### Configuración (`/config`)

#### Obtener Config (por entorno)
```http
GET /v1/config/{environment}
```

#### Actualizar Config
```http
PUT /v1/config/{environment}
```
**Body:**
```json
{
  "feature_flags": {
    "new_ui": true,
    "beta_api": false
  },
  "limits": {
    "max_concurrent_deployments": 5
  }
}
```

---

### Health & Metrics

#### Health Check
```http
GET /healthz
```
**Response 200:**
```json
{
  "status": "healthy",
  "version": "2.3.1",
  "uptime": "15d4h32m",
  "dependencies": {
    "database": "healthy",
    "redis": "healthy",
    "message_queue": "healthy"
  }
}
```

#### Readiness
```http
GET /readyz
```

#### Métricas Prometheus
```http
GET /metrics
```
Requiere scope `platform:metrics` o mTLS con SA autorizado.

---

## Códigos de Error Estándar

| Código | HTTP Status | Descripción |
|--------|-------------|-------------|
| `VALIDATION_ERROR` | 400 | Body/query params inválidos |
| `UNAUTHENTICATED` | 401 | Token faltante, expirado o inválido |
| `FORBIDDEN` | 403 | Sin permisos (scope insuficiente) |
| `NOT_FOUND` | 404 | Recurso no existe |
| `CONFLICT` | 409 | Conflicto (ej. email duplicado) |
| `RATE_LIMITED` | 429 | Rate limit excedido |
| `INTERNAL_ERROR` | 500 | Error interno del servidor |
| `SERVICE_UNAVAILABLE` | 503 | Dependencia caída (DB, cache) |

**Formato Error Response:**
```json
{
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "Invalid request body",
    "details": [
      {"field": "email", "message": "Invalid email format"}
    ],
    "request_id": "req_abc123xyz"
  }
}
```

---

## Paginación Estándar
Todos los endpoints LIST usan cursor-based pagination:
```json
{
  "data": [...],
  "pagination": {
    "next_cursor": "eyJpZCI6MTUwfQ==",
    "has_more": true,
    "limit": 20
  }
}
```
**Uso:** `?cursor=<next_cursor>&limit=20`

---

## Webhooks (Eventos)
Suscripción via API:
```http
POST /v1/webhooks
```
**Body:**
```json
{
  "url": "https://my-service.company.com/webhooks/platform",
  "events": ["user.created", "deployment.finished", "project.archived"],
  "secret": "webhook_secret_for_verification"
}
```

**Eventos Disponibles:**
- `user.created`, `user.updated`, `user.deleted`
- `team.created`, `team.updated`, `team.deleted`
- `project.created`, `project.updated`, `project.archived`
- `deployment.started`, `deployment.finished`, `deployment.failed`
- `config.changed`

---

## SDKs y Clientes
| Lenguaje | Paquete | Instalación |
|----------|---------|-------------|
| Go | `github.com/company/platform-sdk-go` | `go get github.com/company/platform-sdk-go@v2` |
| Python | `platform-sdk` | `pip install platform-sdk` |
| TypeScript | `@company/platform-sdk` | `npm install @company/platform-sdk` |
| Java | `com.company:platform-sdk` | Maven/Gradle |

---

## Referencias
- [OpenAPI Spec Completo](https://api.platform.company.com/openapi.json)
- [Postman Collection](https://api.platform.company.com/postman.json)
- [Changelog API](https://github.com/company/platform-api/blob/main/CHANGELOG.md)
- [Authentication Guide](https://confluence/wiki/spaces/ARCH/pages/200005)