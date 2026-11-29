---
doc_id: "runbook-k8s-disk-pressure"
title: "Runbook: Node Disk Pressure en Kubernetes"
version: "1.3"
date: "2026-01-15"
owner: "platform-team"
domain: "kubernetes"
classification: "internal"
tags: ["disk", "pressure", "eviction", "troubleshooting", "runbook"]
source_url: "https://confluence/wiki/spaces/OPS/pages/123457"
review_date: "2026-07-15"
doc_type: "runbook"
product: "kubernetes"
audience: "oncall"
status: "current"
---

# Runbook: Node Disk Pressure en Kubernetes

## Descripción
Procedimiento para diagnosticar y resolver condiciones de **Disk Pressure** en nodos Kubernetes, que pueden causar evicción de pods y degradación del servicio.

## Síntomas
- Nodo con taint `node.kubernetes.io/disk-pressure:NoSchedule`
- Pods evictados con razón `NodeDiskPressure`
- Eventos: `DiskPressure` en `kubectl describe node <node-name>`
- Métricas: `node_filesystem_usage` > 85% o `node_filesystem_available` < threshold

## Causas Comunes
1. **Logs de contenedores** no rotados (stdout/stderr creciendo indefinidamente)
2. **Imágenes Docker** no utilizadas acumuladas (`docker image prune` no ejecutado)
3. **EmptyDir volumes** llenos por aplicaciones escribiendo datos temporales
4. **Containerd/CRI-O logs** en `/var/log/containers/` o `/var/log/pods/`
5. **Kubelet logs** excesivos (verbosity alto)
6. **HostPath volumes** escritos por pods privilegiados

## Pasos de Diagnóstico

### Paso 1: Identificar nodos afectados
```bash
kubectl get nodes -o custom-columns=NAME:.metadata.name,TAINTS:.spec.taints[*].key,DISK-PRESSURE:.status.conditions[?(@.type=="DiskPressure")].status
```

### Paso 2: Verificar uso de disco en nodo
```bash
# SSH al nodo afectado
ssh nodo-afectado

# Uso general
df -h /

# Uso por filesystem relevante
df -h /var/lib/kubelet /var/lib/containerd /var/log

# Top 10 directorios más grandes en /var/lib/kubelet
du -h /var/lib/kubelet | sort -hr | head -20
```

### Paso 3: Identificar pods consumiendo más disco
```bash
# En el nodo
crictl ps --quiet | xargs -I{} crictl inspect {} | jq -r '.info.labels["io.kubernetes.pod.name"] + " " + .info.labels["io.kubernetes.pod.namespace"] + " " + (.info.logPath // "no-log")' | sort | uniq -c | sort -nr | head -20

# O via kubectl (aprox)
kubectl get pods --all-namespaces -o wide --field-selector spec.nodeName=<node-name>
```

### Paso 4: Verificar imágenes no usadas
```bash
crictl images | awk 'NR>1 {print $3}' | xargs -I{} crictl rmi {} 2>/dev/null | wc -l
# O más seguro:
crictl images --digests | grep -v "latest\|<none>" | awk '{print $3}' | sort -u
```

## Resolución

### Opción A: Limpiar logs de contenedores (más común)
```bash
# Truncar logs grandes (>100MB) - mantiene últimos 1000 líneas
find /var/log/containers -name "*.log" -size +100M -exec sh -c 'tail -1000 "$1" > "$1.tmp" && mv "$1.tmp" "$1"' _ {} \;

# Configurar log rotation en kubelet (persistente)
cat > /etc/logrotate.d/kubernetes << 'EOF'
/var/log/containers/*.log {
    daily
    rotate 5
    compress
    delaycompress
    missingok
    notifempty
    size 50M
    create 0644 root root
}
EOF
```

### Opción B: Limpiar imágenes no usadas
```bash
# Imágenes sin pods referenciándolas
crictl rmi --prune

# O más agresivo (cuidado en prod)
crictl rmi $(crictl images -q | grep -v "$(crictl ps -q | xargs -I{} crictl inspect {} | jq -r '.image.id' | sort -u)")
```

### Opción C: Limpiar EmptyDir / volumes temporales
```bash
# Identificar pods con EmptyDir grandes
for pod in $(crictl pods -q); do
    crictl inspectp $pod | jq -r '.info.labels["io.kubernetes.pod.name"] + " " + .info.labels["io.kubernetes.pod.namespace"]'
done

# Si es seguro, reiniciar pods problemáticos (libera EmptyDir)
kubectl delete pod <pod-name> -n <namespace>  # Se recrea si tiene controller
```

### Opción D: Aumentar disco del nodo (cloud providers)
```bash
# AWS EBS - modificar volumen en consola → luego expandir FS
sudo growpart /dev/nvme0n1 1
sudo resize2fs /dev/nvme0n1p1

# GCP Persistent Disk - similar
# Azure Disk - similar
```

## Validación Post-Fix
- [ ] `kubectl describe node <node>` muestra `DiskPressure: False`
- [ ] Taint `disk-pressure` removido del nodo
- [ ] No pods evictados en últimos 15 min
- [ ] Uso disco < 70% en todos los filesystems críticos

## Prevención
1. **Configurar log rotation** en todos los nodos (kubelet, container runtime)
2. **Image GC policy** en kubelet: `--image-gc-high-threshold=80 --image-gc-low-threshold=70`
3. **Monitoring alertas**: `node_filesystem_usage > 75%` por 10 min
4. **Límite EmptyDir**: Usar `emptyDir: {sizeLimit: 500Mi}` en pods críticos

## Escalado
Si no se resuelve en 30 min:
1. Drenar nodo: `kubectl drain <node> --ignore-daemonsets --delete-emptydir-data`
2. Escalar a `#platform-help` con: nodo, uso disco, top consumidores, acciones tomadas

## Referencias
- [Kubernetes Node Pressure Eviction](https://kubernetes.io/docs/concepts/scheduling-eviction/node-pressure-eviction/)
- [Configure Out of Resource Handling](https://kubernetes.io/docs/concepts/scheduling-eviction/node-pressure-eviction/#configuring-out-of-resource-handling)
- [Containerd Garbage Collection](https://github.com/containerd/containerd/blob/main/docs/garbage-collection.md)