# LAB01 · Detección y gestión del caso

**Objetivo:** detectar la concentración de errores HTTP de la prueba de
reconocimiento y documentar su investigación.

## Antes de empezar

Completar los pasos 1–3 de [LAB01](README.md). Trabajar en Kibana y ejecutar
los comandos desde la carpeta lab01 en el anfitrión.

## 1. Configurar la regla

Abrir **Security → Rules → Detection rules → Create new rule** y completar
los cuatro pasos.

### Define rule

| Campo | Valor |
| --- | --- |
| Rule type | Threshold |
| Source | Index Patterns |
| Index patterns | logs-nginx.access-lab01 |
| Group by | source.ip |
| Threshold | 8, con operador >= |

En **Custom query**, seleccionar **KQL** e introducir:

~~~kql
data_stream.namespace : "lab01" and event.dataset : "nginx.access"
and http.response.status_code >= 400
~~~

Mantener los demás valores predeterminados y pulsar **Continue**.

### About rule

| Campo | Valor |
| --- | --- |
| Name | LAB01 - Posible reconocimiento web |
| Description | Detecta ocho o más errores HTTP desde una misma IP en LAB01 |
| Severity | Medium |
| Risk score | 47 |

Pulsar **Continue**.

### Schedule rule

| Campo | Valor |
| --- | --- |
| Runs every | 5m |
| Additional look-back time | 1m |

La regla se ejecuta cada cinco minutos y consulta los últimos seis minutos.
Pulsar **Continue**.

### Rule actions

Mantener las acciones de notificación sin configurar. Guardar la regla
y dejarla **activada**.

**Resultado esperado:** la regla está habilitada y agrupa los errores por source.ip.

## 2. Ejecutar la prueba

~~~bash
bash scripts/generate-traffic.sh recon
~~~

Anotar la hora de inicio y fin.

**Resultado esperado:** veinte respuestas 404 a rutas como /admin, /phpinfo.php,
/wp-login.php, /.git/config y /backup.zip.

Esperar la siguiente ejecución de la regla. En **Security → Alerts**, buscar
**LAB01 - Posible reconocimiento web** en el intervalo de la prueba y abrir
la alerta.

## 3. Investigar en Discover

Seleccionar **logs-*** y fijar un intervalo absoluto que cubra la prueba.
Ejecutar:

~~~kql
data_stream.namespace : "lab01" and event.dataset : "nginx.access"
and http.response.status_code >= 400
~~~

Añadir las columnas @timestamp, source.ip, url.path, http.response.status_code
y user_agent.original. Aplicar también un filtro por la IP de la alerta.

1. Contar los errores y anotar la primera y última petición.
2. Identificar las rutas solicitadas y los User-Agents.
3. Comparar estos eventos con las respuestas 200 de la prueba de referencia.
4. Guardar la consulta con su intervalo temporal.

Para localizar las peticiones de Nikto:

~~~kql
data_stream.namespace : "lab01" and event.dataset : "nginx.access"
and user_agent.original : "Nikto/2.5.0"
~~~

La alerta Threshold contiene el resultado agregado. Los detalles de cada
petición se consultan en los eventos originales. Anotar la IP que Nginx
observa a través de la red Docker.

## 4. Gestionar el caso

### Abrir el caso

En la alerta, seleccionar **⋯ → Add to case → Add to new case**:

| Campo | Valor |
| --- | --- |
| Name | LAB01 - Investigación de reconocimiento web |
| Severity | Medium |
| Description | Investigar la concentración de errores HTTP en Nginx de LAB01 |
| Tags | lab01, nginx, reconocimiento |
| Assignees | Responsable de la investigación |
| Sync alert status with case status | Activado |
| Connector | Sin configurar |

Pulsar **Create case** y abrirlo en **Security → Cases**.
Comprobar la alerta en **Attachments → Alerts**.

### Registrar el triaje y las evidencias

1. Cambiar el caso a **In progress**.
2. Marcar la alerta como **Acknowledged** en **Security → Alerts**.
3. Añadir un comentario de triaje con estos datos:

~~~text
Responsable:
Regla e ID de alerta:
Intervalo y zona horaria:
IP observada y servicio afectado:
Número de errores HTTP:
Rutas y User-Agents:
Relación con la prueba de reconocimiento:
~~~

Adjuntar el enlace de Discover con intervalo absoluto y una captura o
exportación de eventos representativos.

## 5. Documentar la respuesta

Ejecutar de nuevo la navegación normal:

~~~bash
bash scripts/generate-traffic.sh benign
~~~

Comprobar sus respuestas 200 en Discover. Añadir al caso un comentario
con la hora de finalización del reconocimiento y el resultado de esta comprobación.

## 6. Cerrar el caso

1. Redactar la conclusión relacionando horario, rutas, User-Agents y prueba autorizada.
2. Cambiar el caso a **Closed**.
3. Seleccionar **Benign positive** como motivo de cierre de las alertas.
4. Comprobar el caso y sus alertas con el filtro de estado **Closed**.

La actividad definida por la regla se ha producido como parte de una simulación
autorizada; esa es la justificación del motivo de cierre.

Detener el laboratorio desde su carpeta:

~~~bash
docker compose down
~~~

Volver a [las evidencias de LAB01](README.md#5-entregar-las-evidencias).

## Referencias

- [Crear casos en Elastic](https://www.elastic.co/docs/explore-analyze/cases/create-cases).
- [Gestionar alertas](https://www.elastic.co/docs/solutions/security/detect-and-alert/manage-detection-alerts).
