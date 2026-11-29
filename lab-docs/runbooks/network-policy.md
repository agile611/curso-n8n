---
doc_id: "runbook-k8s-network-policy"
title: "Runbook: NetworkPolicy Debugging en Kubernetes"
version: "1.2"
date: "2026-01-25"
owner: "platform-team"
domain: "kubernetes"
classification: "internal"
tags: ["networkpolicy", "networking", "troubleshooting", "cni", "runbook"]
source_url: "https://confluence/wiki/spaces/OPS/pages/123459"
review_date: "2026-07-25"
doc_type: "runbook"
product: "kubernetes"
audience: "oncall"
status: "current"
---

# Runbook: NetworkPolicy Debugging en Kubernetes

## Descripción
Procedimiento para diagnosticar problemas de conectividad causados por **NetworkPolicies** de Kubernetes - pods que no pueden comunicarse entre sí o con servicios externos.

## Síntomas
- Timeouts de conexión entre pods/servicios
- `Connection refused` o `No route to host`
- DNS resuelve pero TCP no conecta
- Servicios funcionan localmente pero fallan cross-namespace
- `kubectl exec` + `curl` falla entre pods que deberían comunicarse

## Causas Comunes
1. **NetworkPolicy por defecto denegando todo** (default-deny) sin reglas allow
2. **Selectores incorrectos** - `podSelector` o `namespaceSelector` no matchean
3. **Puertos/protocolos no especificados** en reglas `ingress`/`egress`
4. **CNI no soporta NetworkPolicy** (ej. Flannel sin backend policy)
5. **Orden de evaluación** - múltiples policies, todas deben permitir
6. **Egress a externos** - falta regla para CIDR externo o DNS

## Pasos de Diagnóstico

### Paso 1: Verificar si CNI soporta NetworkPolicy
```bash
# Ver CNI instalado
kubectl get pods -n kube-system -l k8s-app=cilium  # Cilium
kubectl get pods -n kube-system -l k8s-app=calico  # Calico
kubectl get pods -n kube-system -l name=weave-net  # Weave
kubectl get pods -n kube-system -l app=flannel     # Flannel (NO soporta NP nativamente)

# Test rápido: crear NP deny-all y ver si bloquea
cat <<EOF | kubectl apply -f -
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: test-deny-all
  namespace: default
spec:
  podSelector: {}
  policyTypes:
  - Ingress
EOF
# Si bloquea tráfico → CNI soporta NP. Limpiar: kubectl delete np test-deny-all -n default
```

### Paso 2: Listar NetworkPolicies afectando al pod/namespace
```bash
# Policies en namespace del pod
kubectl get networkpolicies -n <namespace>

# Ver detalle de cada una
kubectl get networkpolicy <np-name> -n <namespace> -o yaml

# Ver todas las policies que seleccionan el pod (por labels)
POD_LABELS=$(kubectl get pod <pod-name> -n <namespace> -o jsonpath='{.metadata.labels}')
echo "Pod labels: $POD_LABELS"
# Buscar policies con podSelector matcheando esos labels
```

### Paso 3: Analizar reglas Ingress/Egress
```bash
# Para cada NP relevante:
kubectl get networkpolicy <np-name> -n <namespace> -o jsonpath='{.spec.ingress[*]}'
kubectl get networkpolicy <np-name> -n <namespace> -o jsonpath='{.spec.egress[*]}'

# Verificar:
# - podSelector: {} (todos) vs labels específicos
# - namespaceSelector: {} vs labels
# - ports: [{protocol: TCP, port: 8080}] - ¿coincide con puerto destino?
# - policyTypes: ["Ingress", "Egress"] - ¿incluye el tipo necesario?
```

### Paso 4: Test de conectividad real
```bash
# Desde pod origen (mismo namespace o diferente)
kubectl exec -it <pod-origen> -n <namespace-origen> -- curl -v --max-time 10 http://<pod-destino>.<namespace-destino>:<puerto>/health

# Test DNS
kubectl exec -it <pod-origen> -n <namespace-origen> -- nslookup <service>.<namespace>.svc.cluster.local

# Test TCP puro (sin HTTP)
kubectl exec -it <pod-origen> -n <namespace-origen> -- nc -zv <ip-destino> <puerto>
```

### Paso 5: Verificar logs del CNI (si accesible)
```bash
# Cilium
kubectl logs -n kube-system -l k8s-app=cilium --tail=100 | grep -i "policy\|drop\|deny"

# Calico
kubectl logs -n kube-system -l k8s-app=calico-node --tail=100 | grep -i "policy\|drop\|deny"
```

## Resolución

### Opción A: Añadir regla Ingress faltante
```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-frontend-to-backend
  namespace: backend-ns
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
          name: frontend-ns
    - podSelector:
        matchLabels:
          app: frontend
    ports:
    - protocol: TCP
      port: 8080
```

### Opción B: Añadir regla Egress para dependencias externas
```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-egress-to-database
  namespace: app-ns
spec:
  podSelector:
    matchLabels:
      app: my-app
  policyTypes:
  - Egress
  egress:
  - to:
    - ipBlock:
        cidr: 10.0.0.0/16  # CIDR de la DB (RDS, CloudSQL, etc.)
    ports:
    - protocol: TCP
      port: 5432
  # IMPORTANTE: Permitir DNS para resolución de nombres
  - to:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: kube-system
    ports:
    - protocol: UDP
      port: 53
    - protocol: TCP
      port: 53
```

### Opción C: Corregir selectores (labels/namespace)
```bash
# Verificar labels reales del pod origen/destino
kubectl get pod <pod> -n <ns> --show-labels

# Verificar labels del namespace
kubectl get namespace <ns> --show-labels

# Añadir labels faltantes
kubectl label namespace <ns> name=<value>
kubectl label pod <pod> -n <ns> app=<value>
```

### Opción D: Política default-deny + allow explícitas (patrón recomendado)
```yaml
# 1. Default deny all ingress (por namespace)
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-ingress
  namespace: <namespace>
spec:
  podSelector: {}
  policyTypes:
  - Ingress
  # Sin reglas ingress = deniega todo

---
# 2. Default deny all egress (opcional, más restrictivo)
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-egress
  namespace: <namespace>
spec:
  podSelector: {}
  policyTypes:
  - Egress
  # Sin reglas egress = deniega todo

---
# 3. Allow específicas (ej: ingress desde frontend)
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-frontend-ingress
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
    ports:
    - protocol: TCP
      port: 8080
```

## Validación Post-Fix
- [ ] Conectividad funciona: `curl`/`nc` exitoso entre pods esperados
- [ ] No regresiones: otros flujos siguen funcionando
- [ ] NetworkPolicies aplicadas visibles: `kubectl get np -A`
- [ ] Logs CNI sin drops/denies para tráfico legítimo

## Escalado
Si CNI no soporta NP o comportamiento inesperado:
1. Verificar versión CNI y compatibilidad K8s
2. Escalar a `#platform-help` con: CNI, versión K8s, NP yaml, test results
3. Considerar migración a CNI con soporte NP completo (Cilium, Calico)

## Referencias
- [Kubernetes Network Policies](https://kubernetes.io/docs/concepts/services-networking/network-policies/)
- [Cilium Network Policy](https://docs.cilium.io/en/stable/security/policy/)
- [Calico Network Policy](https://docs.tigera.io/calico/latest/security/network-policy)
- [Network Policy Recipes](https://github.com/ahmetb/kubernetes-network-policy-recipes)