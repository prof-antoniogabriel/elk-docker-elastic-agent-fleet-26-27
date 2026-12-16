# Anexo histórico v1 · ELK con Elastic Agent

> Archivo histórico del diseño anterior, fuera del itinerario docente actual.
> Las guías de las prácticas comienzan en el [README](../../README.md).

**Módulo:** Incidentes de Ciberseguridad · **Licencia:** Basic · **Versión de referencia:** Elastic Stack 9.5.7

## Objetivos

Preparar la infraestructura de monitorización que se utilizará en los cinco laboratorios posteriores de detección de incidentes. Al finalizar esta práctica, el alumno será capaz de desplegar Fleet Server, crear políticas, registrar un agente integrado dentro de un contenedor, comprobar la recepción de eventos y conservar la identidad del agente tras recrear el contenedor.

Esta práctica es exclusivamente de preparación (LAB00). No se desarrollan todavía reglas de detección ni se simulan ataques. Nginx se utiliza únicamente para validar la infraestructura.

## 1. Fleet Server y Elastic Agent

Fleet es la aplicación de Kibana que permite administrar Elastic Agents de forma centralizada. Fleet Server es el servicio que distribuye las políticas a los agentes y recibe su estado. Las integraciones definen los datos que debe recopilar cada agente. Los agentes envían la telemetría directamente a Elasticsearch, no a través de Fleet Server.

### 1.1. Arquitectura del laboratorio

```mermaid
flowchart TD
  K[Kibana / Fleet] --> E[(Elasticsearch)]
  F[Fleet Server] <--> E
  subgraph L[Contenedor de laboratorio]
    A[Aplicación] -->|Logs locales| G[Elastic Agent]
    G --- V[(Volumen de estado propio)]
  end
  G <-->|Políticas y estado: 8220 HTTPS| F
  G -->|Telemetría: 9200 HTTPS| E
```

El SOC central y cada laboratorio se despliegan con proyectos Compose independientes sobre el mismo Docker Engine. Una red Docker externa común, `elastic-lab-net`, permite resolver `es01` y `fleet-server` por DNS. Cada aplicación incorpora su propio Elastic Agent y su propio volumen de estado. Fleet Server no recoge logs de las aplicaciones ni necesita acceso al socket Docker.

Esta es una arquitectura didáctica, no un diseño recomendado de producción con aplicaciones vulnerables en la red del SIEM. Usar un anfitrión o VM de laboratorio por alumno/grupo, no un servidor de producción. La red compartida permite comunicaciones entre sus miembros: no equivale a segmentación fuerte. No conectar laboratorios vulnerables a Internet ni publicar puertos en interfaces externas sin control.

### 1.2. Limitaciones del enfoque

- Elastic Agent dentro de un contenedor puede recoger los archivos de log a los que tenga acceso, métricas compatibles y cambios de archivos locales mediante FIM, previa validación.
- Un contenedor Docker no es una máquina virtual: comparte el kernel del anfitrión. No se presupone que disponga de systemd, journald, syslog ni auditd. La integración System no genera estos logs por sí sola.
- No se instala Elastic Defend dentro de estos contenedores ordinarios ni se da por hecho que la auditoría del kernel esté aislada por contenedor. Defend for Containers ya no está soportado desde 9.0. Si se desea un EDR completo, se necesita un endpoint Linux compatible, preferiblemente una VM separada.
- No se otorga `privileged: true`, no se monta `/var/run/docker.sock`, `/proc` del anfitrión ni `/hostfs`. Un agente local no puede observar automáticamente eventos del Docker Engine ni el tráfico de otros contenedores.
- Nginx y Elastic Agent son dos procesos en un mismo contenedor, decisión deliberada para simplificar el curso. En producción es habitual separar responsabilidades. El script común supervisará ambos procesos.

## 2. Preparación del SOC central

### 2.1. Estructura de ficheros

```text
ud02-fleet/
├── docs/ANEXO_REFERENCIA_DETALLADA.md
├── .gitignore
├── soc/
│   ├── compose.yml
│   ├── .env.example
│   ├── scripts/setup-certs.sh
│   ├── shared/            # CA pública exportada
│   └── fleet-tls/         # Certificado y clave de Fleet Server
└── lab00/
    ├── compose.yml
    ├── .env.example
    ├── Dockerfile
    ├── start-lab.sh
    ├── nginx.conf
    └── index.html
```

Los archivos completos se proporcionan junto a esta guía. Ejecutar los comandos desde el directorio indicado.

### 2.2. Requisitos y migración desde Beats

Se presupone Docker Engine y Compose v2 en Ubuntu, espacio en disco suficiente y acceso a los registros de imágenes y paquetes necesarios (`docker.elastic.co`, `epr.elastic.co`, `artifacts.elastic.co` y repositorios UBI para construir el ejemplo). Comprobar:

```bash
docker version
docker compose version
df -h
free -h
sysctl vm.max_map_count
```

Consultar los requisitos de Elasticsearch para el kernel utilizado. Reservar memoria suficiente para Elasticsearch, Kibana, Fleet y cada agente; los límites de ejemplo (3 GiB y 2 GiB para ES y Kibana) son orientativos. No habilitar todos los datasets de métricas indiscriminadamente.

**Si ya existe el stack de prácticas anteriores:**

1. Hacer copia del Compose, `.env`, configuración Kibana y un snapshot de Elasticsearch si deben conservarse los datos.
2. Identificar proyecto y volúmenes con `docker compose ls`, `docker compose ps -a` y `docker volume ls`. Mantener el nombre del proyecto original (`docker compose -p NOMBRE ...` o `COMPOSE_PROJECT_NAME` en `.env`) si se reutilizan sus volúmenes `certs`, `esdata01` y `kibana-data`. Los comandos siguientes omiten `-p` por claridad.
3. Detener los servicios de Beats y el anterior `nginx-agent` si existen. Detener el antiguo Fleet Server al migrarlo; quitar su política/integraciones de monitorización innecesarias en la UI. Dar de baja el registro antiguo solo después de comprobar cuál es.
4. No ejecutar `docker compose down -v`. No borrar la CA ni los datos del clúster. No dejar dos Elasticsearch utilizando el mismo volumen. Si se adopta el Compose completo suministrado, detener primero el proyecto anterior y conservar sus volúmenes.
5. Mantener las contraseñas y las tres claves de cifrado de Kibana originales. La contraseña real del usuario `elastic` ya existente no cambia por modificar `.env`. Si hay configuración adicional de Kibana necesaria, trasladarla al nuevo Compose sin duplicar configuraciones de Fleet.

El ejemplo usa un volumen nuevo `fleet-state` para Fleet Server. No copia automáticamente el contenido de un antiguo volumen que montaba todo `/usr/share/elastic-agent`. Conservar ese volumen hasta verificar la migración. Si había Fleet operativo, revisar en Kibana el output, el host, la política y el registro existente antes de arrancar la instancia nueva.

### 2.3. Red Docker y variables de entorno

```bash
cd soc
docker network inspect elastic-lab-net >/dev/null 2>&1 || docker network create elastic-lab-net
cp .env.example .env
chmod 600 .env
```

Editar `.env`. Para una instalación nueva, generar contraseñas y claves independientes con `openssl rand -hex 32` (repetir para cada valor). Conservar las existentes si se migra un stack. Dejar inicialmente vacíos `FLEET_SERVER_POLICY_ID` y `FLEET_SERVER_SERVICE_TOKEN`.

La red externa no la elimina `docker compose down`. Evitar varios SOC centrales con los mismos nombres DNS en la misma red Docker. Si se personaliza `SOC_NETWORK`, utilizar el mismo valor en el SOC y los laboratorios.

### 2.4. Certificados y arranque de Elasticsearch

El servicio auxiliar `setup` del Compose genera una CA si no existe y los certificados de `es01`, `kibana` y `fleet-server` que falten. Conserva los ya existentes. No depende de que Elasticsearch esté en ejecución.

```bash
docker compose run --rm --no-deps setup
docker compose up -d es01
docker compose ps
```

Esperar a que `es01` esté `healthy`. Si hay errores, consultar `docker compose logs es01`. Los certificados deben incluir en sus SAN los nombres DNS utilizados y, para las pruebas locales, `localhost` y `127.0.0.1`. El script no modifica certificados existentes: si les falta un SAN, están caducados o no corresponden a su clave, corregirlos antes de continuar.

Comprobar el nodo (introducir la contraseña de `elastic` cuando curl la solicite):

```bash
docker compose exec es01 curl --cacert config/certs/ca/ca.crt \
  -u elastic https://es01:9200/_cluster/health?pretty
```

### 2.5. Configurar `kibana_system` y arrancar Kibana

En una instalación nueva, o cuando sea necesario sincronizar su contraseña, ejecutar el siguiente comando. Introducir la misma contraseña que se puso en `KIBANA_PASSWORD`. Python genera correctamente el JSON, incluso si contiene caracteres especiales, sin guardarlo en el historial:

```bash
python3 -c 'import getpass,json; print(json.dumps({"password":getpass.getpass("KIBANA_PASSWORD: ")}))' \
 | docker compose exec -T es01 sh -c 'curl --fail-with-body --silent --show-error \
 --cacert config/certs/ca/ca.crt -u "elastic:$ELASTIC_PASSWORD" \
 -H "Content-Type: application/json" -X POST \
 https://es01:9200/_security/user/kibana_system/_password --data-binary @-'
```

La respuesta esperada es `{}`. Después:

```bash
docker compose up -d kibana
docker compose logs --tail=80 kibana
```

Acceder a `https://localhost:5601` con el usuario `elastic` para la configuración inicial. Los puertos de Elasticsearch y Kibana se publican en loopback por defecto. Si se trabaja desde otro equipo, utilizar un túnel SSH autorizado, por ejemplo `ssh -L 5601:127.0.0.1:5601 usuario@IP_UBUNTU`, o configurar acceso TLS y firewall acordes a la red del aula. Para un puerto distinto, adaptar la URL. Confiar en la CA de laboratorio mediante el mecanismo correspondiente del navegador.

### 2.6. Exportar los certificados que necesita Fleet

Desde `soc/`:

```bash
mkdir -p shared fleet-tls
umask 077
docker compose exec -T es01 cat config/certs/ca/ca.crt > shared/ca.crt
docker compose exec -T es01 cat config/certs/fleet-server/fleet-server.crt > fleet-tls/fleet-server.crt
docker compose exec -T es01 cat config/certs/fleet-server/fleet-server.key > fleet-tls/fleet-server.key
chmod 644 shared/ca.crt fleet-tls/fleet-server.crt
chmod 600 fleet-tls/fleet-server.key
openssl x509 -in shared/ca.crt -noout -subject -dates
openssl verify -CAfile shared/ca.crt fleet-tls/fleet-server.crt
```

La CA pública se monta en los agentes en `/etc/elastic/certs/ca.crt`. La clave privada de la CA y las claves de Elasticsearch o Kibana no se entregan a las aplicaciones. Fleet Server recibe únicamente su propia clave y la CA pública. El volumen de certificados central reutilizado por ES/Kibana queda dentro del SOC de laboratorio; para producción conviene también separar sus montajes por servicio y custodiar la CA offline.

## 3. Activación y configuración de Fleet Server

### 3.1. Configuración de Fleet en Kibana

Acceder a **Management → Fleet → Settings**. Si Fleet pide inicializarse, hacerlo primero. Si las opciones están bloqueadas por la antigua configuración `xpack.fleet.*` de `kibana.yml`, retirarla o adaptarla y reiniciar Kibana. El Compose suministrado no preconfigura esas opciones: se gestionarán desde la interfaz.

| Apartado | Valor |
|---|---|
| Fleet Server hosts | `https://fleet-server:8220` |
| Default output · tipo | Elasticsearch |
| Default output · hosts | `https://es01:9200` |
| Default output | Usar para datos y monitorización |

En **Outputs → Default output → Advanced YAML configuration**, añadir:

```yaml
ssl.certificate_authorities:
  - /etc/elastic/certs/ca.crt
```

Esta ruta debe existir **dentro de cada agente**, no solo en Kibana. El Compose de Fleet Server y el de cada laboratorio montan la CA en esa misma ubicación. Alternativamente puede configurarse el PEM público en el campo de CA de la interfaz, si está disponible. No usar ambos métodos con configuraciones contradictorias. No desactivar la validación TLS.

Los nombres DNS internos funcionan porque todos los contenedores están en la misma red. Si en el futuro los agentes se despliegan en otro Docker Engine, habrá que configurar URLs alcanzables desde fuera de esta red, publicar los puertos necesarios y emitir certificados con SAN adecuados. `localhost` no permite que un contenedor alcance otro.

### 3.2. Política y token de Fleet Server

En **Fleet → Agents → Add Fleet Server**, utilizar la configuración avanzada o de producción (según la interfaz). Seleccionar o crear una política dedicada, por ejemplo `Fleet Server policy`, con la integración Fleet Server. Indicar la URL `https://fleet-server:8220`. Generar un service token y localizar el ID de la política en el comando de instalación que presenta Kibana. Si el asistente ofrece una URL o una CA adicional, utilizar los valores de este laboratorio.

Copiar únicamente el ID y el token en `soc/.env`:

```dotenv
FLEET_SERVER_POLICY_ID=ID_DE_LA_POLITICA
FLEET_SERVER_SERVICE_TOKEN=TOKEN_DE_SERVICIO
```

No ejecutar el comando de instalación Linux del asistente: se utiliza el contenedor oficial de Elastic Agent que activa Fleet Server mediante variables de entorno. El service token de Fleet Server es diferente del enrollment token de un agente de aplicación.

### 3.3. Arrancar Fleet Server

```bash
docker compose up -d fleet-server
docker compose ps
docker compose logs --tail=100 fleet-server
```

Comprobar HTTPS desde Elasticsearch, en la misma red:

```bash
docker compose exec es01 curl --fail --cacert config/certs/ca/ca.crt \
  https://fleet-server:8220/api/status
```

En **Fleet → Agents**, comprobar que Fleet Server aparece registrado y Healthy. Mantener su política dedicada; no añadirle Nginx, Docker o FIM. Los contenedores de aplicación no necesitan usuario `elastic` ni la contraseña de Kibana.

## 4. Creación de un contenedor con Elastic Agent integrado (LAB00)

### 4.1. Crear la política de Nginx

En **Fleet → Agent policies → Create agent policy**, crear una política:

| Parámetro | Valor |
|---|---|
| Name | `LAB00 - Nginx` |
| Namespace | `lab00` |
| System integration | Desactivada en este ejemplo, si el asistente la ofrece |
| Agent monitoring | Activado (logs y métricas del agente, no todas las del host) |

Desde la política, añadir la integración **Nginx** (la integración ECS convencional, no Nginx OpenTelemetry). Configurar:

| Dataset | Configuración |
|---|---|
| Access logs | `/var/log/nginx/access.log*` |
| Error logs | `/var/log/nginx/error.log*` |
| Stub status | Host `http://127.0.0.1:80`, ruta `/nginx_status` |
| Periodo de métricas | 30 s, si se desea reducir volumen |
| Namespace | `lab00`, heredado o indicado explícitamente |

Guardar la integración. Los nombres exactos de las opciones pueden variar con la versión del paquete. En el caso de las métricas, usar la separación host/ruta ofrecida por la UI (o URL completa si la interfaz solicita ese formato). El endpoint solo responde a peticiones locales del propio contenedor.

Desde **Fleet → Enrollment tokens** o **Add agent**, obtener un token de registro de `LAB00 - Nginx`. No reutilizar el token de Fleet Server. No ejecutar el comando `elastic-agent install` sugerido por la UI.

### 4.2. Imagen Docker y script reutilizable

El Dockerfile de LAB00 parte de la imagen oficial `elastic-agent` de la misma versión que Fleet Server (flavor servers). Desde 9.0 la imagen estándar utiliza UBI minimal, por eso se usa `microdnf` para añadir Nginx. El anfitrión puede seguir siendo Ubuntu: no es necesario que las imágenes de los contenedores usen la misma distribución.

```dockerfile
ARG STACK_VERSION=9.5.7
FROM docker.elastic.co/elastic-agent/elastic-agent:${STACK_VERSION}
USER root
RUN microdnf install -y nginx && microdnf clean all \
    && mkdir -p /var/log/nginx /usr/share/nginx/html /var/lib/elastic-agent \
    && touch /var/log/nginx/access.log /var/log/nginx/error.log \
    && chmod 644 /var/log/nginx/*.log
COPY nginx.conf /etc/nginx/nginx.conf
COPY index.html /usr/share/nginx/html/index.html
COPY start-lab.sh /usr/local/bin/start-lab.sh
RUN chmod 755 /usr/local/bin/start-lab.sh && nginx -t
WORKDIR /usr/share/elastic-agent
ENTRYPOINT ["/usr/local/bin/start-lab.sh"]
CMD ["nginx", "-g", "daemon off;"]
```

No se instala Elastic Agent al arrancar: ya viene incorporado en la imagen. Se utiliza `elastic-agent container`, diseñado para registrar y ejecutar el agente en un contenedor sin systemd. El script `start-lab.sh` arranca el agente y el proceso de aplicación recibido mediante `CMD`. Si uno termina, detiene el otro y finaliza el contenedor. `init: true` ayuda a gestionar señales y procesos hijos. Un agente puede permanecer ejecutándose pero estar Degraded; por eso sigue siendo necesario comprobar Fleet.

El script común completo está en `lab00/start-lab.sh`. Para aplicaciones futuras, reutilizar la imagen base oficial, instalar las dependencias de la aplicación en el Dockerfile y cambiar `CMD` al proceso que debe ejecutarse en primer plano. No iniciar con `systemctl`, ni descargar un agente nuevo en cada arranque. Si una aplicación requiere una imagen base distinta (por ejemplo Debian), habrá que adaptar y probar la incorporación del agente; no se presupone que este Dockerfile sirva sin cambios para cualquier imagen.

### 4.3. Despliegue del contenedor

Desde el directorio del laboratorio:

```bash
cd ../lab00
cp .env.example .env
chmod 600 .env
```

Editar `.env` y pegar el enrollment token de LAB00 en `FLEET_ENROLLMENT_TOKEN`. El Compose utiliza estas variables y montajes:

```yaml
environment:
  FLEET_ENROLL: "1"
  FLEET_URL: https://fleet-server:8220
  FLEET_ENROLLMENT_TOKEN: ${FLEET_ENROLLMENT_TOKEN}
  FLEET_CA: /etc/elastic/certs/ca.crt
  STATE_PATH: /var/lib/elastic-agent
  ELASTIC_AGENT_TAGS: lab00,nginx
volumes:
  - agent-data:/var/lib/elastic-agent
  - nginx-logs:/var/log/nginx
  - ../soc/shared/ca.crt:/etc/elastic/certs/ca.crt:ro
```

El primer volumen conserva identidad, credenciales y estado de los recolectores. El segundo conserva los logs de aplicación. El tercer montaje solo contiene la CA pública. No compartir `agent-data` entre contenedores. Si la imagen se ejecuta con otro usuario, el volumen debe ser escribible por ese usuario. En este ejemplo ambos servicios arrancan como root dentro de un contenedor no privilegiado y los workers de Nginx usan el usuario nginx.

```bash
docker compose up -d --build
docker compose ps
docker compose logs --tail=100 nginx-app
```

Comprobar que el agente se muestra Healthy en **Fleet → Agents**, con hostname `lab00-nginx`, política `LAB00 - Nginx` y las etiquetas correspondientes. Si no aparece, revisar el token, DNS, CA y accesibilidad a Fleet y Elasticsearch. No reiniciar Fleet Server como solución sistemática a problemas de un agente.

## 5. Validación de la infraestructura

### 5.1. Generar tráfico legítimo

Desde Ubuntu (puerto local 8080 por defecto):

```bash
curl -i http://localhost:8080/
for i in $(seq 1 30); do curl -fsS http://localhost:8080/ >/dev/null; done
```

Las peticiones permiten generar suficiente contenido para que un recolector con fingerprint mínimo de archivo pueda empezar a leerlo. No son un ataque. Comprobar dentro del contenedor:

```bash
docker compose exec nginx-app tail -n 5 /var/log/nginx/access.log
docker compose exec nginx-app elastic-agent status
docker compose exec nginx-app curl -fsS http://127.0.0.1/nginx_status
```

Si la imagen no dispone de curl, realizar la última comprobación mediante otro cliente HTTP instalado en la imagen o incorporarlo al Dockerfile. Revisar que el dataset de métricas tenga datos, además del endpoint accesible.

### 5.2. Comprobar los data streams

En **Stack Management → Index Management → Data Streams** o en Dev Tools:

```http
GET /_data_stream/logs-nginx.*-lab00
GET /_data_stream/metrics-nginx.*-lab00
```

Esperar los siguientes nombres cuando se hayan recibido documentos de cada dataset:

| Data stream | Contenido |
|---|---|
| `logs-nginx.access-lab00` | Accesos HTTP |
| `logs-nginx.error-lab00` | Errores de Nginx (si existen eventos) |
| `metrics-nginx.stubstatus-lab00` | Métricas de Nginx |

En **Discover**, crear/seleccionar un data view `logs-*` con `@timestamp` y consultar mediante KQL:

```text
event.dataset: "nginx.access" and data_stream.namespace: "lab00"
```

Añadir como columnas `@timestamp`, `agent.id`, `host.name`, `url.path` (o `url.original`), `http.response.status_code` y `source.address` o `source.ip`, según los eventos reales. Comprobar que hay respuestas 200 y que los eventos pertenecen al agente esperado. Para métricas usar el data view `metrics-*` y el dataset `nginx.stubstatus`. También pueden consultarse los dashboards de la integración.

En Dev Tools, obtener el ID del agente:

```http
GET logs-nginx.access-lab00/_search
{
  "size": 1,
  "sort": [{"@timestamp": "desc"}],
  "_source": ["agent.id", "host.name", "data_stream", "http.response.status_code"]
}
```

Guardar el valor de `agent.id` para la prueba siguiente.

### 5.3. Comprobar persistencia del agente

Reiniciar y, después, recrear realmente el contenedor:

```bash
docker compose restart nginx-app
docker compose up -d --force-recreate nginx-app
```

Comprobar de nuevo Fleet y generar peticiones HTTP. Repetir la consulta de Dev Tools, comprobando que hay eventos posteriores a la recreación y que `agent.id` coincide con el anterior. No debe aparecer un segundo agente por un reinicio o recreación normal. Conservar los volúmenes de estado y logs durante todos los laboratorios.

`docker compose down` conserva los volúmenes nombrados; `docker compose down -v` los elimina. No usar `-v` salvo para descartar intencionadamente todo el laboratorio. Si se elimina el agente de Fleet pero el token permanece válido, puede volver a registrarse al arrancar. Para retirar definitivamente un laboratorio, detenerlo, desenrolar su agente y revocar su token si ya no será utilizado.

### 5.4. Preparar Elastic Security

Acceder a **Security → Rules → Detection rules**. Inicializar el motor de detección si Kibana lo solicita, sin habilitar todavía reglas de ataque. Comprobar que el usuario que las gestionará tiene permisos sobre Elastic Security y sobre los data streams de su laboratorio; la identidad con la que se crea o actualiza una regla condiciona los permisos de ejecución.

Los índices de detección de las próximas prácticas serán data streams de Elastic Agent (por ejemplo `logs-nginx.access-lab01`), no los antiguos patrones `filebeat-*`, `auditbeat-*` o `packetbeat-*`. Si se reutilizan reglas anteriores, adaptar sus fuentes, consultas y agrupaciones a los campos ECS reales. Utilizar namespaces como organización de datos, no como sustituto de controles de acceso.

## 6. Plantilla para incorporar nuevos laboratorios

Cada laboratorio dispondrá de su propia carpeta, Dockerfile, Compose, política y namespace. Reutilizar `start-lab.sh`, la CA pública y la red externa. En cada proyecto cambiar el servicio, hostname, puerto publicado, namespace, etiquetas y enrollment token. Los volúmenes nombrados se separan por proyecto Compose; si se añaden varias aplicaciones al mismo proyecto, declarar un volumen diferente para cada agente. No compartir ni copiar el estado de LAB00.

Secuencia de incorporación:

1. Crear la política de Fleet y asignar las integraciones requeridas por el servicio.
2. Crear el Dockerfile con el servicio y el agente incorporado; preparar logs reales en archivos legibles por el agente.
3. Crear el Compose y su `.env` con el token específico de la política.
4. Conectar a la red externa existente, montar solo la CA pública y crear el volumen de estado propio.
5. Levantar el laboratorio y comprobar Fleet, Discover y la persistencia de la identidad.
6. Solo entonces diseñar la regla, generar la prueba controlada y evaluar el resultado.

Si el SOC es común a varios alumnos, separar las políticas, namespaces, hostnames y credenciales por alumno/grupo, limitar sus permisos y evitar colisiones de puertos. Para un entorno sencillo y aislado, mantener un SOC por anfitrión/VM de laboratorio.

## 7. Próximos cinco laboratorios de detección

Todos los escenarios se plantean con Basic y aplicaciones o servicios desplegados en Docker. Los detalles de cada regla y sus pruebas se desarrollarán en las guías sucesivas. LAB00 es la preparación y no forma parte de los cinco laboratorios de detección.

| Laboratorio | Contenedor objetivo | Telemetría y detecciones |
|---|---|---|
| LAB01. Reconocimiento y ataques web | Nginx + aplicación web de prueba (opcionalmente Juice Shop detrás de Nginx) | Logs HTTP; errores repetidos, rutas sospechosas, frecuencia de peticiones. KQL y Threshold. Distinguir intento de explotación de compromiso real; Nginx no registra normalmente cuerpos HTTP. |
| LAB02. Compromiso de credenciales | Contenedor Linux con OpenSSH y logging explícito a archivo mediante un proceso de syslog o logging propio de sshd | Fallos y accesos correctos con cuentas de laboratorio. System Auth si el formato es compatible; alternativamente Filestream + pipeline ECS. Threshold y EQL. |
| LAB03. Alteración de integridad y persistencia simulada | Contenedor Linux con aplicación web y directorios monitorizados | File Integrity Monitoring: modificación de contenido web, archivos de configuración y scripts/tareas inocuas de prueba. Detectar cambios, sin atribuirlos automáticamente a un usuario o confirmar persistencia. |
| LAB04. Comunicaciones sospechosas e IoC | Cliente HTTP de prueba + servidor HTTP/DNS de laboratorio, con agente local donde se generan logs | Logs de accesos y consultas, indicadores ficticios, conexiones periódicas y volúmenes observados. Indicator Match, ES|QL; opcionalmente Network Packet Capture dentro de su propio namespace si es viable y se valida sin privilegios amplios. |
| LAB05. Investigación integral de incidentes | Reutilizar varios contenedores de los laboratorios anteriores | Correlación de alertas, Timeline, triaje, investigación y Cases; reconstrucción de un incidente simulado con evidencias reales. |

No se incluyen EICAR/antimalware, aislamiento remoto ni detecciones de abuso del Docker Engine en este itinerario, porque un agente dentro de cada aplicación no proporciona esas fuentes ni capacidades de forma automática. Se reservarían para otra práctica con un endpoint/host o sensor dedicado. La telemetría de tráfico cifrado y de otras redes tampoco se supone visible desde un contenedor cualquiera.

## 8. Evidencia de la actividad

Mostrar al profesor directamente en Kibana:

- Fleet Server Healthy y su política dedicada.
- Agente Nginx Healthy, asociado a la política LAB00.
- Eventos HTTP y métricas de Nginx recibidos en Discover.
- Mismo `agent.id` y datos nuevos después de recrear el contenedor.
- Explicación breve de las diferencias entre Fleet Server, política, integración, token de servicio y token de registro.

No se pide todavía crear reglas de detección ni entregar una memoria extensa.

## 9. Diagnóstico de problemas frecuentes

| Síntoma | Comprobación |
|---|---|
| Error DNS / connection refused | Misma red externa, nombres `es01` y `fleet-server`, servicio en ejecución. |
| `x509: certificate signed by unknown authority` | CA pública correcta montada en la ruta común, output de Fleet configurado. |
| Error de nombre en certificado | SAN correspondiente al nombre DNS o IP usado; no desactivar TLS. |
| Error 401/403 | Service token de Fleet Server o enrollment token de la política; revisar permisos. |
| Fleet Healthy pero no hay accesos | Ruta y permisos de archivos, tráfico suficiente, namespace y ventana temporal. |
| No hay métricas stub_status | Endpoint local, ruta correcta y dataset activado. |
| Duplicados tras recrear | Verificar `STATE_PATH`, montaje del volumen e identidad; comprobar que no se ha cambiado el proyecto ni forzado el enrollment. |
| Fallo al construir Nginx | Verificar disponibilidad de la imagen y repositorios UBI; no cambiar de versión sin revisar compatibilidad. |
| Agente Degraded | Fleet → Agent → Logs; revisar también `docker compose exec nginx-app elastic-agent status` y logs bajo el directorio de estado. |

## Referencias oficiales

- [Elastic Agent en contenedores: imagen, comando container y persistencia](https://www.elastic.co/docs/reference/fleet/elastic-agent-container)
- [Variables de entorno del agente](https://www.elastic.co/docs/reference/fleet/agent-environment-variables)
- [Configuración TLS de Fleet](https://www.elastic.co/docs/reference/fleet/secure-connections)
- [Configuración de Fleet](https://www.elastic.co/docs/reference/fleet/fleet-settings)
- [Integración Nginx](https://www.elastic.co/docs/reference/integrations/nginx)
- [Integración File Integrity Monitoring](https://www.elastic.co/docs/reference/integrations/fim)
- [Custom Logs (Filestream)](https://www.elastic.co/docs/reference/integrations/filestream)
- [Cambios y deprecaciones de Elastic Security](https://www.elastic.co/docs/release-notes/security/deprecations)

**Nota de validación técnica:** los ficheros adjuntos son una plantilla nueva derivada de la guía anterior y de la documentación de la versión de referencia. Se ha revisado su sintaxis estática, pero no se ha ejecutado Docker ni validado el registro real contra el clúster del aula. La extensión de la imagen oficial para ejecutar Nginx junto al agente es una adaptación didáctica que debe probarse antes de distribuirla al alumnado. Las rutas de UI, el paquete disponible en UBI y las capacidades de las integraciones concretas deben verificarse durante LAB00.
