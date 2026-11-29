---
doc_id: "lab-docs-structure"
title: "Estructura de Documentos de Laboratorio"
version: "1.0"
date: "2026-01-28"
owner: "platform-team"
domain: "platform"
classification: "internal"
tags: ["labs", "structure", "documentation"]
source_url: "https://confluence/wiki/spaces/OPS/pages/123469"
review_date: "2026-07-28"
doc_type: "labs"
product: "kubernetes"
audience: "platform-team"
status: "current"
---

# Estructura de Documentos de Laboratorio

## Descripción General
Este directorio contiene todos los documentos de laboratorio (runbooks, faqs, arquitectura) utilizados en el Módulo 5 (RAG y Bases de Conocimiento) y otros módulos del curso. Los documentos están organizados por categoría y listos para ser subidos a Dify Knowledge Base.

## Estructura de Directorios

```
lab-docs/
├── runbooks/          # Runbooks de diagnóstico y resolución K8s
│   ├── pod-oom.md            # Pod OOMKilled
│   ├── disk-pressure.md      # Node Disk Pressure
│   ├── crashloop-backoff.md  # CrashLoopBackOff
│   └── network-policy.md     # NetworkPolicy Debugging
├── architecture/      # Documentos de arquitectura K8s
│   ├── k8s-cluster-design.md   # Diseño de clusters (prod/staging/dev)
│   ├── networking.md         # CNI, Service Mesh, Ingress
│   ├── storage.md            # CSI, PVC, Backup/Restore
│   └── naming-conventions.md   # Convenciones de nombrado
├── faqs/              # Preguntas frecuentes y guías
│   ├── oncall-faq.md          # FAQ On-Call Platform Engineering
│   ├── access-requests.md     # Cómo solicitar accesos
│   └── naming-conventions.md  # Convenciones de nombrado (duplicado por conveniencia)
└── README.md          # Este archivo (estructura general)
```

## Documentos por Categoría

### Runbooks (4 archivos)
Estos son los runbooks de diagnóstico para problemas comunes en Kubernetes. Cada uno sigue el mismo patrón:
- Descripción del problema
- Síntomas
- Causas comunes
- Pasos de diagnóstico
- Opciones de resolución
- Validación post-fix
- Escalado
- Referencias

**Archivos:**
- `pod-oom.md` - Diagnóstico y resolución de pods OOMKilled
- `disk-pressure.md` - Resolución de node disk pressure
- `crashloop-backoff.md` - Debug de pods en CrashLoopBackOff
- `network-policy.md` - NetworkPolicy debugging y conectividad

### Arquitectura (4 archivos)
Documentos que describen la arquitectura subyacente del cluster Kubernetes usado en laboratorio.

**Archivos:**
- `k8s-cluster-design.md` - Multi-cluster, HA, entornos diferenciados
- `networking.md` - Cilium CNI, Service Mesh, Ingress NGINX
- `storage.md` - CSI drivers, StorageClasses, Velero backups
- `naming-conventions.md` - Convenciones de nombrado K8s

### FAQs (3 archivos)
Preguntas frecuentes para onboarding, operaciones diarias y acceso a recursos.

**Archivos:**
- `oncall-faq.md` - 10 preguntas frecuentes on-call, protocolo P1
- `access-requests.md` - Proceso completo de solicitud de accesos (K8s, Cloud, DB, Git)
- `naming-conventions.md` - Convenciones de nombrado (duplicado por conveniencia de sección)

## Subida a Dify Knowledge Base

### Recomendado: Subida por categorías

```bash
# 1. Runbooks (para retrieval de diagnóstico)
curl -X POST "https://dify.lab/api/datasets/{dataset_id}/documents" \
  -H "Authorization: Bearer ${DIFY_API_KEY}" \
  -F "data={\"name\":\"runbooks\",\"indexing_technique\":\"high_quality\"}" \
  -F "file=@lab-docs/runbooks/pod-oom.md"

curl -X POST "https://dify.lab/api/datasets/{dataset_id}/documents" \
  -H "Authorization: Bearer ${DIFY_API_KEY}" \
  -F "data={\"name\":\"runbooks\",\"indexing_technique\":\"high_quality\"}" \
  -F "file=@lab-docs/runbooks/disk-pressure.md"

curl -X POST "https://dify.lab/api/datasets/{dataset_id}/documents" \
  -H "Authorization: Bearer ${DIFY_API_KEY}" \
  -F "data={\"name\":\"runbooks\",\"indexing_technique\":\"high_quality\"}" \
  -F "file=@lab-docs/runbooks/crashloop-backoff.md"

curl -X POST "https://dify.lab/api/datasets/{dataset_id}/documents" \
  -H "Authorization: Bearer ${DIFY_API_KEY}" \
  -F "data={\"name\":\"runbooks\",\"indexing_technique\":\"high_quality\"}" \
  -F "file=@lab-docs/runbooks/network-policy.md"

# 2. Arquitectura (para contexto de sistema)
curl -X POST "https://dify.lab/api/datasets/{dataset_id}/documents" \
  -H "Authorization: Bearer ${DIFY_API_KEY}" \
  -F "data={\"name\":\"architecture\",\"indexing_technique\":\"high_quality\"}" \
  -F "file=@lab-docs/architecture/k8s-cluster-design.md"

curl -X POST "https://dify.lab/api/datasets/{dataset_id}/documents" \
  -H "Authorization: Bearer ${DIFY_API_KEY}" \
  -F "data={\"name\":\"architecture\",\"indexing_technique\":\"high_quality\"}" \
  -F "file=@lab-docs/architecture/networking.md"

curl -X POST "https://dify.lab/api/datasets/{dataset_id}/documents" \
  -H "Authorization: Bearer ${DIFY_API_KEY}" \
  -F "data={\"name\":\"architecture\",\"indexing_technique\":\"high_quality\"}" \
  -F "file=@lab-docs/architecture/storage.md"

curl -X POST "https://dify.lab/api/datasets/{dataset_id}/documents" \
  -H "Authorization: Bearer ${DIFY_API_KEY}" \
  -F "data={\"name\":\"architecture\",\"indexing_technique\":\"high_quality\"}" \
  -F "file=@lab-docs/architecture/naming-conventions.md"

# 3. FAQs (para preguntas y respuestas)
curl -X POST "https://dify.lab/api/datasets/{dataset_id}/documents" \
  -H "Authorization: Bearer ${DIFY_API_KEY}" \
  -F "data={\"name\":\"faqs\",\"indexing_technique\":\"high_quality\"}" \
  -F "file=@lab-docs/faqs/oncall-faq.md"

curl -X POST "https://dify.lab/api/datasets/{dataset_id}/documents" \
  -H "Authorization: Bearer ${DIFY_API_KEY}" \
  -F "data={\"name\":\"faqs\",\"indexing_technique\":\"high_quality\"}" \
  -F "file=@lab-docs/faqs/access-requests.md"

curl -X POST "https://dify.lab/api/datasets/{dataset_id}/documents" \
  -H "Authorization: Bearer ${DIFY_API_KEY}" \
  -F "data={\"name\":\"faqs\",\"indexing_technique\":\"high_quality\"}" \
  -F "file=@lab-docs/faqs/naming-conventions.md"
```

### Configuración de Chunking Recomendada
```yaml
# En Dify UI → Knowledge Base → Chunk Settings:
- Mode: Automatic (Markdown-aware)
- Chunk size: 800 tokens
- Overlap: 100 tokens

# O configurar via API al crear:
{
  "name": "runbooks",
  "indexing_technique": "high_quality",
  "chunk_size": 800,
  "chunk_overlap": 100
}
```

### Metadata Recomendada (por documento)
```yaml
# Al subir cada archivo, añadir metadata custom:
metadata:
  doc_type: "runbook|architecture|faq"
  category: "diagnostic|architecture|faqs"
  version: "1.0"
  created: "2026-01-28"
  tags: ["labs", "kubernetes", "platform-team"]
  product: "curso-n8n"
```

### Búsqueda y Recuperación
```markdown
# Ejemplos de queries para Test Search en Dify:

# Runbooks:
- "pod oom kubernetes symptoms"
- "node disk pressure fix"
- "crashloopbackoff debug steps"
- "networkpolicy not working"

# Arquitectura:
- "kubernetes multi-cluster design"
- "cilium service mesh mTLS"
- "velero backup restore"
- "k8s naming conventions"

# FAQs:
- "on-call escalation P1"
- "how to request k8s access"
- "database user permissions"
- "git write access request"
```

## Mantenimiento

### Actualización de Documentos
1. **Versionado**: Incrementar `version` en el metadato y fecha en `date`
2. **Re-indexar**: Trigger re-index via Dify API después de modificar docs
3. **Depuración**: Si el retrieval quality baja, revisar chunking y metadata
4. **Retirada**: Eliminar docs obsoletas via Dify API antes de agregar nuevas

### Limpieza Periódica
```bash
# Verificar docs huérfanas o duplicadas
find lab-docs -type f -name "*.md" | xargs grep -l "doc_id:" | sort

# Detectar metadata faltantes
for f in lab-docs/**/*.md; do
    if ! grep -q "doc_id:" "$f"; then
        echo "⚠️ $f: missing doc_id metadata"
    fi
done
```

## Referencias
- [Dify Knowledge Base Guide](https://docs.dify.ai/knowledge-base)
- [RAG Pipeline Best Practices](https://docs.dify.ai/knowledge-base/rag-pipeline)
- [Document Metadata Standards](https://confluence/wiki/spaces/OPS/pages/123470)