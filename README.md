# VaporShelf — Un gestor de documentos y lecturas en la nube

`VaporShelf` es una aplicación nativa de la nube orientada a la gestión, consulta y seguimiento del estado de lectura de libros y documentos digitales.

---

## 1. Descripción del dominio

El objetivo principal de `VaporShelf` es centralizar la lectura y gestión de libros y documentos en un solo lugar. Los usuarios pueden almacenar archivos en un catálogo y leerlos en múltiples dispositivos sin perder la posición de lectura.

### Casos de uso principales
1. **Gestión y subida de documentos:** Los usuarios pueden subir archivos, como puede ser un PDF o un ePub, y decidir si cualquiera puede leerlos o no marcándolos como públicos o como privados.
2. **Control de acceso a documentos privados:** Los usuarios pueden solicitar permisos de acceso a documentos privados de otros usuarios, así como autorizar o no el acceso de otros usuarios a sus documentos privados.
3. **Seguimiento de lectura:** Se registra la página/posición exacta de lectura para retomar la sesión sin interrupciones desde cualquier otro dispositivo.

---

## 2. Justificación NIST SP 800-145

La solución se alinea con las 5 características esenciales de la computación en la nube según el estándar **NIST SP 800-145**:

- **Autoservicio bajo demanda:** Los usuarios pueden registrarse, subir archivos y gestionar accesos de forma completamente automatizada mediante servicios web sin intervención manual del proveedor.
- **Acceso amplio a la red:** Las funcionalidades del sistema y la lectura de documentos son accesibles a través de protocolos estándar de Internet (HTTP/REST) desde clientes web, aplicaciones móviles o lectores digitales.
- **Asignación común de recursos:** La infraestructura subyacente (motores de base de datos, almacenamiento masivo de objetos y caché en memoria) comparte recursos físicos y lógicos multiinquilino, aislados a nivel de aplicación.
- **Rápida elasticidad:** Al desvincular el microservicio de lectura del microservicio de almacenamiento, la capa de seguimiento (alta frecuencia de peticiones) puede escalar horizontalmente en picos de lectura intensiva de manera independiente.
- **Servicio medido:** Se monitoriza y mide automáticamente el uso de recursos, como la cuota de almacenamiento consumida por usuario y la frecuencia de peticiones a la API REST.

---

## 3. Mapeo de actores y roles NIST SP 500-292

Conforme al estándar **NIST SP 500-292**, los actores son personas u organizaciones (no componentes técnicos). En VaporShelf conviene destacar que la propia aplicación ocupa un doble papel: es **proveedor** de un servicio SaaS para los lectores y, a la vez, **consumidor** de la IaaS/PaaS del proveedor *cloud* sobre la que se despliega.

| Rol | Actor (entidad) | Papel en VaporShelf | Impacto económico / operativo |
| :--- | :--- | :--- | :--- |
| **Consumidor** | Lectores y autores (personas u organizaciones como bibliotecas o academias); a su vez, el equipo de VaporShelf consume la IaaS/PaaS del proveedor *cloud*. | Suben, comparten y leen documentos desde cualquier dispositivo mediante la API REST. | Pagan por uso o suscripción en lugar de mantener almacenamiento e infraestructura propios (de CAPEX a OPEX). |
| **Proveedor** | Doble nivel: VaporShelf, como proveedor SaaS para los lectores; y el proveedor IaaS/PaaS (nube pública como AWS o GCP, o la nube privada del Hito 3), que aporta cómputo, red y almacenamiento. | VaporShelf opera los microservicios; el proveedor *cloud* ejecuta los contenedores, la base de datos y el almacenamiento S3. | VaporShelf paga por horas de cómputo, GB/mes de almacenamiento y tráfico de salida. Los costes crecen con el uso real en lugar de dimensionarse para el pico. |
| **Intermediario** | Entidad que agrega o intermedia servicios, como un *marketplace cloud* o una plataforma institucional (por ejemplo, el portal de una biblioteca universitaria) que integra VaporShelf con su sistema de identidad. | Ofrece VaporShelf junto a otros servicios. El API Gateway/Ingress es el componente técnico donde se materializaría la intermediación (autenticación unificada y encaminamiento). | Cobra una comisión o margen, pero reduce los costes de integración, captación y negociación para ambas partes. |
| **Auditor** | Entidad independiente que evalúa seguridad, privacidad y cumplimiento: auditor externo de RGPD, ENS o ISO 27001. | Verifica el control de acceso a documentos privados, la protección de datos y el cumplimiento del SLA, usando los *logs* y métricas como evidencia. | Supone un coste de auditoría, pero es requisito para clientes institucionales y evita sanciones (RGPD). |
| **Operador** | Operadores de telecomunicaciones e ISP que transportan los datos entre los dispositivos y la nube. | Transportan las peticiones REST y las descargas de documentos desde S3. | Determinan la latencia y el ancho de banda. El tráfico de salida de las descargas es uno de los costes variables principales que factura el proveedor. |

### Análisis del impacto económico

El almacenamiento de documentos (GB/mes) y el tráfico de salida de las descargas dominan el coste variable de VaporShelf. Las URL prefirmadas lo abaratan, ya que la descarga viaja directamente desde el almacenamiento S3 al cliente sin pasar por los microservicios ni consumir su cómputo. Por su parte, `tracker_service`, que concentra la mayoría de las peticiones (una por cada cambio de página), puede escalar de forma independiente del catálogo, de modo que solo se paga capacidad adicional donde realmente se necesita. Por último, el servicio medido permitiría establecer cuotas de almacenamiento y facturación por usuario.

---

## 4. Arquitectura de referencia

El sistema está diseñado como una arquitectura de microservicios con separación de persistencia y caché en memoria. A continuación se detalla esta con sus componentes y protocolos de comunicación:

![Diagrama de arquitectura de VaporShelf](assets/diagrama_de_arquitectura.png)

* **Microservicio 1 (*Catalog & Identity* — `catalog_service`):** Implementado con FastAPI (puerto `8000`). Gestiona los metadatos de los documentos, su visibilidad (pública o privada), las solicitudes de acceso y la generación de enlaces de descarga contra el almacenamiento de objetos.
* **Microservicio 2 (*Reading Tracker* — `tracker_service`):** Implementado con FastAPI (puerto `8001`). Administra y calcula el progreso de lectura multiusuario con baja latencia. Antes de registrar progreso consulta a `catalog_service` mediante REST interno (HTTP/JSON sobre la red de contenedores, `GET /documents/{document_id}?user_id={user_id}`) para comprobar que el documento existe y que el usuario tiene acceso; el catálogo es la única fuente de verdad sobre documentos y permisos.
* **Persistencia:** Base de datos relacional **PostgreSQL 16** para metadatos y permisos, junto con almacenamiento de objetos compatible con **S3** (implementado con **SeaweedFS** bajo el alias de servicio `minio`) para archivos PDF/ePub.
* **Caché y estado rápido:** **Redis 7** con persistencia AOF (*Append-Only File*) para sincronizar el progreso de lectura sin pérdida de datos entre reinicios.

---

## 5. Especificación de la API REST

Ambos microservicios exponen documentación interactiva OpenAPI/Swagger automáticamente en `/docs` una vez levantado el entorno.

> **Identidad simulada:** En esta fase no se implementa autenticación. La identidad del usuario se declara explícitamente en cada petición (`user_id`, `owner_id` o `requester_id`) y el servicio confía en ella, por lo que un cliente podría suplantar a otro usuario. En un despliegue real, el *API Gateway* / *Ingress* (rol de Intermediario) validaría un token y propagaría la identidad verificada a los microservicios.

Los errores siguen el formato estándar de FastAPI (`{"detail": "..."}`); las peticiones con un cuerpo o parámetros mal formados devuelven `422 Unprocessable Entity`.

### Microservicio 1: *Catalog & Identity Service* (`:8000`)

#### `GET /health`
Comprueba el estado de salud del microservicio.
- **Respuesta `200 OK`:** `{"status": "ok"}`

#### `POST /documents`
Registra un nuevo documento en el catálogo y sube su contenido al almacenamiento S3. El campo `content_base64` es opcional y contiene el archivo codificado en Base64; si se omite, se almacena un contenido de marcador de posición. `is_private` toma por defecto el valor `true`.
- **Payload de solicitud (JSON):**
  ```json
  {
    "title": "Arquitectura Cloud Native",
    "is_private": true,
    "file_type": "pdf",
    "owner_id": "usr-101",
    "content_base64": "JVBERi0xLjQK..."
  }
  ```
- **Respuesta `201 Created` (JSON):**
  ```json
  {
    "id": "3f6c2a1e-8b4d-4c9e-9a7f-1d2e3b4c5a60",
    "title": "Arquitectura Cloud Native",
    "is_private": true,
    "file_type": "pdf",
    "owner_id": "usr-101"
  }
  ```
- **Errores:** `400 Bad Request` si el tipo de archivo no es `pdf` ni `epub`.

#### `GET /documents/{document_id}?user_id={user_id}`
Obtiene los metadatos y el enlace de descarga (`download_url`) de un documento si es público, si el solicitante es su propietario o si dispone de acceso aprobado. El enlace es una URL prefirmada (*presigned URL*) con validez de 15 minutos: el almacenamiento S3 rechaza cualquier descarga sin firma, de modo que el control de acceso no puede eludirse conociendo el identificador del documento.
- **Respuesta `200 OK` (JSON):**
  ```json
  {
    "id": "3f6c2a1e-8b4d-4c9e-9a7f-1d2e3b4c5a60",
    "title": "Arquitectura Cloud Native",
    "is_private": true,
    "file_type": "pdf",
    "owner_id": "usr-101",
    "download_url": "http://localhost:9000/vaporshelf-docs/3f6c2a1e-8b4d-4c9e-9a7f-1d2e3b4c5a60.pdf?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Expires=900&X-Amz-Signature=..."
  }
  ```
- **Errores:** `403 Forbidden` si el usuario no tiene acceso al documento privado y `404 Not Found` si el documento no existe.

#### `POST /documents/{document_id}/access-requests`
Registra una solicitud de permiso de lectura sobre un documento privado. Existe una única solicitud por usuario y documento: si fue denegada (o revocada) se reabre como `pending`, conservando su identificador.
- **Payload de solicitud (JSON):**
  ```json
  {
    "requester_id": "usr-102"
  }
  ```
- **Respuesta `201 Created` (JSON):**
  ```json
  {
    "request_id": "9b1d7e42-5c3a-4f8e-b6d2-7a0c1e9f3b85",
    "document_id": "3f6c2a1e-8b4d-4c9e-9a7f-1d2e3b4c5a60",
    "requester_id": "usr-102",
    "status": "pending"
  }
  ```
- **Errores:** `400 Bad Request` si el documento es público o si el solicitante es su propietario, `404 Not Found` si el documento no existe y `409 Conflict` si ya hay una solicitud pendiente o aprobada.

#### `GET /documents/{document_id}/access-requests?owner_id={owner_id}&status={status}`
Permite al propietario consultar las solicitudes de acceso de su documento, opcionalmente filtradas por estado (`pending`, `approved` o `denied`).
- **Respuesta `200 OK` (JSON):**
  ```json
  [
    {
      "request_id": "9b1d7e42-5c3a-4f8e-b6d2-7a0c1e9f3b85",
      "document_id": "3f6c2a1e-8b4d-4c9e-9a7f-1d2e3b4c5a60",
      "requester_id": "usr-102",
      "status": "pending"
    }
  ]
  ```
- **Errores:** `403 Forbidden` si quien consulta no es el propietario, `404 Not Found` si el documento no existe y `422 Unprocessable Entity` si el estado no es válido.

#### `PUT /documents/{document_id}/access-requests/{requester_id}`
Permite al propietario del documento aprobar o denegar una solicitud de acceso. Denegar una solicitud ya aprobada (`"approved": false`) revoca el acceso concedido.
- **Payload de solicitud (JSON):**
  ```json
  {
    "owner_id": "usr-101",
    "approved": true
  }
  ```
- **Respuesta `200 OK` (JSON):**
  ```json
  {
    "document_id": "3f6c2a1e-8b4d-4c9e-9a7f-1d2e3b4c5a60",
    "requester_id": "usr-102",
    "status": "approved"
  }
  ```
- **Errores:** `403 Forbidden` si quien decide no es el propietario y `404 Not Found` si no existe el documento o la solicitud.

---

### Microservicio 2: *Reading Tracker Service* (`:8001`)

#### `GET /health`
Comprueba el estado de salud del microservicio.
- **Respuesta `200 OK`:** `{"status": "ok"}`

#### `PUT /documents/{document_id}/progress`
Actualiza la posición o página de lectura de un usuario para un documento concreto, valida la coherencia de los números de página y calcula el porcentaje de lectura. Antes de guardar, consulta a `catalog_service` si el documento existe y si el usuario tiene acceso.
- **Payload de solicitud (JSON):**
  ```json
  {
    "user_id": "usr-102",
    "current_page": 42,
    "total_pages": 300
  }
  ```
- **Respuesta `200 OK` (JSON):**
  ```json
  {
    "document_id": "3f6c2a1e-8b4d-4c9e-9a7f-1d2e3b4c5a60",
    "user_id": "usr-102",
    "current_page": 42,
    "total_pages": 300,
    "percentage": 14.0
  }
  ```
- **Errores:** `400 Bad Request` si las páginas son incoherentes, `403 Forbidden` si el usuario no tiene acceso, `404 Not Found` si el documento no existe, `502 Bad Gateway` si el catálogo responde de forma inesperada y `503 Service Unavailable` si no está disponible.

#### `GET /documents/{document_id}/progress?user_id={user_id}`
Recupera el último punto de lectura guardado para el usuario indicado y su porcentaje calculado.
- **Respuesta `200 OK` (JSON):** el mismo cuerpo que devuelve `PUT /documents/{document_id}/progress`.
- **Errores:** `404 Not Found` si el usuario no tiene progreso registrado para el documento.

---

## 6. Estructura del repositorio

```text
.
├── .github/
│   ├── ISSUE_TEMPLATE/
│   │   └── user_story.md             # Plantilla estandarizada para historias de usuario
│   ├── PULL_REQUEST_TEMPLATE.md      # Plantilla para revisiones y entregas por PR
│   └── workflows/
│       └── ci.yml                    # Pipeline de integración continua y publicación en GHCR
├── assets/
│   └── diagrama_de_arquitectura.png  # Diagrama formal de la arquitectura
├── seaweedfs/
│   └── entrypoint.sh                 # Arranque de SeaweedFS con identidades S3 (sin acceso anónimo)
├── catalog_service/
│   ├── app/                          # Código fuente FastAPI, lógica de acceso y clientes BD/S3
│   ├── tests/
│   │   ├── unit/                     # Pruebas unitarias aisladas (lógica de negocio)
│   │   └── integration/              # Pruebas de integración contra PostgreSQL y S3
│   ├── Dockerfile                    # Imagen de producción multietapa (puerto 8000)
│   ├── requirements.txt              # Dependencias de ejecución
│   └── requirements-dev.txt          # Dependencias de desarrollo, linters y pruebas
├── tracker_service/
│   ├── app/                          # Código fuente FastAPI, cálculo de progreso y cliente Redis
│   ├── tests/
│   │   ├── unit/                     # Pruebas unitarias aisladas
│   │   └── integration/              # Pruebas de integración contra Redis
│   ├── Dockerfile                    # Imagen de producción multietapa (puerto 8001)
│   ├── requirements.txt              # Dependencias de ejecución
│   └── requirements-dev.txt          # Dependencias de desarrollo, linters y pruebas
├── infra/                            # Hito 3: infraestructura como código (Terraform)
│   ├── bootstrap/                    # Crea el backend remoto del estado (PostgreSQL)
│   ├── modules/
│   │   ├── network/                  # Subred pública y subred privada aislada
│   │   ├── compute/                  # Microservicios construidos desde sus Dockerfiles
│   │   └── database/                 # PostgreSQL, Redis, S3 y volúmenes persistentes
│   ├── main.tf · variables.tf · outputs.tf · providers.tf
│   ├── terraform.tfvars.example      # Plantilla de secretos (el .tfvars real no se versiona)
│   └── backend.hcl.example           # Plantilla de conexión al estado remoto
├── .env.example                      # Plantilla de variables de entorno (sin secretos reales)
├── .gitignore                        # Exclusiones del repositorio (.env, .venv, cachés, etc.)
├── compose.yaml                      # Orquestación completa del entorno local
├── ruff.toml                         # Configuración común de Ruff (reglas y orden de imports)
└── README.md
```

---

## 7. Empaquetado *Cloud Native* (Docker)

Cada microservicio cuenta con su propio `Dockerfile` de producción (`catalog_service/Dockerfile` y `tracker_service/Dockerfile`), diseñado siguiendo buenas prácticas de seguridad, inmutabilidad y optimización de capas:

- **Construcción multietapa (*multi-stage builds*):**
  - *Etapa 1 (`builder`):* Instala las dependencias de Python en un prefijo aislado (`/install`) utilizando `pip install --no-cache-dir`, evitando conservar cachés de descarga en la imagen.
  - *Etapa 2 (`runtime`):* Parte de una imagen limpia y copia únicamente los paquetes ya instalados desde `builder` hacia `/usr/local` junto con el directorio `app/`, reduciendo la superficie de ataque y el tamaño final del artefacto.
- **Elección de imagen base minimalista (`python:3.12-slim`):** Se ha elegido la variante `slim` basada en Debian frente a la imagen completa `python:3.12` (mucho más pesada) y frente a `python:3.12-alpine`. Aunque Alpine es algo más ligera en disco, utiliza `musl libc` en lugar de `glibc`. Las dependencias actuales con código nativo (`psycopg2-binary` o `pydantic-core`) publican *wheels* precompilados también para `musl` (`musllinux`), pero no todo el ecosistema lo hace: cualquier dependencia futura que solo ofrezca *wheels* `manylinux` obligaría a compilarla desde código fuente, añadiendo compiladores a la etapa de construcción y complicando la reproducibilidad. Además, `musl` difiere de `glibc` en aspectos como la resolución DNS o el asignador de memoria, lo que puede provocar diferencias de comportamiento y rendimiento. `python:3.12-slim` ofrece un tamaño contenido con la compatibilidad de `glibc`, y la diferencia de tamaño frente a Alpine se reduce una vez instaladas las dependencias.
- **Optimización de la caché de capas:** En la etapa de compilación se copia primero `requirements.txt` y se ejecutan las instalaciones antes de copiar el código fuente `app/`. Así, los cambios frecuentes en la lógica de la aplicación no invalidan la capa de dependencias.
- **Principio de mínimo privilegio (usuario no root):** Se crea explícitamente un grupo y un usuario sin privilegios (`appgroup` y `appuser`) con identificador numérico fijo (`10001:10001`) y se cambia el contexto de ejecución con `USER 10001:10001`. De este modo el proceso `uvicorn` nunca se ejecuta como `root`. Además, el usuario se crea sin directorio personal (`--no-create-home`) y sin *shell* de inicio de sesión (`/usr/sbin/nologin`), ya que el proceso no los necesita.
- **Variables de entorno de Python:** La etapa de ejecución define `PYTHONUNBUFFERED=1`, para que los *logs* se emitan sin búfer y aparezcan al instante en `docker logs`, y `PYTHONDONTWRITEBYTECODE=1`, para no generar archivos `.pyc` en tiempo de ejecución.
- **Exposición de puertos y arranque:** Cada imagen documenta su puerto (`EXPOSE 8000` en `catalog_service` y `EXPOSE 8001` en `tracker_service`) y arranca `uvicorn` en formato *exec* escuchando en `0.0.0.0` para recibir tráfico dentro de la red de contenedores.

---

## 8. Entorno local y orquestación (Docker Compose)

El archivo `compose.yaml` permite desplegar el ecosistema completo de `VaporShelf` de forma reproducible mediante un único comando. El clúster local está formado por **5 contenedores**:

| Servicio | Imagen / construcción | Puertos expuestos (*host:contenedor*) | Persistencia / función |
| :--- | :--- | :--- | :--- |
| `catalog_service` | Build local (`./catalog_service`) | `8000:8000` | API REST de catálogo, permisos y generación de URLs S3. |
| `tracker_service` | Build local (`./tracker_service`) | `8001:8001` | API REST de seguimiento de lectura multiusuario. |
| `postgres` | `postgres:16-alpine` | *Solo red interna (`5432`)* | Almacenamiento relacional de metadatos y solicitudes (`postgres_data`). |
| `redis` | `redis:7-alpine` | *Solo red interna (`6379`)* | Almacenamiento rápido del progreso de lectura con AOF (`redis_data`). |
| `minio` | `chrislusf/seaweedfs:4.55` (fijada por digest) | `9000:9000` (S3) | Almacenamiento de objetos compatible con S3 con autenticación obligatoria (`minio_data`). |

### Aislamiento de red, volúmenes y arranque ordenado
- **Red virtual aislada (`vaporshelf_net`):** Todos los servicios se comunican a través de una red `bridge` dedicada utilizando resolución DNS interna por nombre de servicio (`postgres`, `redis`, `minio`). Por seguridad, ni PostgreSQL ni Redis exponen puertos al equipo anfitrión.
- **Volúmenes persistentes gestionados:** Se definen tres volúmenes nominados (`postgres_data`, `redis_data` y `minio_data`) para garantizar la durabilidad de los datos al reiniciar o recrear los contenedores. En el caso de Redis, se activa explícitamente la persistencia *Append-Only File* (`redis-server --appendonly yes`).
- **Comprobaciones de salud (*healthchecks*):** Tanto PostgreSQL (`pg_isready`), como Redis (`redis-cli ping`) y SeaweedFS (comprobación HTTP/TCP en el puerto `9000`) incorporan *healthchecks*. Los microservicios declaran `depends_on` con `condition: service_healthy` para evitar fallos de arranque por condiciones de carrera; `tracker_service` depende además de `catalog_service`, al que consulta antes de registrar progreso. A su vez, `catalog_service` y `tracker_service` disponen de su propio *healthcheck* sobre `GET /health`, ejecutado con el intérprete de Python de la imagen (la variante `slim` no incluye `curl` ni `wget`), de modo que solo se consideran `healthy` cuando `uvicorn` ya acepta peticiones.

### Variables de entorno (`.env.example`)
Las credenciales y parámetros de configuración no se incrustan en el código ni en `compose.yaml`. El repositorio incluye una plantilla `.env.example` sin secretos reales; el archivo real `.env` está excluido del control de versiones mediante `.gitignore`.

| Variable | Descripción | Valor de ejemplo (`.env.example`) |
| :--- | :--- | :--- |
| `POSTGRES_USER` | Usuario de la base de datos PostgreSQL. | `vaporshelf` |
| `POSTGRES_PASSWORD` | Contraseña local de PostgreSQL. | `changeme_local_only` |
| `POSTGRES_DB` | Nombre de la base de datos de catálogo. | `vaporshelf_db` |
| `REDIS_HOST` | *Hostname* interno del servicio Redis. | `redis` |
| `REDIS_PORT` | Puerto de conexión a Redis. | `6379` |
| `MINIO_ROOT_USER` | Clave de acceso (*Access Key*) del almacenamiento S3, registrada como identidad en SeaweedFS y usada por `catalog_service`. | `minioadmin` |
| `MINIO_ROOT_PASSWORD` | Clave secreta (*Secret Key*) del almacenamiento S3, registrada como identidad en SeaweedFS y usada por `catalog_service`. | `changeme_minio_local` |
| `MINIO_BUCKET` | Nombre del *bucket* S3 para los documentos. | `vaporshelf-docs` |

---

## 9. Guía de ejecución y verificación local

### Prerrequisitos
- **Docker** y **Docker Compose** (v2) instalados en el equipo.

### 1. Preparar las variables de entorno
Copia la plantilla de entorno antes del primer arranque:

```bash
cp .env.example .env
```

### 2. Levantar todo el sistema con un único comando
Construye las imágenes de los microservicios y arranca los 5 contenedores en segundo plano:

```bash
docker compose up --build -d
```

Comprueba que todos los contenedores se encuentran activos y en estado `healthy`:

```bash
docker compose ps
```

### 3. Verificar los servicios en ejecución
Una vez levantado el entorno, puedes acceder a:
- **Documentación Swagger de `catalog_service`:** `http://localhost:8000/docs`
- **Documentación Swagger de `tracker_service`:** `http://localhost:8001/docs`

Comprobación rápida de salud desde la terminal:

```bash
curl -s http://localhost:8000/health
curl -s http://localhost:8001/health
```

Ambos deben responder `{"status":"ok"}`.

### 4. Validar linters y pruebas en local
- **Validación de los `Dockerfile` con Hadolint:**
  ```bash
  docker run --rm -i hadolint/hadolint < catalog_service/Dockerfile && echo "catalog OK"
  docker run --rm -i hadolint/hadolint < tracker_service/Dockerfile && echo "tracker OK"
  ```
- **Validación de código Python (Ruff) y pruebas unitarias (Pytest) en entorno aislado Python 3.12:**
  Para garantizar paridad exacta con el entorno de producción y el *runner* de GitHub Actions —y evitar incompatibilidades con otras versiones de Python instaladas en el sistema anfitrión—, se pueden ejecutar mediante un contenedor desechable `python:3.12-slim`:
  ```bash
  docker run --rm \
    -e PYTHONDONTWRITEBYTECODE=1 \
    -v "$(pwd):/workspace" \
    -w /workspace \
    python:3.12-slim sh -c "
      pip install --no-cache-dir -q -r catalog_service/requirements-dev.txt -r tracker_service/requirements-dev.txt && \
      ruff check --no-cache catalog_service tracker_service && \
      (cd catalog_service && PYTHONPATH=. pytest -p no:cacheprovider tests/unit) && \
      (cd tracker_service && PYTHONPATH=. pytest -p no:cacheprovider tests/unit)
    "
  ```

### 5. Detener el entorno
- Para detener y eliminar los contenedores **conservando los datos** en los volúmenes persistentes:
  ```bash
  docker compose down
  ```
- Para detener el entorno y **eliminar también los volúmenes** (reinicio limpio):
  ```bash
  docker compose down -v
  ```

---

## 10. Integración continua (CI) y registro de contenedores (GHCR)

El flujo de trabajo `.github/workflows/ci.yml` (`CI - Build, Test and Publish`) automatiza la verificación de calidad, la ejecución de pruebas y la publicación de imágenes ante cada evento `push` o `pull_request` dirigido a la rama `main`. Opera bajo el principio de permisos mínimos: todos los *jobs* tienen únicamente `contents: read`, y solo `build-and-push` recibe además `packages: write` para publicar en GHCR.

### Fases del *pipeline*

1. **`lint` (análisis estático):**
   - Ejecuta **Ruff** (`astral-sh/ruff-action@v1`, fijado a la versión `0.6.9` de `requirements-dev.txt`) sobre todo el código Python del repositorio para comprobar estilo, orden de importaciones y errores sintácticos. Las reglas se definen en `ruff.toml`, compartido por la CI y la validación local.
   - Ejecuta **Hadolint** (`hadolint/hadolint-action@v3.1.0`) sobre `catalog_service/Dockerfile` y `tracker_service/Dockerfile` para garantizar las buenas prácticas de contenerización.
2. **`unit-tests` (pruebas unitarias, depende de `lint`):**
   - Configura Python 3.12 y ejecuta `pytest tests/unit` en ambos microservicios sin dependencias de red ni bases de datos:
     - `catalog_service`: valida la normalización y filtrado de extensiones de archivo (`pdf`, `epub`, rechazo de `exe`), la matriz de control de acceso (documentos públicos, propietarios, usuarios no autorizados y usuarios aprobados) y las reglas de las solicitudes de acceso (rechazo sobre documentos públicos o propios y conflicto ante solicitudes pendientes o aprobadas).
     - `tracker_service`: valida el cálculo del porcentaje de lectura, el rechazo de rangos de páginas inválidos, la construcción de claves en Redis (`progress:{user_id}:{doc_id}`) y la traducción de las respuestas de `catalog_service` (documento inexistente, acceso denegado o respuesta inesperada).
3. **`integration-tests` (pruebas de integración, depende de `unit-tests`):**
   - Levanta instancias reales de **PostgreSQL 16**, **Redis 7** y **SeaweedFS (S3)** en el *runner* y ejecuta `pytest tests/integration`:
     - `catalog_service`: comprueba `/health` y ejercita el flujo completo de un documento privado (creación en PostgreSQL, denegación `403` a un tercero, creación de solicitud de acceso, aprobación por el propietario y obtención del enlace de descarga S3), verifica que la descarga exige URL prefirmada y cubre las reglas de las solicitudes de acceso (duplicados, listado por el propietario, reapertura tras denegación y revocación), además de los códigos de error (`400` por tipo de archivo no admitido, `404` por documento o solicitud inexistente y `403` cuando quien decide no es el propietario).
     - `tracker_service`: comprueba `/health` y valida la persistencia y el aislamiento de sesiones de lectura concurrentes para distintos usuarios sobre un mismo documento en Redis, así como el rechazo de progreso sobre documentos inexistentes (`404`), sin acceso (`403`) o con el catálogo caído (`503`), y los errores propios del servicio (`400` por páginas incoherentes y `404` por progreso inexistente). En estas pruebas Redis es real y `catalog_service` se sustituye por un transporte simulado (`httpx.MockTransport`), de modo que el *job* no necesita levantar el catálogo.
4. **`build` (construcción en *Pull Requests*, depende de `integration-tests`):**
   - Se ejecuta solo en eventos `pull_request` y construye las imágenes de ambos microservicios sin publicarlas, de modo que un `Dockerfile` roto se detecta antes de fusionar en `main`.
5. **`build-and-push` (empaquetado y publicación, depende de `integration-tests`):**
   - Se ejecuta **exclusivamente** cuando el evento es un `push` sobre `refs/heads/main` (es decir, tras fusionar una *Pull Request* validada; nunca publica imágenes desde ramas en revisión).
   - Inicia sesión en **GitHub Container Registry (`ghcr.io`)** mediante `GITHUB_TOKEN`, construye las imágenes de producción de ambos microservicios y las publica con doble etiquetado: el *hash* inmutable del *commit* (`${{ github.sha }}`) para trazabilidad exacta y la etiqueta `latest`.

### Artefactos publicados en GHCR
Una vez completado el *pipeline* en `main`, las imágenes quedan disponibles en el registro de contenedores bajo el espacio de nombres del repositorio (en minúsculas):
- `ghcr.io/<usuario>/vaporshelf-catalog:<sha>` y `:latest`
- `ghcr.io/<usuario>/vaporshelf-tracker:<sha>` y `:latest`

---

## 11. Decisiones técnicas y particularidades del proyecto

Durante la implementación del entorno *Cloud Native* y el *pipeline* de CI se tomaron varias decisiones prácticas que conviene tener en cuenta al revisar los archivos de infraestructura:

1. **Uso de SeaweedFS bajo el nombre de servicio y variables `minio`:**
   Aunque en `compose.yaml`, `.env.example` y el código del microservicio `catalog_service` se conservan el nombre de servicio `minio`, el volumen `minio_data` y las variables `MINIO_*`, el contenedor ejecuta en realidad **`chrislusf/seaweedfs`** (versión `4.55`, fijada por etiqueta y *digest* tanto en `compose.yaml` como en `ci.yml` para que el entorno sea inmutable y reproducible) con el *gateway* S3 activado (`-filer -s3 -s3.port=9000`). Esta sustitución responde a los problemas de disponibilidad y restricciones de las imágenes oficiales recientes de MinIO en Docker Hub. Gracias a que SeaweedFS implementa la API estándar de Amazon S3, el reemplazo es completamente transparente para la aplicación y permite mantener intactos los contratos de configuración y nombres internos del proyecto.
2. **Parámetros de red y *healthcheck* de SeaweedFS (`-ip.bind=0.0.0.0` y `127.0.0.1`):**
   SeaweedFS se arranca con `-ip.bind=0.0.0.0` para aceptar conexiones desde el resto de contenedores de `vaporshelf_net` (y no solo desde su propia interfaz *loopback*). Además, su *healthcheck* apunta explícitamente a `127.0.0.1:9000` en lugar de `localhost:9000` para evitar fallos intermitentes por resolución IPv6 dentro del contenedor. De igual forma, `catalog_service` diferencia entre `MINIO_ENDPOINT` (`minio:9000`, para comunicación interna entre contenedores) y `MINIO_PUBLIC_URL` (`http://localhost:9000`, para generar enlaces accesibles desde el navegador del usuario).
3. **UID y GID numéricos (`10001:10001`) en los `Dockerfile`:**
   En lugar de finalizar con `USER appuser`, ambos `Dockerfile` fijan el identificador numérico `USER 10001:10001`. Esto resuelve la regla **`DL3066`** de Hadolint y garantiza compatibilidad directa con políticas de seguridad estrictas en Kubernetes (`runAsNonRoot: true`), donde el planificador necesita comprobar numéricamente que el proceso no es `root` (`0`) antes de arrancar el contenedor. El valor `10001` evita colisiones con UIDs bajos preexistentes en imágenes base.
4. **Arranque de SeaweedFS en un paso `docker run` dentro de `ci.yml`:**
   En el trabajo `integration-tests` de GitHub Actions, PostgreSQL y Redis se declaran en el bloque `services:`, mientras que SeaweedFS se lanza en un paso previo mediante `docker run -d` acompañado de un bucle de espera activa sobre `http://127.0.0.1:9000/`. Esto se debe a que el bloque `services:` de GitHub Actions no soporta la directiva `command:` ni montar archivos del repositorio, ambos imprescindibles para arrancar SeaweedFS con el mismo `seaweedfs/entrypoint.sh` (y, por tanto, con la misma autenticación S3) que en el entorno local.
5. **Normalización a minúsculas del propietario para GHCR:**
   En `build-and-push` se incluye un paso previo (`owner=${GITHUB_REPOSITORY_OWNER,,}`) porque GitHub Container Registry rechaza cualquier nombre de imagen que contenga letras mayúsculas en el nombre de usuario u organización.
6. **Validación local en contenedor `python:3.12-slim`:**
   Las dependencias fijadas en `requirements.txt` (como `psycopg2-binary==2.9.9`) están orientadas a **Python 3.12**. En equipos anfitriones con versiones más recientes del intérprete (por ejemplo, Python 3.14), `pip` intenta compilar dichas librerías desde fuente y falla si no dispone de cabeceras del sistema como `pg_config`. Ejecutar `ruff` y `pytest` mediante un contenedor desechable `python:3.12-slim` garantiza reproducibilidad total sin contaminar el sistema operativo ni el árbol de trabajo con cachés propiedad de `root`.
7. **Autenticación S3 en SeaweedFS y URLs prefirmadas:**
   Sin un archivo de identidades, SeaweedFS acepta peticiones S3 anónimas, por lo que cualquiera con acceso al puerto `9000` podría leer o escribir documentos privados. Por ello, el servicio `minio` sustituye el *entrypoint* de la imagen por `seaweedfs/entrypoint.sh`, que genera en cada arranque (en `/tmp`, fuera del volumen de datos) la configuración de identidades a partir de `MINIO_ROOT_USER` y `MINIO_ROOT_PASSWORD`, y aborta si no están definidas. Como consecuencia, `catalog_service` entrega URLs prefirmadas con caducidad de 15 minutos en lugar de rutas directas al *bucket*. Puesto que la firma SigV4 incluye el *host*, los enlaces se firman contra `MINIO_PUBLIC_URL` (el *host* que usará el navegador) y no contra el *endpoint* interno `minio:9000`. Además, el puerto `8888` del *Filer* ya no se publica en el anfitrión, ya que su API HTTP da acceso a los archivos sin aplicar la autenticación S3.
8. **Tamaño de volumen de SeaweedFS (`-master.volumeSizeLimitMB=1024` y `-volume.max=0`):**
   SeaweedFS reserva varios volúmenes por cada *bucket* (colección). Con el tamaño por defecto de 30 GB, un único nodo solo dispone de unos pocos huecos de volumen, que se agotan en cuanto existen dos *buckets*; a partir de ahí falla la escritura de nuevos datos (`No writable volumes and no free volumes left`). Por ello, `seaweedfs/entrypoint.sh` limita cada volumen a 1 GB y deja que el número máximo de volúmenes se calcule automáticamente según el espacio libre del disco (`-volume.max=0`).
9. **Comunicación síncrona entre microservicios (`tracker_service` → `catalog_service`):**
   En lugar de replicar documentos o permisos en Redis, `tracker_service` consulta al catálogo en cada actualización de progreso reutilizando el *endpoint* público `GET /documents/{document_id}?user_id={user_id}`, cuyos códigos `200`, `403` y `404` ya expresan si el usuario puede acceder al documento. Así no se amplía la API ni se duplica la lógica de control de acceso. El cliente HTTP (`httpx`) es compartido, para reutilizar conexiones, y tiene un *timeout* (`CATALOG_TIMEOUT_SECONDS`, 3 s por defecto) para que una caída del catálogo se traduzca en un `503` inmediato en lugar de bloquear las peticiones. La consulta del progreso propio (`GET`) no se valida contra el catálogo para no añadir latencia a la lectura.

---

## 12. Infraestructura como código con Terraform (Hito 3)

### Proveedor elegido: nube privada propia sobre Docker

El hito admite una nube pública o una **nube privada propia**. Se ha optado por la segunda: el "proveedor" es el motor Docker del anfitrión, que Terraform gobierna a través de su API con el proveedor oficial de la comunidad [`kreuzwerker/docker`](https://registry.terraform.io/providers/kreuzwerker/docker/latest) (`~> 4.2.0`, el mismo del Seminario 3). Así no se depende de cuentas, tarjetas ni créditos para aprovisionar, y toda la infraestructura reside en el equipo del alumno. El diseño por módulos (red, cómputo y persistencia) permite sustituir el proveedor por uno de nube pública en los siguientes hitos reescribiendo solo el interior de cada módulo.

### Estructura del código (`infra/`)

| Archivo / módulo | Contenido |
| --- | --- |
| `providers.tf` | Versión de Terraform y del proveedor; backend remoto `pg`. |
| `variables.tf` | Variables de entrada; las secretas (`postgres_password`, `s3_secret_key`) están marcadas como `sensitive` y sin valor por defecto. |
| `main.tf` | Composición de los tres módulos. |
| `outputs.tf` | Redes creadas y URLs de los servicios. |
| `modules/network` | **Capa de red.** |
| `modules/compute` | **Capa de cómputo.** |
| `modules/database` | **Capa de persistencia.** |
| `bootstrap/` | Servidor PostgreSQL que almacena el estado remoto (se crea una vez, con estado local, porque no puede guardarse en el backend que él mismo crea). |

**Capa de red.** Se definen dos redes `bridge` que actúan como subredes de una VPC:

| Recurso | Rango | Equivalencia |
| --- | --- | --- |
| `vaporshelf-public` | `10.10.1.0/24`, puerta de enlace `10.10.1.1` | Subred pública con ruta por defecto al exterior. |
| `vaporshelf-private` | `10.10.2.0/24`, `internal = true` | Subred privada **sin ruta por defecto**: ni sale ni es alcanzable desde fuera (como una subred privada sin NAT). |

Docker no ofrece tablas de rutas como recurso independiente; el enrutamiento se declara en cada red: la pública recibe una ruta por defecto hacia el anfitrión y la privada (`internal = true`) carece de ella. Los **grupos de seguridad** se implementan con el mismo criterio de mínimo privilegio:

- PostgreSQL y Redis solo están conectados a la subred privada y **no publican ningún puerto**: solo los contenedores de cómputo, conectados a ambas subredes, pueden alcanzarlos.
- Solo se publican los puertos de las APIs (`8000`, `8001`) y el *endpoint* S3 (`9000`, necesario para las URLs prefirmadas), y únicamente en la IP de administración `127.0.0.1` (variable `admin_ip`), nunca en todas las interfaces.

**Capa de cómputo.** `catalog_service` y `tracker_service` se construyen desde los `Dockerfile` de producción del Hito 2 (usuario no root, multietapa) y se ejecutan con límite de memoria. Una huella SHA-1 del código (`app/`, `Dockerfile`, `requirements.txt`) fuerza la reconstrucción de la imagen cuando el código cambia.

**Capa de persistencia.** PostgreSQL 16, Redis 7 (AOF) y SeaweedFS (S3, misma versión fijada por *digest* que en `compose.yaml`) guardan sus datos en **volúmenes gestionados** (`docker_volume`), que sobreviven a la recreación de los contenedores.

### Estado remoto y aislamiento de secretos

- **Backend remoto `pg`:** el estado se guarda en PostgreSQL (`vaporshelf-tfstate`, solo escucha en `127.0.0.1:5433`) en lugar de en un `terraform.tfstate` local. El backend `pg` **bloquea el estado** con *advisory locks* de PostgreSQL mientras dura cada operación, evitando condiciones de carrera entre ejecuciones concurrentes.
- **Secretos fuera de Git:** las contraseñas se declaran como variables `sensitive` y se proporcionan en `terraform.tfvars`; la cadena de conexión del backend va en `backend.hcl`. Ambos están en `.gitignore` (junto a `*.tfstate` y `.terraform/`) y solo se versionan las plantillas `*.example`. El archivo `.terraform.lock.hcl` sí se versiona para fijar la versión exacta del proveedor.

### Reproducción

Requiere Terraform ≥ 1.6 (se ha usado la versión 1.17.3, también disponible como imagen oficial `hashicorp/terraform:1.17.3`) y acceso al *daemon* de Docker del anfitrión:

```bash
cd infra
cp bootstrap/terraform.tfvars.example bootstrap/terraform.tfvars   # editar la contraseña
cp terraform.tfvars.example terraform.tfvars                         # editar los secretos
terraform -chdir=bootstrap init && terraform -chdir=bootstrap apply  # estado remoto
cp backend.hcl.example backend.hcl                                   # poner la contraseña del estado
terraform init -backend-config=backend.hcl
terraform apply
```

### Experimento del patrón *Reconciler*

**1. Estado deseado.** `terraform apply` crea los 15 recursos (2 redes, 3 volúmenes, 5 imágenes y 5 contenedores). Justo después, `terraform plan -detailed-exitcode` confirma que el estado real coincide con el código.

```text
Plan: 15 to add, 0 to change, 0 to destroy.
...
Apply complete! Resources: 15 added, 0 changed, 0 destroyed.

$ docker network inspect (redes del proyecto)
vaporshelf-public internal=false subnet=10.10.1.0/24
vaporshelf-private internal=true subnet=10.10.2.0/24

$ curl http://127.0.0.1:8000/health
{"status":"ok"}
$ curl http://127.0.0.1:8001/health
{"status":"ok"}

$ terraform plan -detailed-exitcode
No changes. Your infrastructure matches the configuration.
```

![Estado deseado](assets/hito3/01-estado-deseado.png)

**2. Inducción de *drift*.** Desde la CLI del proveedor se elimina manualmente una instancia de cómputo, simulando una intervención fuera de Terraform:

```text
$ docker rm -f vaporshelf-tracker
vaporshelf-tracker

$ docker ps (después)
vaporshelf-seaweedfs
vaporshelf-catalog
vaporshelf-postgres
vaporshelf-redis
vaporshelf-tfstate
```

![Inducción de drift](assets/hito3/02-drift.png)

**3. Fase de observación.** `terraform plan` refresca el estado real, lo compara con el código y detecta exactamente la discrepancia: falta el contenedor del *tracker*. El código de salida `2` de `-detailed-exitcode` indica que hay deriva (será la base de la auditoría automática del Hito 4).

```text
  # module.compute.docker_container.tracker will be created
  + resource "docker_container" "tracker" {
      ...
Plan: 1 to add, 0 to change, 0 to destroy.
Código de salida de plan: 2 (2 = deriva detectada)
```

![Observación](assets/hito3/03-observacion.png)

**4. Fase de reconciliación.** `terraform apply` vuelve a crear solo el recurso desviado y deja intacto el resto. Un nuevo `plan` confirma que el sistema ha convergido al estado declarado:

```text
Plan: 1 to add, 0 to change, 0 to destroy.
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.

$ terraform plan -detailed-exitcode
No changes. Your infrastructure matches the configuration.
Código de salida: 0 (0 = sin cambios)
```

![Reconciliación](assets/hito3/04-reconciliacion.png)

### Verificación de apagado (*teardown*)

`terraform destroy` elimina los 15 recursos y el estado queda vacío. Solo permanece el servidor del estado remoto (`vaporshelf-tfstate`), que se conserva deliberadamente para no perder el historial del estado; los contenedores `vaporshelf-main-*` que aparecen detenidos pertenecen al entorno de Docker Compose del Hito 2 y no los gestiona Terraform.

```text
Plan: 0 to add, 0 to change, 15 to destroy.
...
Destroy complete! Resources: 15 destroyed.

$ terraform state list
(vacío)
```

![Teardown](assets/hito3/05-teardown.png)

Al ser una nube privada en el equipo del alumno no hay coste por uso, pero el *teardown* libera igualmente CPU, memoria y puertos del anfitrión al terminar cada sesión.

