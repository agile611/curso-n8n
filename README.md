# Curso: Automatización y agentes sin código para perfiles técnicos

Material educativo de **18 horas** para perfiles técnicos. El curso combina automatización con **n8n**, aplicaciones de IA y RAG con **Dify**, seguridad, operación y un caso práctico integrado.

- **Sitio publicado:** [docs.agile611.com/curso-n8n](https://docs.agile611.com/curso-n8n/)
- **Repositorio:** [agile611/curso-n8n](https://github.com/agile611/curso-n8n)
- **Nivel:** intermedio técnico
- **Formato:** teoría, demostraciones y laboratorios guiados

## Contenido del curso

| Módulo | Tema | Duración | Contenido |
|---|---|---:|---|
| 1 | [Fundamentos](docs/modulos/modulo-01-fundamentos.md) | 2 h | Automatización, agentes, clasificación de riesgos y herramientas |
| 2 | [Primer workflow con n8n](docs/modulos/modulo-02-primer-workflow.md) | 2 h | Nodos, expresiones, depuración y buenas prácticas |
| 3 | [Eventos y webhooks](docs/modulos/modulo-03-eventos-webhooks.md) | 2 h | Triggers, APIs REST, webhooks y resiliencia |
| 4 | [Aplicaciones de IA con Dify](docs/modulos/modulo-04-asistentes-dify.md) | 2 h | Chatbot, Completion, Agent, Chatflow, Workflow, prompts y evaluación |
| 5 | [RAG y bases de conocimiento](docs/modulos/modulo-05-rag-conocimiento.md) | 2 h | Chunking, retrieval híbrido, groundedness y mantenimiento |
| 6 | [Orquestación de agentes](docs/modulos/modulo-06-orquestacion-agentes.md) | 3 h | Integración Dify+n8n, herramientas, aprobaciones y supervisión |
| 7 | [Seguridad y gobierno](docs/modulos/modulo-07-seguridad-gobierno.md) | 2 h | Secretos, prompt injection, guardrails y controles |
| 8 | [Operación y ciclo de vida](docs/modulos/modulo-08-operacion-ciclo-vida.md) | 2 h | Versionado, monitorización, SLOs y mantenimiento |
| 9 | [Caso práctico final](docs/modulos/modulo-09-caso-final.md) | 3 h | Prototipo integrado, validación y presentación |

### Material complementario

- [Índice y guía del curso](docs/index.md)
- [Temario adaptado](docs/temario_adaptado.md)
- [Guía de laboratorio Ubuntu 24.04](docs/guia_laboratorios_ubuntu24.md)
- [Glosario](docs/glosario.md) y [referencia rápida](docs/quick_reference.md)
- [Plantilla para documentar workflows](docs/workflow_doc_template.md)
- [Plantilla de política de seguridad](docs/security_policy_template.md)
- [Recursos y referencias](docs/recursos.md)
- [Documentos de ejemplo para los laboratorios RAG](lab-docs/README.md): runbooks, arquitectura, APIs, políticas y FAQs ficticias.

## Entorno de laboratorio

El stack de laboratorio se define en [`docker-compose.lab.yml`](docker-compose.lab.yml). Incluye:

| Servicio | Uso | Acceso en el laboratorio |
|---|---|---|
| n8n | Automatizaciones, eventos e integraciones | `http://<IP>/n8n/` y puerto directo `5678` |
| Dify Web | Aplicaciones conversacionales, agentes y workflows de IA | `http://<IP>:8080/` |
| Dify API | API de aplicaciones y Knowledge Base | Puerto `5001` |
| PostgreSQL y Redis | Persistencia y colas compartidas | Red interna de Docker |
| Weaviate | Almacén vectorial usado por Dify | Red interna de Docker |
| MkDocs | Documentación del curso | `http://<IP>:8001/` y `http://<IP>/docs/` |
| Nginx | Proxy del laboratorio | Puertos `80`/`443`; enruta docs y n8n |

> **Aviso:** levantar el stack completo inicia n8n, Dify y sus dependencias. Sigue la [guía del laboratorio](docs/guia_laboratorios_ubuntu24.md) y configura `.env.lab` antes de usarlo. No subas secretos ni credenciales al repositorio.

Para arrancar el laboratorio completo cuando sea intencional:

```bash
docker compose -f docker-compose.lab.yml --env-file .env.lab up -d
```

### Regenerar solo la documentación en las máquinas del laboratorio

[`regenerate-docs-only.sh`](regenerate-docs-only.sh) sincroniza `docs/`, `mkdocs.yml` y `requirements.txt` desde `origin/main`, y recrea únicamente el servicio Compose `docs`. Usa SSH como el usuario `curso`; **no utiliza `sudo`** y no inicia, detiene ni recrea servicios de n8n o Dify.

```bash
# Vista previa: no conecta con las máquinas
./regenerate-docs-only.sh

# Ejecutar en las máquinas del laboratorio (configurar IPs en el script)
./regenerate-docs-only.sh --apply
```

La ejecución requiere acceso SSH por clave y permisos Docker para el usuario remoto. El script pide escribir `DOCS ONLY` antes de conectarse, se ejecuta en serie y comprueba la respuesta del sitio en el puerto `8001`. Protege cambios locales en los archivos de documentación que sincroniza.

## Desarrollo local de la documentación

Requisitos: Python 3.10+ y las dependencias fijadas en [`requirements.txt`](requirements.txt).

```bash
git clone https://github.com/agile611/curso-n8n.git
cd curso-n8n

python3 -m venv .venv
source .venv/bin/activate          # Linux/macOS
# .venv\Scripts\Activate.ps1       # Windows PowerShell

pip install -r requirements.txt
mkdocs serve
```

Abre <http://127.0.0.1:8000/> para previsualizar. Para generar y validar el sitio:

```bash
mkdocs build --strict
```

El sitio estático se genera en `site/`. El build estricto es también la validación del pipeline Jenkins; cualquier warning o enlace interno roto hace fallar el build.

## Publicación y despliegue

- **Jenkins:** [`Jenkinsfile`](Jenkinsfile) construye MkDocs en un contenedor Python, ejecuta `mkdocs build --strict` y publica el resultado en el sitio de documentación.
- **Sitio independiente:** [`docker-compose.yml`](docker-compose.yml) ejecuta MkDocs, Nginx y Certbot; no es el stack n8n+Dify del laboratorio.
- **Ubuntu:** [`deploy-ubuntu.sh`](deploy-ubuntu.sh) ofrece despliegue nativo con systemd o con Docker. Consulta [`DEPLOY.md`](DEPLOY.md) y [`docs/deploy.md`](docs/deploy.md).
- **Laboratorio completo:** [`regenerate_lab_remote.sh`](regenerate_lab_remote.sh) regenera el stack de laboratorio completo. Este proceso puede detener servicios y eliminar volúmenes: **no lo uses para actualizar solo la documentación**.

## Scripts de operación

| Script | Función | Alcance |
|---|---|---|
| [`regenerate-docs-only.sh`](regenerate-docs-only.sh) | Sincroniza y recrea MkDocs | Solo servicio `docs`; dry-run por defecto |
| [`check-lab-connectivity.sh`](check-lab-connectivity.sh) | Comprueba endpoints y servicios de las máquinas del laboratorio | Solo lectura; revisa docs, n8n, Dify, Nginx y Docker Compose |
| [`regenerate_lab_remote.sh`](regenerate_lab_remote.sh) | Reconstruye el stack de laboratorio | Operación completa; puede borrar volúmenes |
| [`regenerate_lab.py`](regenerate_lab.py) | Automatiza la regeneración completa de un servidor | Operación completa; requiere privilegios en el host |
| [`deploy-all-machines.sh`](deploy-all-machines.sh) | Despliegue de laboratorio en varias máquinas | No es un actualizador de documentación |
| [`test-docker-compose.sh`](test-docker-compose.sh) | Pruebas del stack Compose | Validación local |

`init-multiple-dbs.sh` prepara las bases de datos del laboratorio y `envsubst.sh` genera la configuración de Nginx para ese entorno.

## Estructura principal

```text
.
├── docs/                       # Sitio MkDocs, módulos y material de apoyo
│   ├── modulos/                # Nueve módulos del curso
│   └── assets/                 # CSS y JavaScript del sitio
├── lab-docs/                   # Corpus ficticio para prácticas RAG
│   ├── apis/
│   ├── architecture/
│   ├── faqs/
│   ├── policies/
│   └── runbooks/
├── docker-compose.yml          # Sitio de documentación independiente
├── docker-compose.lab.yml      # Stack completo de laboratorio
├── Jenkinsfile                 # Build estricto y publicación
├── mkdocs.yml                  # Configuración y navegación
└── requirements.txt            # Dependencias de MkDocs
```

## Tecnologías y requisitos

- Python 3.10+; MkDocs 1.6.1 y Material for MkDocs 9.8.1
- Docker 24+ y Docker Compose v2 para los despliegues en contenedores
- Ubuntu 24.04 LTS para los servidores de laboratorio y el despliegue nativo
- SSH y permisos Docker del usuario remoto para la regeneración docs-only

## Autor y contacto

- **Autor:** Guillem Hernández Sola
- **Organización:** Agile611
- **Web:** [docs.agile611.com/curso-n8n](https://docs.agile611.com/curso-n8n/)
- **Issues:** [GitHub Issues](https://github.com/agile611/curso-n8n/issues)
