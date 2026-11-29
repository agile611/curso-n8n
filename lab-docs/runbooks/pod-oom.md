---
doc_id: "runbook-k8s-pod-oom"
title: "Runbook: Pod OOMKilled en Kubernetes"
version: "2.1"
date: "2026-01-10"
owner: "platform-team"
domain: "kubernetes"
classification: "internal"
tags: ["oom", "memory", "troubleshooting", "runbook"]
source_url: "https://confluence/wiki/spaces/OPS/pages/123456"
review_date: "2026-07-10"
doc_type: "runbook"
product: "kubernetes"
audience: "oncall"
status: "current"
---

# Runbook: Pod OOMKilled en Kubernetes

## Descripción
Este runbook cubre el diagnóstico y resolución de pods terminados con estado `OOMKilled` (Out of Memory Killed) en clusters Kubernetes.

## Síntomas
- Pod en estado `Terminated` con `Reason: OOMKilled` y `Exit Code: 137`
- Mensaje en eventos: `Container killed due to memory limit`
- Reinicios frecuentes del pod (`Restart Count` incrementando)
- Métricas de memoria mostrando uso cercano al límite (`container_memory_usage_bytes` ≈ `container_spec_memory_limit_bytes`)

## Causas Comunes
1. **Memory limit demasiado bajo** para la carga de trabajo actual
2. **Memory leak** en la aplicación (no libera memoria)
3. **Configuración JVM/Node.js/Go** sin límites de heap adecuados
4. **Sidecars/init containers** consumiendo memoria no contabilizada
5. **Node pressure** - nodo bajo memoria, OOM killer del kernel

## Pasos de Diagnóstico

### Paso 1: Confirmar OOMKilled
```bash
kubectl get pod <pod-name> -n <namespace> -o jsonpath='{.status.containerStatuses[*].lastState.terminated.reason}'
# Debe devolver: OOMKilled

kubectl describe pod <pod-name> -n <namespace> | grep -A5 "Last State"
```

### Paso 2: Verificar límites de memoria configurados
```bash
kubectl get pod <pod-name> -n <namespace> -o jsonpath='{.spec.containers[*].resources.limits.memory}'
kubectl get pod <pod-name> -n <namespace> -o jsonpath='{.spec.containers[*].resources.requests.memory}'
```

### Paso 3: Analizar uso real de memoria (últimas 24h)
```bash
# Via Prometheus/Grafana
# Query: container_memory_usage_bytes{namespace="<namespace>", pod="<pod-name>"}
# Query: container_spec_memory_limit_bytes{namespace="<namespace>", pod="<pod-name>"}
```

### Paso 4: Revisar logs de la aplicación antes del crash
```bash
kubectl logs <pod-name> -n <namespace> --previous --tail=200
# Buscar: OutOfMemoryError, OOM, memory allocation failed, heap space
```

### Paso 5: Verificar configuración de runtime (ej. JVM, Node, Go)
```bash
# JVM - verificar -Xmx
kubectl exec <pod-name> -n <namespace> -- cat /proc/1/environ | tr '\0' '\n' | grep -i xmx

# Node.js - verificar --max-old-space-size
kubectl exec <pod-name> -n <namespace> -- cat /proc/1/environ | tr '\0' '\n' | grep -i node_options

# Go - verificar GOMEMLIMIT
kubectl exec <pod-name> -n <namespace> -- cat /proc/1/environ | tr '\0' '\n' | grep -i gomemlimit
```

## Resolución

### Opción A: Aumentar Memory Limit (solución inmediata)
```yaml
# En deployment/statefulset
resources:
  limits:
    memory: "2Gi"  # Aumentar desde valor actual (ej. 1Gi)
  requests:
    memory: "1Gi"  # Aumentar proporcionalmente
```
```bash
kubectl set resources deployment/<deployment-name> -n <namespace> --limits=memory=2Gi --requests=memory=1Gi
```

### Opción B: Configurar Heap/Runtime correctamente
```bash
# JVM: -Xmx debe ser ~75-80% del memory limit
# Ej: limit=2Gi → -Xmx=1536m
# Añadir a JAVA_OPTS: -XX:MaxRAMPercentage=75.0

# Node.js: --max-old-space-size en MB
# Ej: limit=2Gi → --max-old-space-size=1536

# Go: GOMEMLIMIT (Go 1.19+)
# Ej: limit=2Gi → GOMEMLIMIT=1536MiB
```

### Opción C: Corregir Memory Leak (solución definitiva)
1. Analizar heap dumps / perfiles de memoria
2. Identificar objetos no liberados (caches sin TTL, listeners no removidos, conexiones no cerradas)
3. Desplegar fix y validar en staging

### Opción D: Añadir/ajustar Liveness/Readiness Probes
```yaml
livenessProbe:
  httpGet:
    path: /health
    port: 8080
  initialDelaySeconds: 60
  periodSeconds: 30
  timeoutSeconds: 10
  failureThreshold: 3
```

## Validación Post-Fix
- [ ] Pod running sin reinicios por 30+ minutos
- [ ] Memoria usage < 80% del limit consistentemente
- [ ] No OOMKilled events en `kubectl get events -n <namespace>`
- [ ] Aplicación responde correctamente a health checks

## Escalado
Si el problema persiste tras Opción A y B:
1. Capturar heap dump / memory profile
2. Escalar a: `#platform-help` en Slack con:
   - Namespace, pod, deployment
   - Links a Grafana dashboard memoria
   - Logs previos al crash
   - Configuración actual de recursos

## Referencias
- [Kubernetes Memory Management](https://kubernetes.io/docs/concepts/configuration/manage-resources-containers/)
- [Debug OOMKilled](https://kubernetes.io/docs/tasks/debug/debug-application/debug-running-pod/)
- [JVM Container Support](https://docs.oracle.com/en/java/javase/11/tools/java.html#GUID-7744EF55-38A4-4D6B-A9C6-5E6A7BF8B8E4)