# Curso: Automatización y agentes sin código para perfiles técnicos

## 🎯 Visión general del entorno de laboratorio

Este curso usa un **entorno self-hosted** desplegado en un servidor Ubuntu 24.04 con Docker Compose. El stack incluye:

| Servicio | Qué hace | Acceso (desde tu navegador) |
|----------|----------|------------------------------|
| **n8n** | Orquestación de workflows, webhooks, integraciones | `http://<IP>/n8n/` (via nginx) |
| **Dify** | IA, RAG, agentes, workflows de IA | `http://<IP>:8080/` (directo, IP-independiente) |
| **PostgreSQL** | Base de datos compartida (n8n + Dify) | Interna |
| **Redis** | Colas, caché, sesiones | Interna |
| **Documentación (MkDocs)** | Este sitio web | `http://<IP>/docs/` (via nginx) |
| **Nginx** | Reverse proxy (puerto 80/443) | Termina TLS, enruta `/n8n/`, `/docs/` |

> 💡 **Arquitectura**: Todo corre en contenedores Docker en la misma red `lab_net`. Nginx expone solo el puerto 80/443; los servicios internos no están expuestos directamente.

---

## 🚀 Primer paso: Preparar el entorno de laboratorio

**Antes de empezar el Módulo 1**, necesitas el entorno funcionando en la máquina Ubuntu 24.04 del laboratorio.

> 📖 **Guía completa paso a paso**: [Guía Laboratorios Ubuntu 24.04](guia_laboratorios_ubuntu24.md)

### Instalación robusta (recomendada)

Ejecuta el script de regeneración automática que limpia, configura y valida todo el stack:

```bash
# 1. Conectar al servidor Ubuntu 24.04
ssh curso@<IP_DE_TU_SERVIDOR>

# 2. Clonar repositorio (o actualizar si ya existe)
cd ~
if [ -d curso-n8n ]; then
    cd curso-n8n && git fetch origin && git reset --hard origin/main && git clean -fd
else
    git clone https://github.com/agile611/curso-n8n.git
    cd curso-n8n
fi

# 3. Ejecutar regeneración completa (limpia, configura, levanta y valida)
#    Este script: limpia volúmenes previos, crea .env.lab, pull imágenes,
#    arranca postgres/redis primero, migra Dify, espera healthchecks y testea endpoints
bash regenerate_lab_remote.sh
```

> ⏱️ **Tiempo estimado**: 3-5 minutos para regeneración completa.

### Instalación manual paso a paso

Si prefieres control manual o necesitas personalizar:

```bash
# 1. Conectar al servidor Ubuntu 24.04
ssh curso@<IP_DE_TU_SERVIDOR>

# 2. Clonar repositorio y preparar variables
cd ~
git clone https://github.com/agile611/curso-n8n.git
cd curso-n8n

# 3. Detectar IP del servidor (para LAB_HOST)
LOCAL_IP=$(ip -4 addr show scope global | awk '/130\.117\.95\./ {print $2}' | cut -d/ -f1 | head -1)
[ -z "$LOCAL_IP" ] && LOCAL_IP=$(hostname -I | awk '{print $1}')

# 4. Crear archivo de variables de entorno
cat > .env.lab << EOF
LAB_HOST=$LOCAL_IP
POSTGRES_PASSWORD=n8n_lab_2026
REDIS_PASSWORD=redis_lab_2026
N8N_BASIC_AUTH_PASSWORD=n8n_lab_2026
N8N_ENCRYPTION_KEY=clave_secreta_32_chars_minimo!!
DIFY_SECRET_KEY=dify_secret_key_32_chars_minimo!!
EOF
chmod 600 .env.lab

# 5. Preparar scripts
chmod +x init-multiple-dbs.sh envsubst.sh

# 6. Limpiar despliegue previo (si existe)
docker compose -f docker-compose.lab.yml down -v --remove-orphans 2>/dev/null || true
docker volume ls -q --filter "label=com.docker.compose.project=curso-n8n" | xargs -r docker volume rm 2>/dev/null || true

# 7. Pull imágenes más recientes
docker compose -f docker-compose.lab.yml pull

# 8. Arrancar servicios base (postgres + redis) y esperar health
docker compose -f docker-compose.lab.yml --env-file .env.lab up -d postgres redis
for i in {1..60}; do
    docker compose -f docker-compose.lab.yml ps postgres | grep -q healthy && \
    docker compose -f docker-compose.lab.yml ps redis | grep -q healthy && break
    sleep 2
done

# 9. Arrancar resto de servicios individualmente
for svc in n8n dify-api dify-web dify-worker docs nginx; do
    docker compose -f docker-compose.lab.yml --env-file .env.lab up -d "$svc"
    sleep 3
done

# 10. Migraciones Dify (requerido en primera instalación)
sleep 15
docker compose -f docker-compose.lab.yml run --rm --entrypoint="" dify-api python -m flask db upgrade || true

# 11. Verificar estado final
docker compose -f docker-compose.lab.yml ps
```

### Verificar accesos (desde TU navegador local)

| Servicio | URL | Credenciales |
|----------|-----|--------------|
| **Documentación del curso** | `http://<IP_DE_TU_SERVIDOR>/docs/` | Pública |
| **n8n** | `http://<IP_DE_TU_SERVIDOR>/n8n/` | `admin` / `n8n_lab_2026` |
| **Dify** | `http://<IP_DE_TU_SERVIDOR>:8080/` (directo, IP-independiente) | `admin@lab.local` / `dify_lab_2026` |

> 🔔 **Dify primera vez**: Al abrir `http://<IP_DE_TU_SERVIDOR>:8080/` verás *"Dify has not been initialized..."*. **Es normal** → Completa el [Setup Wizard](guia_laboratorios_ubuntu24.md#06-dify-configuracion-inicial-obligatoria-setup-wizard) (crear admin, workspace, omitir el proveedor de modelo si no tienes una API key).

> 🌐 **Comportamiento esperado**: sin sesión iniciada, Dify termina en `http://<IP_DE_TU_SERVIDOR>:8080/signin?redirect_url=%2F`. Una página de login estable sin bucles de `redirect_url` indica que la ruta está correcta.

> 🔧 **Correcciones ya aplicadas**: cookie segura de n8n, PostgreSQL idempotente, memoria de Dify, URL de API mediante nginx, recursos estáticos, setup wizard e IP dinámica con `LAB_HOST`. Ver [Guía Laboratorios §0.7](guia_laboratorios_ubuntu24.md#07-fixes-aplicados-troubleshooting-comun).

---

## 📋 Información general

| Aspecto | Detalle |
|---------|---------|
| **Duración** | 18 horas |
| **Formato** | Teoría + Laboratorios guiados (n8n + Dify) |
| **Nivel** | Intermedio técnico |
| **Herramientas** | n8n (orquestación), Dify (IA/RAG/agentes), Make (alternativa) |
| **Entorno** | Ubuntu 24.04 + Docker Compose v2 |

---

## 🎯 Objetivos de aprendizaje

Al finalizar el curso, los participantes serán capaces de:

- ✅ **Diseñar, construir y validar** automatizaciones y agentes sin código aplicados a escenarios técnicos corporativos
- ✅ **Orquestar workflows** con n8n: eventos, webhooks, integraciones vía API
- ✅ **Crear asistentes, workflows de IA, bases de conocimiento y agentes** con Dify
- ✅ **Aplicar criterios de seguridad, trazabilidad, validación humana, gestión de credenciales, control de errores y gobierno técnico**
- ✅ **Pasar de un prototipo a un piloto controlado** con garantías

---

## 👥 Perfil del participante

> **Profesionales técnicos** de IT, sistemas, cloud, ciberseguridad, DevOps, operaciones, arquitectura, datos, soporte o automatización que necesiten incorporar flujos no-code/low-code y agentes de IA a procesos internos.

> Especialmente dirigido a personas que **entienden procesos técnicos y sistemas corporativos**, aunque no necesariamente desarrollen software de forma habitual.

---

## ✅ Prerrequisitos

- Conocimientos básicos de procesos IT, operación de sistemas o integración de aplicaciones
- Familiaridad básica con **APIs REST, JSON, webhooks, autenticación mediante tokens**
- Navegador actualizado y acceso a los entornos de laboratorio (n8n y Dify)
- Acceso a un modelo de IA o endpoint (OpenAI, Azure OpenAI, Ollama local)
- Conocimientos básicos de **Docker/contenedores** (recomendable para self-hosted)
- Documentación, datos y casos de laboratorio **ficticios, anonimizados o autorizados**
- Acceso desde la red del participante a las herramientas y servicios del laboratorio

---

## 📚 Estructura del curso (18 horas)

| Módulo | Título | Horas | Foco principal |
|--------|--------|-------|----------------|
| 1 | Fundamentos de automatización y agentes sin código | 2h | Conceptos, herramientas, clasificación de riesgo |
| 2 | Primer workflow práctico con n8n | 2h | Nodos básicos, expresiones, debugging, buenas prácticas |
| 3 | Eventos, webhooks e integración con sistemas | 2h | Triggers, webhooks sync/async, APIs REST, resiliencia |
| 4 | Asistentes y workflows de IA con Dify | 2h | Tipos de app Dify (Chatbot, Completion, Agent, Chatflow y Workflow), prompts y evaluación |
| 5 | RAG y bases de conocimiento | 2h | Chunking, hybrid search, groundedness, mantenimiento KB |
| 6 | Orquestación de agentes con Dify y n8n | 3h | Patrones Analyze&Act, tools, approval gates, supervisión |
| 7 | Seguridad, gobierno y calidad | 2h | Secretos, prompt injection, guardrails, checklist piloto |
| 8 | Operación, mantenimiento y ciclo de vida | 2h | Versionado, monitoring, SLOs, handoff, mejora continua |
| 9 | Caso práctico final integrado | 3h | Prototipo end-to-end, validación, presentación, retros |
| **Total** | | **18h** | |

---

## 🧭 Navegación por módulos

### Módulos teórico-prácticos
| Módulo | Enlace | Foco |
|--------|--------|------|
| 1 | [Fundamentos](modulos/modulo-01-fundamentos.md) | Conceptos, herramientas, clasificación de riesgo |
| 2 | [Primer workflow con n8n](modulos/modulo-02-primer-workflow.md) | Nodos básicos, expresiones, debugging, buenas prácticas |
| 3 | [Eventos, webhooks e integraciones](modulos/modulo-03-eventos-webhooks.md) | Triggers, webhooks sync/async, APIs REST, resiliencia |
| 4 | [Asistentes y workflows de IA con Dify](modulos/modulo-04-asistentes-dify.md) | Tipos de app Dify, prompt engineering y evaluación |
| 5 | [RAG y bases de conocimiento](modulos/modulo-05-rag-conocimiento.md) | Chunking, hybrid search, groundedness, mantenimiento KB |
| 6 | [Orquestación de agentes](modulos/modulo-06-orquestacion-agentes.md) | Patrones Analyze&Act, tools, approval gates, supervisión |
| 7 | [Seguridad, gobierno y calidad](modulos/modulo-07-seguridad-gobierno.md) | Secretos, prompt injection, guardrails, checklist piloto |
| 8 | [Operación y ciclo de vida](modulos/modulo-08-operacion-ciclo-vida.md) | Versionado, monitoring, SLOs, handoff, mejora continua |
| 9 | [Caso práctico final](modulos/modulo-09-caso-final.md) | Prototipo end-to-end, validación, presentación, retros |

### Documentación de apoyo
| Documento | Qué encontrarás |
|-----------|-----------------|
| [Guía Laboratorios Ubuntu 24.04](guia_laboratorios_ubuntu24.md) | Setup completo, comandos, troubleshooting |
| [Temario Adaptado](temario_adaptado.md) | Correspondencia temario original ↔ módulos |
| [Plantilla Documentación Workflow](workflow_doc_template.md) | Estándar para documentar workflows |
| [Política Seguridad Mínima](security_policy_template.md) | Checklist seguridad prototipo → piloto |
| [Guía Despliegue](deploy.md) | Despliegue nativo/Docker en Ubuntu 24.04 |
| [Referencia Rápida](quick_reference.md) | Hoja de chuleta: URLs, comandos, expresiones |
| [Recursos y referencias](recursos.md) | Enlaces curados: docs oficiales, comunidades, certificaciones |

---

## 🎓 Metodología

> 🎯 **Cada módulo combina:**
> - **Conceptos** (15-20 min)
> - **Demostración en vivo** (10-15 min)
> - **Laboratorio guiado** (30-45 min)
> - **Revisión y preguntas** (10 min)

> 💡 **Los laboratorios usan datos ficticios** — Nunca información productiva sensible.

---

## 📚 Recursos de apoyo

- 📚 [Documentación oficial n8n](https://docs.n8n.io/)
- 📚 [Documentación oficial Dify](https://docs.dify.ai/)
- 🐳 [Docker Hub n8n](https://hub.docker.com/r/n8nio/n8n)
- 🐳 [Docker Hub Dify](https://hub.docker.com/r/langgenius/dify-api)
- 💬 Comunidad n8n: [community.n8n.io](https://community.n8n.io/)
- 💬 Comunidad Dify: [github.com/langgenius/dify/discussions](https://github.com/langgenius/dify/discussions)

---

## 📝 Convenciones en este guión

| Símbolo | Significado |
|---------|-------------|
| 💡 | **Tip / Buena práctica** |
| ⚠️ | **Punto de atención** / Error común |
| 🧪 | **Laboratorio** - Actividad práctica |
| 💬 | **Pregunta de discusión** |
| 📝 | **Nota importante** |
| 🔗 | **Enlace a recurso externo** |
| `código` | Código, comandos, JSON, expresiones n8n |
| **negrita** | Conceptos clave / Términos del glosario |

---

## 🏁 Próximos pasos

1. **Entorno listo** → Verifica accesos en la tabla de arriba
2. **Dify Setup Wizard** → Completa si es la primera vez ([Guía §0.6](guia_laboratorios_ubuntu24.md#06-dify-configuracion-inicial-obligatoria-setup-wizard))
3. **Empieza** → [Módulo 1: Fundamentos](modulos/modulo-01-fundamentos.md)
