# Publicar Kibana con un certificado público

**Objetivo:** acceder a Kibana mediante un dominio propio y un certificado
gestionado por Caddy.

## Antes de empezar

- SOC preparado según el [README](../README.md).
- Dominio propio con un registro DNS que apunte al servidor.
- Puertos TCP 80 y 443 accesibles desde Internet hasta Caddy.

Ejecutar los comandos desde la raíz del proyecto en el anfitrión.

## 1. Configurar el dominio

Editar .env y establecer el dominio y la interfaz de acceso:

~~~dotenv
KIBANA_HOST=kibana.tudominio.es
CADDY_BIND=0.0.0.0
~~~

Sustituir el dominio del ejemplo por el utilizado en la práctica.

## 2. Aplicar la configuración

~~~bash
docker compose up -d kibana caddy
~~~

Caddy solicita el certificado público y conserva su estado en los volúmenes
caddy-data y caddy-config. También se encarga de su renovación.

## 3. Comprobar el acceso

~~~bash
curl --head https://kibana.tudominio.es
~~~

Abrir <https://kibana.tudominio.es> e iniciar sesión en Kibana.

**Resultado esperado:** el navegador muestra Kibana mediante HTTPS con un
certificado público válido.

## Referencia

[HTTPS automático de Caddy](https://caddyserver.com/docs/automatic-https).
