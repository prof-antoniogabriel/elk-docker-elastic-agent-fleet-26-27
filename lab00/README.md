# LAB00 · Comprobar la recogida de datos

**Objetivo:** configurar un agente desde Fleet y comprobar logs, métricas
y persistencia de su identidad.

## Antes de empezar

Completar la [preparación del SOC](../README.md). Ejecutar los comandos desde
la carpeta lab00 en el anfitrión y realizar la configuración desde Kibana.

## 1. Crear la política y la integración

1. Abrir **Management → Fleet → Agent policies → Create agent policy**.
2. Crear **LAB00 - Nginx**, con namespace **lab00**.
3. Desmarcar **Collect system logs and metrics**.
4. En la política, pulsar **Add integration** y elegir **Nginx (ECS)**.
5. Activar access logs, error logs y métricas.
6. Sustituir los valores de la integración por los siguientes:

| Campo | Valor |
| --- | --- |
| Integration name | lab00-nginx |
| Namespace | lab00 |
| Nginx access logs · Paths | /var/log/lab/access.log* |
| Nginx error logs · Paths | /var/log/lab/error.log* |
| Metrics · Hosts | <http://lab00-nginx:80> |
| Server Status Path | /nginx_status |
| Period | 30s |
| Agent policy | LAB00 - Nginx |

Pulsar **Save and continue** y seleccionar **Add Elastic Agent later**.

**Resultado esperado:** la política contiene la integración Nginx configurada
para LAB00.

## 2. Registrar y arrancar el agente

Preparar el archivo de entorno:

~~~bash
cp .env.example .env
chmod 600 .env
~~~

En **Fleet → Enrollment tokens**:

1. Pulsar **Create enrollment token**.
2. Seleccionar la política **LAB00 - Nginx** y crear el token.
3. Pulsar **Show token** y copiar el valor completo.
4. Pegar el valor en **FLEET_ENROLLMENT_TOKEN** de .env.
5. Establecer **STACK_VERSION** con la misma versión del SOC.

Arrancar los servicios:

~~~bash
docker compose up -d
docker compose ps
docker compose exec elastic-agent elastic-agent status
~~~

**Resultado esperado:** lab00-agent aparece como **Healthy** en Fleet y
tiene asignada la política **LAB00 - Nginx**.

## 3. Generar peticiones

~~~bash
curl -i http://127.0.0.1:8080/
curl -i http://127.0.0.1:8080/ruta-inexistente
curl http://127.0.0.1:8080/nginx_status
~~~

**Resultado esperado:** las dos primeras peticiones devuelven 200 y 404.
La tercera muestra los contadores de Nginx, incluido **Active connections**.

## 4. Comprobar los eventos en Discover

Seleccionar **logs-*** y **Últimos 15 minutos**. Ejecutar:

~~~kql
data_stream.namespace : "lab00" and event.dataset : "nginx.access"
~~~

Añadir las columnas @timestamp, agent.id, source.ip, url.path
y http.response.status_code.

**Resultado esperado:** aparecen los accesos 200 y 404 con sus rutas.

Seleccionar **metrics-*** y ejecutar:

~~~kql
data_stream.namespace : "lab00" and event.dataset : "nginx.stubstatus"
~~~

**Resultado esperado:** aparecen las métricas de Nginx con namespace lab00.

## 5. Comprobar la identidad y finalizar

Anotar el agent.id de un evento. Recrear los contenedores conservando sus volúmenes:

~~~bash
docker compose down
docker compose up -d
curl -i http://127.0.0.1:8080/
~~~

Actualizar Discover y comparar el agent.id del nuevo evento con el anotado.

**Resultado esperado:** el agente conserva la misma identidad.

Detener el laboratorio:

~~~bash
docker compose down
~~~

## 6. Entregar las evidencias

- Política e integración configuradas en Fleet.
- Agente con estado Healthy.
- Eventos de acceso 200 y 404.
- Métricas de Nginx.
- Comparación del agent.id antes y después de recrear los contenedores.

Continuar con [LAB01](../lab01/README.md).
