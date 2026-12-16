# UD02–06 · ELK con Fleet y Elastic Agent

**Objetivo:** preparar el SOC que se utilizará en las prácticas de Incidentes
de Ciberseguridad. El alumno configura Fleet, las integraciones, las reglas
y los casos desde Kibana, y ejecuta las pruebas manualmente.

## Antes de empezar

- Docker con Compose v2, curl y OpenSSL en el anfitrión.
- Memoria para Elasticsearch (3 GiB), Kibana (2 GiB), Fleet Server y los agentes.
- Acceso a Internet para descargar imágenes e integraciones.

Esta guía realiza la preparación inicial. Ejecutar sus comandos desde la raíz
del proyecto en el anfitrión.

## 1. Preparar las variables

Copiar la [plantilla del SOC](.env.example):

~~~bash
cp .env.example .env
chmod 600 .env
~~~

Generar cinco valores independientes, ejecutando una vez por valor:

~~~bash
openssl rand -hex 32
~~~

Editar .env y completar:

| Variable | Contenido |
| --- | --- |
| ELASTIC_PASSWORD | Contraseña del administrador elastic |
| KIBANA_PASSWORD | Contraseña interna de kibana_system |
| ENCRYPTEDSAVEDOBJECTS_ENCRYPTIONKEY | Clave de cifrado de objetos guardados |
| SECURITY_ENCRYPTIONKEY | Clave de cifrado de sesiones |
| REPORTING_ENCRYPTIONKEY | Clave de cifrado de informes |

Mantener los demás valores de la plantilla. FLEET_SERVER_POLICY_ID y
FLEET_SERVER_SERVICE_TOKEN se completan en el paso 5.

## 2. Preparar certificados y arrancar Elasticsearch

~~~bash
docker network create elastic-lab-net
mkdir -p certs
docker compose run --rm setup
docker compose up -d es01
docker compose ps
~~~

**Resultado esperado:** es01 aparece como **healthy**. La carpeta certs contiene
la CA pública y las copias de certificados que utilizarán los servicios.

## 3. Arrancar Kibana y Caddy

Establecer la contraseña de kibana_system. Sustituir VALOR_DE_KIBANA_PASSWORD
por el valor hexadecimal guardado en KIBANA_PASSWORD:

~~~bash
docker compose exec es01 bash -c '
  curl --fail --silent --show-error \
    --cacert config/certs/ca.crt \
    --user "elastic:$ELASTIC_PASSWORD" \
    --header "Content-Type: application/json" \
    --request POST \
    https://es01:9200/_security/user/kibana_system/_password \
    --data "{\"password\":\"VALOR_DE_KIBANA_PASSWORD\"}"
'
~~~

**Resultado esperado:** la respuesta es un objeto vacío, {}.

~~~bash
docker compose up -d kibana caddy
docker compose ps
~~~

Exportar el certificado público de la CA local de Caddy:

~~~bash
docker compose cp caddy:/data/caddy/pki/authorities/local/root.crt certs/caddy-root.crt
~~~

Importar certs/caddy-root.crt como autoridad de confianza en el sistema
o navegador del alumno. Abrir <https://localhost> e iniciar sesión con
**elastic** y la contraseña **ELASTIC_PASSWORD**.

**Resultado esperado:** se muestra la interfaz de Kibana mediante HTTPS.

## 4. Configurar las conexiones de Fleet

En **Management → Fleet → Settings**, guardar:

| Campo | Valor |
| --- | --- |
| Fleet Server hosts | <https://fleet-server:8220> |
| Default output · Hosts | <https://es01:9200> |

En la configuración avanzada del output, introducir:

~~~yaml
ssl.certificate_authorities:
  - /etc/elastic/certs/ca.crt
~~~

## 5. Crear la política de Fleet Server

1. Abrir **Fleet → Agent policies** y crear **Fleet Server policy**.
2. En esa política, pulsar **Add integration**, buscar **Fleet Server** y añadirla.
3. Guardar la integración en **Fleet Server policy**.
4. Abrir **Fleet → Agents → Add Fleet Server** y seleccionar esa política.
5. Copiar en .env el ID de la política y el service token del asistente:

| Variable | Valor del asistente |
| --- | --- |
| FLEET_SERVER_POLICY_ID | Valor de --fleet-server-policy |
| FLEET_SERVER_SERVICE_TOKEN | Valor de --fleet-server-service-token |

El contenedor del proyecto ejecuta Fleet Server. Del asistente se utilizan
el ID y el token para completar su configuración.

## 6. Arrancar Fleet Server

~~~bash
docker compose up -d fleet-server
~~~

Abrir **Fleet → Agents** y comprobar el estado del servidor.

**Resultado esperado:** Fleet Server aparece como **Healthy**.

## 7. Realizar los laboratorios

Seguir el itinerario en este orden:

| Práctica | Objetivo | Entorno |
| --- | --- | --- |
| [LAB00](lab00/README.md) | Validar logs, métricas e identidad del agente | Docker |
| [LAB01](lab01/README.md) | Detectar reconocimiento web y gestionar el caso | Docker |
| [LAB02](lab02/README.md) | Detectar una secuencia de autenticación SSH | VM Linux |
| [LAB03](lab03/README.md) | Detectar la descarga y ejecución de un script | VM Linux y servidor web en Docker |
| [LAB04](lab04/README.md) | Detectar y retirar una tarea cron | VM Linux |

Preparar la [VM Linux](docs/VM_LINUX.md) antes de LAB02 y reutilizarla en
LAB03 y LAB04. Cada práctica indica dónde ejecutar sus comandos y qué
evidencias entregar.

## 8. Detener el SOC

Al terminar los laboratorios, ejecutar desde la raíz:

~~~bash
docker compose --profile fleet down
~~~

Los volúmenes conservan los eventos, las políticas, los casos y las identidades.

## Documentación de apoyo

- [Arquitectura y código de apoyo](docs/ARQUITECTURA.md).
- [Preparación de la VM Linux](docs/VM_LINUX.md).
- [Acceso a Kibana con un dominio y certificado público](docs/HTTPS_PUBLICO.md).
