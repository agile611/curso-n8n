---
doc_id: "runbook-k8s-crashloop-backoff"
title: "Runbook: CrashLoopBackOff en Kubernetes"
version: "1.5"
date: "2026-01-20"
owner: "platform-team"
domain: "kubernetes"
classification: "internal"
tags: ["crashloop", "backoff", "troubleshooting", "runbook"]
source_url: "https://confluence/wiki/spaces/OPS/pages/123458"
review_date: "2026-07-20"
doc_type: "runbook"
product: "kubernetes"
audience: "oncall"
status: "current"
---

# Runbook: CrashLoopBackOff en Kubernetes

## Descripción
Diagnóstico y resolución de pods en estado `CrashLoopBackOff` - el contenedor falla repetidamente y Kubernetes aplica backoff exponencial entre reinicios.

## Síntomas
- Pod status: `CrashLoopBackOff`
- `Restart Count` incrementando rápidamente
- `kubectl describe pod` muestra `Back-off restarting failed container`
- Eventos: `BackOff` con mensaje `Back-off <duration> restarting failed container`

## Causas Comunes
1. **Error de aplicación** - Excepción no manejada, config inválida, dependencia no disponible
2. **Health checks fallando** - Liveness/Readiness probe incorrectos
3. **Recursos insuficientes** - OOMKilled (ver runbook pod-oom), CPU throttling
4. **Configuración inválida** - Variables de entorno, ConfigMaps, Secrets faltantes
5. **Dependencias externas** - DB, cache, API no accesibles
6. **Permisos/RBAC** - ServiceAccount sin permisos para recursos necesarios
7. **Imagen corrupta / tag incorrecto** - ImagePullBackOff previo

## Pasos de Diagnóstico

### Paso 1: Ver logs del contenedor fallido
```bash
# Logs del intento actual
kubectl logs <pod-name> -n <namespace> -c <container-name> --tail=100

# Logs del intento anterior (crítico para ver error real)
kubectl logs <pod-name> -n <namespace> -c <container-name> --previous --tail=200
```

### Paso 2: Ver eventos del pod
```bash
kubectl describe pod <pod-name> -n <namespace>
# Buscar sección Events: - Reason: BackOff, Killing, Created, Started, Failed
```

### Paso 3: Verificar configuración del contenedor
```bash
# Variables de entorno
kubectl get pod <pod-name> -n <namespace> -o jsonpath='{.spec.containers[?(@.name=="<container>")].env[*].name}'

# ConfigMaps/Secrets montados
kubectl get pod <pod-name> -n <namespace> -o jsonpath='{.spec.volumes[*].name}'

# Health checks
kubectl get pod <pod-name> -n <namespace> -o jsonpath='{.spec.containers[?(@.name=="<container>")].livenessProbe}'
kubectl get pod <pod-name> -n <namespace> -o jsonpath='{.spec.containers[?(@.name=="<container>")].readinessProbe}'
```

### Paso 4: Probar conectividad a dependencias
```bash
# Desde un pod temporal en mismo namespace
kubectl run -it --rm debug --image=curlimages/curl:latest -n <namespace> -- \
  curl -v http://<dependency-service>:<port>/health

# Test DNS
kubectl run -it --rm debug --image=busybox:latest -n <namespace> -- \
  nslookup <service-name>
```

### Paso 5: Verificar permisos RBAC
```bash
# Ver ServiceAccount del pod
SA=$(kubectl get pod <pod-name> -n <namespace> -o jsonpath='{.spec.serviceAccountName}')

# Ver roles vinculados
kubectl get rolebinding,clusterrolebinding -n <namespace> -o wide | grep $SA
```

## Resolución

### Opción A: Corregir error de aplicación (más común)
```bash
# 1. Identificar error en logs (--previous)
# 2. Fix: config, código, migración DB, etc.
# 3. Re-desplegar
kubectl rollout restart deployment/<deployment-name> -n <namespace>
```

### Opción B: Corregir Health Checks
```yaml
# Problema: Liveness probe muy agresivo mata contenedor sano
livenessProbe:
  httpGet:
    path: /health/live
    port: 8080
  initialDelaySeconds: 60    # Aumentar: tiempo de arranque real
  periodSeconds: 30
  timeoutSeconds: 10
  failureThreshold: 3        # 3 fallos = 90s antes de matar

readinessProbe:
  httpGet:
    path: /health/ready
    port: 8080
  initialDelaySeconds: 10
  periodSeconds: 10
  timeoutSeconds: 5
  failureThreshold: 3
```

### Opción C: Corregir variables de entorno / ConfigMaps / Secrets
```bash
# Verificar que existen
kubectl get configmap <name> -n <namespace>
kubectl get secret <name> -n <namespace>

# Verificar valores en pod
kubectl exec <pod-name> -n <namespace> -c <container> -- env | grep <VAR_NAME>

# Corregir y reiniciar
kubectl rollout restart deployment/<name> -n <namespace>
```

### Opción D: Aumentar recursos si OOMKilled
```bash
# Ver runbook: pod-oom.md
kubectl set resources deployment/<name> -n <namespace> --limits=memory=2Gi --requests=memory=1Gi
```

### Opción E: Corregir imagen / tag
```bash
# Verificar imagen existe y es accesible
docker pull <registry>/<image>:<tag>  # Desde nodo o local con credenciales

# Corregir deployment
kubectl set image deployment/<name> <container>=<registry>/<image>:<correct-tag> -n <namespace>
```

## Validación Post-Fix
- [ ] Pod status: `Running` (no `CrashLoopBackOff`)
- [ ] `Restart Count` estable (no incrementa)
- [ ] Logs muestran arranque exitoso
- [ ] Health checks pasan: `kubectl get pods -n <namespace>` → READY 1/1
- [ ] Aplicación funcional (test endpoint real)

## Escalado
Si no resuelto en 20 min:
1. Capturar: logs (--previous), describe pod, configmaps/secrets relacionados
2. Escalar a `#platform-help` con: namespace, deployment, error exacto, acciones tomadas
3. Considerar rollback: `kubectl rollout undo deployment/<name> -n <namespace>`

## Referencias
- [Debug CrashLoopBackOff](https://kubernetes.io/docs/tasks/debug/debug-application/debug-running-pod/#crashloopbackoff)
- [Configure Liveness/Readiness Probes](https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/)