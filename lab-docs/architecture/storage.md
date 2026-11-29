---
doc_id: "arch-k8s-storage"
title: "Arquitectura: Storage Kubernetes (CSI, PVC, Backup/Restore)"
version: "1.6"
date: "2026-01-18"
owner: "platform-team"
domain: "kubernetes"
classification: "internal"
tags: ["architecture", "storage", "csi", "pvc", "backup", "velero"]
source_url: "https://confluence/wiki/spaces/ARCH/pages/200003"
review_date: "2026-07-18"
doc_type: "architecture"
product: "kubernetes"
audience: "developer,oncall"
status: "current"
---

# Arquitectura: Storage Kubernetes

## CSI Drivers por Proveedor

| Proveedor | CSI Driver | Volume Types | Features Clave |
|-----------|------------|--------------|----------------|
| **AWS** | EBS CSI Driver | gp3, io1, io2, st1, sc1 | Snapshots, encryption, resize online |
| **GCP** | PD CSI Driver | pd-standard, pd-balanced, pd-ssd, pd-extreme | Snapshots, regional disks, encryption |
| **Azure** | Disk CSI Driver | Standard SSD, Premium SSD, Ultra Disk | Snapshots, encryption, burst |
| **On-Prem** | Rook-Ceph / Longhorn | RBD, CephFS, Block | Replicación, erasure coding, DR |

## StorageClasses Estándar

### Producción (HA, Performance, Encriptado)
```yaml
# gp3-general (default para workloads estándar)
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: gp3-general
  annotations:
    storageclass.kubernetes.io/is-default-class: "true"
provisioner: ebs.csi.aws.com
volumeBindingMode: WaitForFirstConsumer
allowVolumeExpansion: true
parameters:
  type: gp3
  encrypted: "true"
  fsType: ext4
reclaimPolicy: Delete

---
# gp3-database (baja latencia, alto IOPS)
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: gp3-database
provisioner: ebs.csi.aws.com
volumeBindingMode: WaitForFirstConsumer
allowVolumeExpansion: true
parameters:
  type: gp3
  encrypted: "true"
  iops: "10000"
  throughput: "500"
  fsType: ext4
reclaimPolicy: Retain  # Protección datos

---
# io2-enterprise (misión crítica, 99.999% durabilidad)
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: io2-enterprise
provisioner: ebs.csi.aws.com
volumeBindingMode: WaitForFirstConsumer
allowVolumeExpansion: true
parameters:
  type: io2
  encrypted: "true"
  iops: "64000"
  fsType: ext4
reclaimPolicy: Retain
```

### Staging/Desarrollo (Costo Optimizado)
```yaml
# gp3-staging (burstable, menor costo)
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: gp3-staging
provisioner: ebs.csi.aws.com
volumeBindingMode: WaitForFirstConsumer
allowVolumeExpansion: true
parameters:
  type: gp3
  encrypted: "true"
  iops: "3000"
  throughput: "125"
reclaimPolicy: Delete

---
# local-ssd (solo dev, alto rendimiento, no HA)
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: local-ssd
provisioner: kubernetes.io/no-provisioner
volumeBindingMode: WaitForFirstConsumer
reclaimPolicy: Delete
```

## PVC Patterns por Tipo de Workload

### StatefulSet: Base de Datos (PostgreSQL, MySQL, MongoDB)
```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: postgres-data
  namespace: production
spec:
  accessModes:
  - ReadWriteOnce
  storageClassName: gp3-database
  resources:
    requests:
      storage: 100Gi
  # VolumeSnapshot para backups
---
# VolumeSnapshotClass
apiVersion: snapshot.storage.k8s.io/v1
kind: VolumeSnapshotClass
metadata:
  name: ebs-snapshot
driver: ebs.csi.aws.com
deletionPolicy: Retain
parameters:
  encrypted: "true"
```

### Deployment: Caché (Redis, Memcached) - EmptyDir + PVC opcional
```yaml
# Redis con persistencia AOF/RDB opcional
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: redis-data
  namespace: production
spec:
  accessModes:
  - ReadWriteOnce
  storageClassName: gp3-general
  resources:
    requests:
      storage: 20Gi
```

### Deployment: Aplicaciones Stateless (logs, uploads temporales)
```yaml
# EmptyDir para datos efímeros (no sobrevive a restart pod)
volumes:
- name: temp-storage
  emptyDir:
    sizeLimit: 2Gi
    medium: Memory  # tmpfs para ultra-rápido (usa RAM)
```

## Volume Snapshots & Backup (Velero)

### Velero Configuración Producción
```yaml
# Helm values velero/velero
configuration:
  provider: aws
  backupStorageLocation:
  - name: default
    provider: aws
    bucket: velero-backups-prod
    config:
      region: us-east-1
      s3ForcePathStyle: "false"
      publicUrl: https://velero-backups-prod.s3.amazonaws.com
  volumeSnapshotLocation:
  - name: default
    provider: aws
    config:
      region: us-east-1
  features: EnableCSI
  defaultVolumesToFsBackup: false  # Usar CSI snapshots

schedules:
  daily:
    schedule: "0 2 * * *"  # 2 AM UTC
    template:
      ttl: 720h  # 30 días
      includedNamespaces:
      - production
      - staging
      excludedResources:
      - events
      - events.events.k8s.io
      - pods.cache.example.com
  weekly:
    schedule: "0 3 * * 0"  # Domingo 3 AM
    template:
      ttl: 2160h  # 90 días
      includedNamespaces:
      - production
```

### Backup de Aplicación Stateful (Pre/Post Hooks)
```yaml
# Annotations en StatefulSet/Deployment para backup consistente
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: postgres
  namespace: production
  annotations:
    # Pre-backup: flush buffers, lock writes
    pre.hook.backup.velero.io/container: postgres
    pre.hook.backup.velero.io/command: '["pg_dumpall", "-U", "postgres", "-f", "/tmp/backup.sql"]'
    pre.hook.backup.velero.io/timeout: "120"
    # Post-backup: unlock
    post.hook.backup.velero.io/container: postgres
    post.hook.backup.velero.io/command: '["pg_dumpall", "--clean", "-U", "postgres"]'
    post.hook.backup.velero.io/timeout: "60"
```

### Restore Procedure (Documentado en Runbook)
```bash
# 1. Listar backups disponibles
velero backup get

# 2. Ver contenido de backup
velero backup describe <backup-name> --details

# 3. Restore selectivo (namespace + labels)
velero restore create --from-backup <backup-name> \
  --include-namespaces production \
  --include-resources pvc,secret,configmap,statefulset,service \
  --label-selector app=postgres

# 4. Verificar restore
velero restore get
velero restore logs <restore-name>

# 5. Validar datos (ej. PostgreSQL)
kubectl exec -it postgres-0 -n production -- psql -U postgres -c "SELECT count(*) FROM critical_table;"
```

## Volume Expansion (Online Resize)
```bash
# 1. Verificar StorageClass permite expansión
kubectl get sc gp3-database -o yaml | grep allowVolumeExpansion

# 2. Editar PVC (solo aumentar tamaño)
kubectl patch pvc postgres-data -n production -p '{"spec":{"resources":{"requests":{"storage":"200Gi"}}}}'

# 3. Verificar progreso
kubectl get pvc postgres-data -n production -w
# STATUS: FileSystemResizePending → Resizing → Bound

# 4. Si FileSystemResizePending: reiniciar pod para trigger resize
kubectl delete pod postgres-0 -n production  # StatefulSet lo recrea
```

## Monitoring & Alerting Storage

### Métricas Clave (Prometheus)
```promql
# Uso de PVC por namespace
kubelet_volume_stats_used_bytes / kubelet_volume_stats_capacity_bytes > 0.8

# PVCs pendientes de binding
kube_persistentvolumeclaim_status_phase{phase="Pending"} > 0

# Velero backup success rate
rate(velero_backup_success_total[24h]) / rate(velero_backup_attempt_total[24h]) < 0.99

# CSI driver errors
rate(csi_grpc_error_total[5m]) > 0

# Volume expansion failures
kube_persistentvolumeclaim_status_condition{condition="FileSystemResizePending",status="True"} > 0
```

## Disaster Recovery (Cross-Region)

### Estrategia
1. **Velero backups** → S3 cross-region replication (CRR) a región DR
2. **Volume Snapshots** → Copiados automáticamente via AWS DLM / GCP snapshot schedules
3. **Cluster DR** → EKS en región secundaria (standby, 0 nodes, scale-up on demand)
4. **RTO**: < 30 min (cluster up + restore)
5. **RPO**: < 1 hora (backup horario)

### DR Restore Steps
```bash
# 1. Levantar cluster DR (Terraform/CloudFormation)
# 2. Instalar Velero apuntando a bucket DR
# 3. Restore namespaces críticos
velero restore create --from-backup <latest-backup> \
  --include-namespaces production \
  --exclude-resources nodes,persistentvolumes,storageclasses

# 4. Verificar PVCs bound (puede requerir manual intervention si AZs difieren)
# 5. Actualizar DNS (Route53 failover) → apunta a ALB DR
# 6. Validar aplicaciones
```

## Referencias
- [Kubernetes CSI Documentation](https://kubernetes-csi.github.io/docs/)
- [AWS EBS CSI Driver](https://github.com/kubernetes-sigs/aws-ebs-csi-driver)
- [Velero Documentation](https://velero.io/docs/)
- [Kubernetes Volume Snapshots](https://kubernetes.io/docs/concepts/storage/volume-snapshots/)
- [Rook Ceph](https://rook.io/docs/rook/v1.14/ceph-storage.html)