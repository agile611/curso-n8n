---
doc_id: "api-monitoring-api"
title: "Prometheus/Grafana API (Métricas, Alertas, Dashboards)"
version: "1.5"
date: "2026-01-12"
owner: "platform-team"
domain: "observability"
classification: "internal"
tags: ["api", "prometheus", "grafana", "metrics", "alerts"]
source_url: "https://confluence/wiki/spaces/OPS/pages/123471"
review_date: "2026-07-12"
doc_type: "api"
product: "monitoring"
audience: "developer,oncall,platform"
status: "current"
---

# Prometheus/Grafana API

## Prometheus API

### Base URLs
- **Prod**: `https://prometheus.platform.company.com/api/v1`
- **Staging**: `https://prometheus-staging.platform.company.com/api/v1`
- **Direct (interno)**: `http://prometheus.monitoring.svc.cluster.local:9090/api/v1`

### Autenticación
- **Bearer Token**: Service Account token con role `prometheus:query`
- **mTLS**: Automático via Cilium Service Mesh (recomendado para servicios internos)
- **Basic Auth**: Solo para acceso humano via proxy (nginx + htpasswd)

### Endpoints Principales

#### Query Instantáneo (Instant Query)
```http
GET /api/v1/query
```
**Params:**
| Param | Tipo | Requerido | Descripción |
|-------|------|-----------|-------------|
| `query` | string | Sí | PromQL query |
| `time` | float | No | Timestamp (Unix epoch), default: now |
| `timeout` | string | No | Timeout (ej: `30s`), default: `2m` |

**Ejemplo:**
```bash
curl -G "https://prometheus.platform.company.com/api/v1/query" \
  --data-urlencode 'query=sum(rate(http_requests_total[5m])) by (service)' \
  -H "Authorization: Bearer $PROM_TOKEN"
```

**Response:**
```json
{
  "status": "success",
  "data": {
    "resultType": "vector",
    "result": [
      {
        "metric": {"service": "platform-api", "__name__": "http_requests_total"},
        "value": [1704892800.123, "1250.5"]
      },
      {
        "metric": {"service": "nginx-ingress", "__name__": "http_requests_total"},
        "value": [1704892800.123, "8900.2"]
      }
    ]
  }
}
```

#### Query en Rango (Range Query)
```http
GET /api/v1/query_range
```
**Params:**
| Param | Tipo | Requerido | Descripción |
|-------|------|-----------|-------------|
| `query` | string | Sí | PromQL query |
| `start` | float | Sí | Start timestamp (Unix epoch) |
| `end` | float | Sí | End timestamp (Unix epoch) |
| `step` | float/string | Sí | Step interval (ej: `60s`, `1m`, `1h`) |
| `timeout` | string | No | Timeout |

**Ejemplo:**
```bash
curl -G "https://prometheus.platform.company.com/api/v1/query_range" \
  --data-urlencode 'query=histogram_quantile(0.95, rate(http_request_duration_seconds_bucket[5m]))' \
  --data-urlencode 'start=1704889200' \
  --data-urlencode 'end=1704892800' \
  --data-urlencode 'step=60' \
  -H "Authorization: Bearer $PROM_TOKEN"
```

#### Metadata de Métricas
```http
GET /api/v1/metadata
```
**Params:** `metric` (opcional), `limit` (opcional)

#### Series (Label Values)
```http
GET /api/v1/series
```
**Params:** `match[]` (repetible), `start`, `end`

```bash
# Obtener todos los valores de label 'service' para métrica http_requests_total
curl -G "https://prometheus.platform.company.com/api/v1/series" \
  --data-urlencode 'match[]=http_requests_total' \
  -H "Authorization: Bearer $PROM_TOKEN"
```

#### Label Values (valores únicos de un label)
```http
GET /api/v1/label/<label_name>/values
```

#### Targets (Estado de Scraping)
```http
GET /api/v1/targets
```
**Params:** `state=active|dropped|any`

#### Rules (Alerting/Recording Rules)
```http
GET /api/v1/rules
```

#### Alerts (Alertas Activas)
```http
GET /api/v1/alerts
```

#### Snapshot (Backup TSDB)
```http
POST /api/v1/admin/tsdb/snapshot
```
Requiere flag `--web.enable-admin-api` en Prometheus.

#### Delete Series (Admin)
```http
POST /api/v1/admin/tsdb/delete_series
```
**Body:** `match[]=metric_name{label="value"}`

---

## Grafana API

### Base URLs
- **Prod**: `https://grafana.platform.company.com/api`
- **Staging**: `https://grafana-staging.platform.company.com/api`
- **Direct (interno)**: `http://grafana.monitoring.svc.cluster.local:3000/api`

### Autenticación
- **API Key**: `Authorization: Bearer <api_key>` (Service Account token)
- **Basic Auth**: `Authorization: Basic <base64(user:pass)>`
- **Session Cookie**: Para acceso via browser

### Service Account + API Key (Recomendado para automatización)
```bash
# 1. Crear Service Account en Grafana UI: Administration > Service Accounts
# 2. Añadir rol: Viewer / Editor / Admin
# 3. Crear API Key para el Service Account
# 4. Usar:
curl -H "Authorization: Bearer <api_key>" https://grafana.platform.company.com/api/dashboards/uid/xxx
```

### Endpoints Principales

#### Dashboards

##### Buscar Dashboards
```http
GET /api/search
```
**Params:** `query`, `tag`, `type=dash-db`, `folderIds`, `starred`, `limit`

##### Obtener Dashboard por UID
```http
GET /api/dashboards/uid/<uid>
```

##### Crear/Actualizar Dashboard
```http
POST /api/dashboards/db
```
**Body:**
```json
{
  "dashboard": {
    "title": "Platform API Latency",
    "uid": "platform-api-latency",
    "tags": ["platform", "api", "latency"],
    "timezone": "utc",
    "panels": [...],
    "templating": {"list": []},
    "time": {"from": "now-6h", "to": "now"},
    "refresh": "30s"
  },
  "folderId": 0,
  "overwrite": true,
  "message": "Updated via API"
}
```

##### Eliminar Dashboard
```http
DELETE /api/dashboards/uid/<uid>
```

#### Data Sources

##### Listar Data Sources
```http
GET /api/datasources
```

##### Obtener Data Source
```http
GET /api/datasources/uid/<uid>
```

##### Crear Data Source (Prometheus)
```http
POST /api/datasources
```
**Body:**
```json
{
  "name": "Prometheus-Prod",
  "type": "prometheus",
  "url": "http://prometheus.monitoring.svc.cluster.local:9090",
  "access": "proxy",
  "isDefault": true,
  "jsonData": {
    "timeInterval": "30s",
    "queryTimeout": "60s",
    "httpMethod": "POST"
  }
}
```

#### Alertas (Grafana Alerting - Unified Alerting)

##### Listar Reglas de Alerta
```http
GET /api/v1/provisioning/alert-rules
```
**Params:** `folderUID`, `ruleGroup`

##### Crear Regla de Alerta
```http
POST /api/v1/provisioning/alert-rules
```
**Body:**
```json
{
  "title": "High API Latency",
  "condition": "B",
  "data": [
    {
      "refId": "A",
      "relativeTimeRange": {"from": 300, "to": 0},
      "datasourceUid": "prometheus-uid",
      "model": {
        "expr": "histogram_quantile(0.95, rate(http_request_duration_seconds_bucket[5m])) > 2",
        "interval": "30s",
        "legendFormat": "{{service}}"
      }
    },
    {
      "refId": "B",
      "relativeTimeRange": {"from": 300, "to": 0},
      "datasourceUid": "__expr__",
      "model": {
        "type": "threshold",
        "conditions": [{"evaluator": {"params": [2], "type": "gt"}, "operator": {"type": "and"}, "query": {"params": ["A"]}}],
        "type": "threshold"
      }
    }
  ],
  "folderUID": "platform-alerts",
  "interval": "30s",
  "noDataState": "NoData",
  "execErrState": "Error"
}
```

##### Contact Points (Notificaciones)
```http
GET /api/v1/provisioning/contact-points
POST /api/v1/provisioning/contact-points
```
**Body (Slack):**
```json
{
  "name": "slack-platform-alerts",
  "type": "slack",
  "settings": {
    "url": "https://hooks.slack.com/services/XXX/YYY/ZZZ",
    "channel": "#platform-alerts",
    "title": "{{ .CommonLabels.alertname }}",
    "text": "{{ range .Alerts }}*Alert:* {{ .Labels.alertname }}\n*Service:* {{ .Labels.service }}\n*Value:* {{ .Value }}\n{{ end }}"
  }
}
```

##### Notification Policies (Ruteo)
```http
GET /api/v1/provisioning/policies
POST /api/v1/provisioning/policies
```

#### Folders (Organización)

##### Listar Folders
```http
GET /api/folders
```

##### Crear Folder
```http
POST /api/folders
```
**Body:** `{"title": "Platform", "uid": "platform"}`

#### Annotations

##### Crear Annotation
```http
POST /api/annotations
```
**Body:**
```json
{
  "time": 1704892800000,
  "timeEnd": 1704896400000,
  "tags": ["deployment", "platform-api"],
  "text": "Deployed platform-api v2.3.1 to production"
}
```

#### Health
```http
GET /api/health
```

---

## Queries PromQL Comunes (Cheatsheet)

### Request Rate & Latency
```promql
# Request rate por servicio
sum(rate(http_requests_total[5m])) by (service)

# Latencia p95 por servicio
histogram_quantile(0.95, sum(rate(http_request_duration_seconds_bucket[5m])) by (le, service))

# Error rate (5xx)
sum(rate(http_requests_total{status=~"5.."}[5m])) by (service) / sum(rate(http_requests_total[5m])) by (service)
```

### Kubernetes (kube-state-metrics)
```promql
# Pods running por deployment
sum(kube_pod_status_phase{phase="Running"}) by (namespace, deployment)

# Pod restarts
increase(kube_pod_container_status_restarts_total[1h])

# CPU/Memory usage vs requests
sum(container_cpu_usage_seconds_total{container!=""}[5m]) by (pod, namespace) / sum(kube_pod_container_resource_requests{resource="cpu"}) by (pod, namespace)

# Memory usage %
(container_memory_working_set_bytes / container_spec_memory_limit_bytes) * 100
```

### Node Exporter
```promql
# CPU usage %
100 - (avg by (instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)

# Memory usage %
(1 - (node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)) * 100

# Disk usage %
(1 - (node_filesystem_avail_bytes / node_filesystem_size_bytes)) * 100

# Network I/O
rate(node_network_receive_bytes_total[5m])
rate(node_network_transmit_bytes_total[5m])
```

### Alertas Recomendadas
```promql
# High latency
histogram_quantile(0.95, rate(http_request_duration_seconds_bucket[5m])) > 2

# High error rate
sum(rate(http_requests_total{status=~"5.."}[5m])) by (service) / sum(rate(http_requests_total[5m])) by (service) > 0.05

# Pod crashlooping
increase(kube_pod_container_status_restarts_total[15m]) > 3

# Node not ready
kube_node_status_condition{condition="Ready",status="true"} == 0

# Disk pressure
(node_filesystem_avail_bytes / node_filesystem_size_bytes) < 0.15

# High memory usage
(container_memory_working_set_bytes / container_spec_memory_limit_bytes) > 0.85
```

---

## Integración con n8n/Dify

### n8n - Prometheus Node
```json
{
  "name": "Prometheus Query",
  "type": "n8n-nodes-base.httpRequest",
  "parameters": {
    "url": "https://prometheus.platform.company.com/api/v1/query",
    "method": "GET",
    "queryParameters": [
      {"name": "query", "value": "={{ $json.promql }}"}
    ],
    "authentication": "headerAuth",
    "headerParameters": [
      {"name": "Authorization", "value": "Bearer {{ $credentials.prometheusToken }}"}
    ]
  }
}
```

### Dify - Tool Prometheus
```python
# En Dify Workflow → Code node → Custom tool
import requests

def query_prometheus(promql: str, token: str):
    url = "https://prometheus.platform.company.com/api/v1/query"
    headers = {"Authorization": f"Bearer {token}"}
    params = {"query": promql}
    resp = requests.get(url, headers=headers, params=params, timeout=10)
    return resp.json()
```

---

## Referencias
- [Prometheus HTTP API](https://prometheus.io/docs/prometheus/latest/querying/api/)
- [Grafana HTTP API](https://grafana.com/docs/grafana/latest/developers/http_api/)
- [PromQL Documentation](https://prometheus.io/docs/prometheus/latest/querying/basics/)
- [Grafana Unified Alerting](https://grafana.com/docs/grafana/latest/alerting/unified-alerting/)
- [Kubernetes Metrics Best Practices](https://github.com/kubernetes/kubernetes/blob/master/docs/concepts/cluster-administration/system-metrics.md)