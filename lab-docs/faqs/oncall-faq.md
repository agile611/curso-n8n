---
doc_id: "faq-oncall-faq"
title: "FAQ: On-Call para Platform Engineering"
version: "1.3"
date: "2026-01-12"
owner: "platform-team"
domain: "operations"
classification: "internal"
tags: ["faq", "oncall", "platform", "troubleshooting"]
source_url: "https://confluence/wiki/spaces/OPS/pages/123460"
review_date: "2026-07-12"
doc_type: "faq"
product: "kubernetes"
audience: "oncall,developer"
status: "current"
---

# FAQ: On-Call para Platform Engineering

## Preguntas Frecuentes (Ordenadas por frecuencia)

### 1. ¿Cómo reinicio un pod que está en CrashLoopBackOff?

**Respuesta corta:** No reinicies directamente. Diagnostica primero.

**Respuesta detallada:**
1. Revisa logs: `kubectl logs <pod> --previous --tail=200`
2. Revisa eventos: `kubectl describe pod <pod>`
3. Si es CrashLoopBackOff: revisa OOMKilled, ConfigMap/Secret faltante, health checks incorrectos
4. Si confirmado error de aplicación → `kubectl rollout restart deployment/<dep>`
5. Si es OOMKilled → Ver runbook `runbook-k8s-pod-oom.md`

**No hagas:** `kubectl delete pod <pod>` a menos que sea emergencia y ya hayas diagnosticado.

### 2. ¿Qué hago si un nodo está en DiskPressure?

**Respuesta corta:** Limpiar logs y liberar espacio.

**Respuesta detallada:**
1. Verificar uso: `ssh nodo && df -h / && du -h /var/log/ /var/lib/containerd/ | sort -hr | head -10`
2. Truncar logs grandes: `find /var/log/containers -name "*.log" -size +100M -exec tail -1000 {} > {}.tmp \; && mv {}.tmp {} \;`
3. Limpiar imágenes no usadas: `crictl rmi --prune`
4. Verificar EmptyDir: `kubectl get pods -o wide | grep <node>`
5. Si >80% uso → escalar nodo o añadir disco

### 3. ¿Cómo soluciono OOMKilled en un pod?

**Respuesta corta:** Aumentar memory limit + verificar leaks.

**Respuesta detallada:**
1. Confirmar: `kubectl get pod <pod> -o jsonpath='{.status.containerStatuses[*].lastState.terminated.reason}'`
2. Ver logs anteriores: `kubectl logs <pod> --previous`
3. Opción A: Aumentar resources.limits en deployment
4. Opción B: Configurar JVM/Node/Go heap correcto
5. Opción C: Corregir memory leak en código
6. Validar: `kubectl get pod <pod> -o jsonpath='{.status.phase}'` → Running

### 4. ¿Qué hacer si un servicio deja de resolver DNS?

**Respuesta corta:** Verificar CoreDNS y NetworkPolicy.

**Respuesta detallada:**
1. Test DNS interno: `kubectl run -it --rm debug --image=busybox -- nslookup <svc>.<ns>.svc.cluster.local`
2. Test servicio externo: `nslookup <external-host>`
3. Verificar CoreDNS pods: `kubectl get pods -n kube-system -l k8s-app=kube-dns` / `k8s-app=coredns`
4. Revisar CoreDNS ConfigMap: `kubectl get configmap coredns -n kube-system -o yaml`
5. Revisar NetworkPolicy: ¿Bloquea DNS? (puerto 53 UDP/TCP)
6. Forzar reload: `kubectl rollout restart deployment/coredns -n kube-system`

### 5. ¿Cómo verifico que una NetworkPolicy funciona correctamente?

**Respuesta corta:** Test de conectividad antes/después.

**Respuesta detallada:**
1. Crear NP temporal `deny-all`: `kubectl apply -f <(echo "apiVersion: networking.k8s.io/v1; kind: NetworkPolicy; metadata: {name: test-deny-all; namespace: default}; spec: {podSelector: {}; policyTypes: [Ingress]}")`
2. Verificar que el tráfico se bloquea (debería fallar)
3. Limpiar: `kubectl delete np test-deny-all -n default`
4. Crear NP allowlist: Aplicar NP reales
5. Test: `kubectl exec <pod-origen> -- curl <pod-destino>:<puerto>`
6. Verificar logs CNI si dudas: `kubectl logs -n kube-system -l k8s-app=cilium`

### 6. ¿Qué hacer si un deployment falla su rollout?

**Respuesta corta:** Verificar eventos y rollback si necesario.

**Respuesta detallada:**
1. Ver rollout: `kubectl rollout status deployment/<dep> -n <ns>`
2. Ver eventos: `kubectl rollout history deployment/<dep> -n <ns>` y `kubectl describe deployment <dep> -n <ns> | grep -A5 Events`
3. Causas comunes:
   - ImagePullBackOff → credenciales registry, tag incorrecto
   - CrashLoopBackOff → ver runbooks
   - Insufficient resources → aumentar limits o nodes
   - PreHook failure → revisar init containers
4. Rollback si necesario: `kubectl rollout undo deployment/<dep> -n <ns>`
5. Si fallo persistente → escalar a `#platform-help` con: deployment, historia, intentos

### 7. ¿Cómo accedo a los logs de un contenedor anterior a un reinicio?

**Respuesta corta:** `--previous` flag.

**Respuesta detallada:**
```bash
# Ver logs del intento anterior (útil para OOMKilled, crashes)
kubectl logs <pod> -n <ns> --previous --tail=200

# Ver múltiples intentos anteriores
kubectl logs <pod> -n <ns> --previous --tail=200  # Solo último
# Para historial completo necesitarías logging externo (Fluent Bit + Loki)

# Si el pod ya no existe, los logs se pierden a menos que tengas:
# - Fluent Bit configurado con retention
# - Loki con retention policy
# - CloudWatch / GCP Logging / Azure Monitor integrados
```

### 8. ¿Qué significan estos eventos de Kubernetes?

**Eventos comunes y su significado:**

| Evento | Significado | Acción |
|--------|-------------|--------|
| `Scheduled` | Pod scheduled exitosamente | Ninguna |
| `Pulling` | Image pull en progreso | Espere, verificar credenciales |
| `Terminating` | Pod siendo eliminado | Espere |
| `ContainerCreating` | Container se está creando | Espere |
| `CrashLoopBackOff` | Contenedor falla y se reinicia | Diagnosticar |
| `OOMKilled` | Memory limit alcanzado | Aumentar recursos |
| `Ready` | Pod listo para recibir tráfico | Ninguna |
| `SchedulingFailed` | No hay nodo disponible | Escalar cluster o revisar nodeSelector |
| `Evicted` | Node evicted por Disk/Memory pressure | Diagnosticar nodo, liberar espacio |

### 9. ¿Cómo escalo recursos de un deployment de emergencia?

**Respuesta corta:** `kubectl set resources` + monitorizar.

**Respuesta detallada:**
```bash
# Aumentar CPU y Memory límites
kubectl set resources deployment/<dep> -n <ns> \
  --limits=memory=2Gi,cpu="2" \
  --requests=memory=1Gi,cpu="500m"

# Verificar efecto
kubectl get pod <pod> -n <ns> -o jsonpath='{.status.containerStatuses[0].ready}'

# Si usas K8s autoscaler, también puede escalar nodes
# O manual: kubectl patch node <node> -p '{"metadata":{"annotations":{"cluster-autoscaler.kubernetes.io/scale-down-disabled":"true"}}}'
```

### 10. ¿A quién contacto en emergencia (P1)?

**Respuesta:**
- **On-call lead**: `#platform-lead` en Slack (turno actual)
- **DB emergencies**: `#platform-db` (PostgreSQL/MySQL/Mongo)
- **Network emergencies**: `#platform-networking`
- **Security incidents**: `#security-incidents` + `#platform-lead`
- **Fuera de horario**: Seguir runbook `emergency-escalation.md`

## Protocolo de Escalado P1

```mermaid
flowchart TD
    A[P1 Incident Reported] --> B{Severity}
    B -->|Critical (down prod)| C[On-call Lead en 15min]
    B -->|High (degraded)| D[On-call + relevant channel]
    B -->|Medium (workaround)| E[Next business day]
    B -->|Low (cosmetic)| F[Ticket tracking]

    C --> F[Diagnostic within 30min]
    F --> G{Root Cause}
    G -->|Known issue| H[Apply fix, monitor 30min]
    G -->|Unknown| I[Escalate to team lead + vendor]
    I --> J[Post-mortem within 48h]

    style Critical fill:#ff4444,color:#fff
    style High fill:#ff8800,color:#fff
```

## Referencias
- [On-Call Runbook Base](https://confluence/wiki/spaces/OPS/pages/123461)
- [Escalation Policy](https://confluence/wiki/spaces/OPS/pages/123462)
- [Slack Channels](https://confluence/wiki/spaces/OPS/pages/123463)