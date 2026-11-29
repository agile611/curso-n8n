---
doc_id: "policy-change-management"
title: "Política: Change Management (Proceso RFC, Aprobaciones, Ventanas)"
version: "2.0"
date: "2026-01-05"
owner: "platform-team"
domain: "governance"
classification: "internal"
tags: ["policy", "change-management", "rfc", "approvals", "governance"]
source_url: "https://confluence/wiki/spaces/OPS/pages/123472"
review_date: "2026-07-05"
doc_type: "policy"
product: "platform"
audience: "developer,platform,manager,oncall"
status: "current"
---

# Política: Change Management

## Propósito
Establecer un proceso controlado, auditable y seguro para todos los cambios en la infraestructura y aplicaciones de la plataforma, minimizando riesgo de incidentes y asegurando trazabilidad.

## Alcance
Aplica a **todos los cambios** en:
- Clusters Kubernetes (prod, staging, dev)
- Infraestructura Cloud (AWS/GCP/Azure) via Terraform
- Configuración de red, seguridad, DNS, certificados
- Bases de datos, caches, message queues
- Aplicaciones deployadas via ArgoCD/Helm
- Políticas de seguridad (NetworkPolicy, RBAC, PSP)

**Excluido:** Cambios en código de aplicación (feature branches, PRs) - cubierto por CI/CD pipeline estándar.

---

## Clasificación de Cambios

| Tipo | Definición | Ejemplos | Aprobación | Ventana |
|------|------------|----------|------------|---------|
| **Standard** | Bajo riesgo, repetible, pre-aprobado | Scale deployment, config map update, secret rotation (automatizada), restart pod | Pre-aprobado (automatizado) | Cualquier momento |
| **Normal** | Riesgo medio, requiere revisión | New deployment, resource quota change, new ingress, DB schema migration, new service | Tech Lead + Platform Lead | Ventana estándar |
| **Emergency** | Crítico, para resolver incidente P1/P2 | Hotfix security, rollback urgente, scale crítico, cert renewal expirado | On-call Lead + Platform Lead (post-facto 24h) | Inmediato |
| **Major** | Alto riesgo, impacto amplio | Cluster upgrade, CNI change, major DB migration, network redesign, region failover | Platform Lead + Architecture Review Board + Manager | Ventana planificada (fin de semana) |

---

## Proceso RFC (Request for Change)

### 1. Creación del RFC
**Template obligatorio (Jira/Confluence):**

```markdown
# RFC-XXXX: <Título descriptivo>

## Metadata
- **Tipo**: Standard | Normal | Emergency | Major
- **Solicitante**: <usuario@company.com>
- **Owner técnico**: <tech-lead@company.com>
- **Fecha creación**: YYYY-MM-DD
- **Fecha implementación objetivo**: YYYY-MM-DD HH:MM (UTC)
- **Entorno(s)**: production | staging | dev
- **Sistemas afectados**: <lista>

## Descripción del Cambio
### Qué se va a hacer
<Descripción técnica detallada>

### Por qué (Justificación)
<Business reason, incident prevention, feature enablement>

### Cómo (Plan técnico)
#### Pre-requisitos
- [ ] Dependencias completadas
- [ ] Testing en staging válido
- [ ] Rollback plan documentado y testeado

#### Pasos de implementación
1. Paso 1: <comando/acción> - Responsable: <nombre> - Validación: <check>
2. Paso 2: ...
3. Paso N: ...

#### Validación post-implementación
- [ ] Health checks pasan
- [ ] Métricas clave en rango normal
- [ ] Smoke tests exitosos
- [ ] Monitoreo 30 min sin alertas

#### Rollback Plan
1. Trigger: <condición>
2. Pasos: <comandos exactos>
3. Tiempo estimado rollback: <minutos>
4. Validación rollback: <checks>

## Análisis de Riesgo
| Riesgo | Probabilidad | Impacto | Mitigación |
|--------|--------------|---------|------------|
| Downtime servicio X | Media | Alto | Canary deployment, feature flag |
| Pérdida datos | Baja | Crítico | Backup previo, transacciones |
| Degradación performance | Media | Medio | Métricas baseline, alertas |

## Impacto
- **Usuarios afectados**: <número / % / "ninguno">
- **Downtime estimado**: <0 min / X min / "N/A - rolling">
- **Servicios impactados**: <lista>
- **Dependencias externas**: <lista>

## Comunicación
- **Stakeholders notificados**: <lista emails/Slack>
- **Canal de coordinación**: #platform-changes / #incident-XXXX
- **Post-implementation review**: Programada para YYYY-MM-DD

## Aprobaciones Requeridas
- [ ] Tech Lead: <nombre> - Fecha: _______
- [ ] Platform Lead: <nombre> - Fecha: _______
- [ ] Security (si aplica): <nombre> - Fecha: _______
- [ ] Architecture Review (Major): <nombre> - Fecha: _______
```

### 2. Revisión y Aprobación
- **Standard**: Auto-aprobado via pipeline (label `standard-change` en PR)
- **Normal**: Revisión en < 24h laborables por Tech Lead + Platform Lead
- **Emergency**: Aprobación verbal/Slack por On-call Lead + Platform Lead → Documentar en 24h
- **Major**: Architecture Review Board (quincenal) + aprobación escrita

### 3. Implementación
- **Ventanas estándar**: Martes-Jueves 10:00-16:00 UTC (evita lunes/viernes)
- **Ventana Major**: Sábado 02:00-06:00 UTC (coordinado con on-call)
- **Emergency**: Inmediato, coordinado en canal #incident-XXXX

### 4. Cierre y Post-Implementation Review (PIR)
- **Obligatorio** para Normal, Emergency, Major
- **Timeline**: Dentro de 5 días laborables
- **Template PIR:**
```markdown
# PIR para RFC-XXXX

## Resultado
- [ ] Exitoso / [ ] Parcial / [ ] Fallido / [ ] Rolled back

## Métricas
- Tiempo implementación: <X min>
- Downtime real: <X min>
- Incidentes durante/tras: <número>
- Alertas disparadas: <lista>

## Lecciones Aprendidas
- Qué funcionó bien:
- Qué mejorar:
- Acción de seguimiento (ticket):

## Firmas
- Implementador: _______
- Revisor PIR: _______
```

---

## Ventanas de Cambio

### Calendario Estándar (Producción)
| Día | Ventana | Tipo Permitido | Notas |
|-----|---------|----------------|-------|
| Lunes | **No changes** | Solo Emergency | Estabilización post-weekend |
| Martes | 10:00-16:00 UTC | Standard, Normal | Ventana principal |
| Miércoles | 10:00-16:00 UTC | Standard, Normal | Ventana principal |
| Jueves | 10:00-16:00 UTC | Standard, Normal | Ventana principal |
| Viernes | **No changes** | Solo Emergency | Riesgo fin de semana |
| Sábado | 02:00-06:00 UTC | Major (planificado) | Solo con aprobación ARB |
| Domingo | **No changes** | Solo Emergency | |

### Excepciones
- **Code freeze periods**: Nov 15 - Jan 15 (solo Emergency + critical security)
- **Black Friday / Cyber Monday**: No changes Nov 24 - Dec 2
- **End of quarter**: Última semana trimestre - solo Emergency

### Staging/Dev
- **Staging**: Cambios Standard/Normal cualquier día laborable 09:00-18:00 UTC
- **Dev**: Sin restricciones (pero seguir RFC process para trazabilidad)

---

## Automatización (Standard Changes)

Los siguientes cambios son **pre-aprobados** y se ejecutan via pipeline CI/CD sin RFC manual:

| Cambio | Pipeline | Validación Automática |
|--------|----------|----------------------|
| Scale deployment (replicas) | ArgoCD / kubectl | HPA metrics, resource quotas |
| Update ConfigMap (non-sensitive) | ArgoCD | Schema validation, diff preview |
| Rotate secrets (automatizado) | Vault/External Secrets | Rotation policy, app restart |
| Restart pod/deployment | kubectl/ArgoCD | Health checks, readiness |
| Update image tag (patch version) | ArgoCD | Image scan, smoke test |
| Add/remove label/annotation | kubectl | No spec change |

**Requisitos para Standard Change automatizado:**
1. PR con label `standard-change`
2. Pipeline pasa: lint, test, security scan, diff review
3. Auto-merge al pasar todo → ArgoCD sync
4. Notificación Slack #platform-changes

---

## Roles y Responsabilidades

| Rol | Responsabilidad |
|-----|-----------------|
| **Solicitante** | Crear RFC completo, coordinar implementación, PIR |
| **Tech Lead** | Revisión técnica, validar plan, aprobar Normal |
| **Platform Lead** | Aprobar Normal/Emergency/Major, coordinar ventanas, escalar |
| **On-call Lead** | Aprobar Emergency, coordinar implementación inmediata |
| **Architecture Review Board** | Revisar Major changes, impacto arquitectónico |
| **Security Team** | Revisar cambios de seguridad, NetworkPolicy, RBAC, secrets |
| **Implementador** | Ejecutar pasos, validar, comunicar estado, rollback si necesario |
| **PIR Reviewer** | Facilitar PIR, documentar lecciones, crear tickets seguimiento |

---

## Métricas y KPIs

| Métrica | Target | Medición |
|---------|--------|----------|
| **Change Success Rate** | > 95% | (Successful / Total) * 100 |
| **Emergency Change %** | < 10% | Emergency / Total changes |
| **Mean Time to Implement (Normal)** | < 4 horas | RFC approval → Implementation complete |
| **Rollback Rate** | < 5% | Rollbacks / Total implementations |
| **PIR Completion Rate** | 100% | PIRs completed / Required PIRs |
| **Lead Time (RFC → Deploy)** | < 3 días (Normal) | RFC created → Deployed |

---

## Cumplimiento y Auditoría

- **Registro obligatorio**: Todos los cambios en Jira/Confluence con RFC number
- **Auditoría trimestral**: Muestra aleatoria 10% RFCs → verificar completitud, aprobaciones, PIR
- **Incumplimiento**: 
  - 1ra vez: Warning + re-entrenamiento
  - 2da vez: Suspensión permisos deploy prod 30 días
  - 3ra vez: Escalación a management

---

## Referencias
- [ITIL Change Management](https://www.axelos.com/best-practice-solutions/itil/what-is-itil)
- [RFC Template Confluence](https://confluence/wiki/spaces/OPS/pages/123473)
- [Standard Changes Catalog](https://confluence/wiki/spaces/OPS/pages/123474)
- [Architecture Review Board Charter](https://confluence/wiki/spaces/ARCH/pages/123475)
- [Emergency Change Runbook](https://confluence/wiki/spaces/OPS/pages/123476)