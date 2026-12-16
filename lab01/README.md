# LAB01 · Reconocimiento web y detección

**Objetivo:** comparar navegación normal y reconocimiento de rutas, crear
una regla de detección y gestionar el caso en Kibana.

## Antes de empezar

Completar [LAB00](../lab00/README.md) y mantener el SOC en ejecución.
Ejecutar los comandos desde la carpeta lab01 en el anfitrión.

## 1. Crear la política y la integración

1. Abrir **Management → Fleet → Agent policies → Create agent policy**.
2. Crear **LAB01 - Nginx**, con namespace **lab01**.
3. Desmarcar **Collect system logs and metrics**.
4. En la política, pulsar **Add integration** y elegir **Nginx (ECS)**.
5. Activar access logs, error logs y métricas.
6. Sustituir los valores de la integración por los siguientes:

| Campo | Valor |
| --- | --- |
| Integration name | lab01-nginx |
| Namespace | lab01 |
| Nginx access logs · Paths | /var/log/lab/access.log* |
| Nginx error logs · Paths | /var/log/lab/error.log* |
| Metrics · Hosts | <http://lab01-nginx:80> |
| Server Status Path | /nginx_status |
| Period | 30s |
| Agent policy | LAB01 - Nginx |

Pulsar **Save and continue** y seleccionar **Add Elastic Agent later**.

**Resultado esperado:** la política contiene la integración Nginx configurada
para LAB01.

## 2. Registrar y arrancar el agente

Preparar el archivo de entorno:

~~~bash
cp .env.example .env
chmod 600 .env
~~~

En **Fleet → Enrollment tokens**:

1. Pulsar **Create enrollment token**.
2. Seleccionar la política **LAB01 - Nginx** y crear el token.
3. Pulsar **Show token** y copiar el valor completo.
4. Pegar el valor en **FLEET_ENROLLMENT_TOKEN** de .env.
5. Establecer **STACK_VERSION** con la misma versión del SOC.

Arrancar los servicios:

~~~bash
docker compose up -d
docker compose ps
docker compose exec elastic-agent elastic-agent status
~~~

**Resultado esperado:** lab01-agent aparece como **Healthy** en Fleet y
tiene asignada la política **LAB01 - Nginx**.

## 3. Ejecutar la prueba de referencia

~~~bash
bash scripts/generate-traffic.sh benign
~~~

En **Discover**, seleccionar **logs-*** y **Últimos 15 minutos**:

~~~kql
data_stream.namespace : "lab01" and event.dataset : "nginx.access"
~~~

Añadir las columnas @timestamp, source.ip, url.path, http.response.status_code
y user_agent.original.

**Resultado esperado:** la ejecución genera seis respuestas 200 con
User-Agent Mozilla/5.0.

## 4. Detectar e investigar

Seguir la [guía de detección y gestión del caso](DETECCION.md).
La guía continúa con la creación de la regla, la prueba de reconocimiento,
la investigación, la respuesta y el cierre.

## 5. Entregar las evidencias

- Política, integración y agente Healthy.
- Eventos de navegación normal y reconocimiento.
- Regla configurada y alerta generada.
- Caso con alerta asociada, evidencias, respuesta y cierre justificado.

Continuar con la [preparación de la VM Linux](../docs/VM_LINUX.md) para LAB02.
