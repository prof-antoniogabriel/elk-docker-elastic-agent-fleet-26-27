# Preparar la VM Linux para LAB02–04

**Objetivo:** registrar una VM en Fleet y recoger logs de autenticación,
eventos de procesos y eventos de archivos.

## Antes de empezar

- SOC preparado según el [README](../README.md).
- VM con Ubuntu Server 24.04 LTS, 2 vCPU y 4 GiB de RAM.
- Arquitectura x86_64 o ARM64 compatible con el equipo.
- Conexión de la VM a Internet y a la red privada del anfitrión.
- Copia del repositorio en la VM, sin credenciales locales ni claves privadas.

En los ejemplos, la IP privada del anfitrión es **192.168.56.1**.
Sustituirla por la dirección del equipo del aula. Utilizar una terminal
Bash en la VM.

## 1. Preparar los servicios de la VM

**En la VM:**

~~~bash
sudo hostnamectl set-hostname lab-linux
sudo apt update
sudo apt install openssh-server openssh-client sshpass cron rsyslog curl
sudo systemctl enable --now ssh cron rsyslog
~~~

La autenticación SSH por contraseña forma parte de la preparación de esta VM.
Comprobar la configuración efectiva:

~~~bash
sudo sshd -T | grep passwordauthentication
~~~

**Resultado esperado:** passwordauthentication yes.

## 2. Publicar las conexiones del SOC

**En el anfitrión**, editar .env en la raíz y establecer su IP privada:

~~~dotenv
SOC_BIND_IP=192.168.56.1
~~~

Aplicar la configuración desde la raíz del proyecto:

~~~bash
docker compose up -d es01 fleet-server
~~~

Permitir conexiones desde la red de prácticas a los puertos TCP 9200 y 8220
de esa interfaz privada.

## 3. Configurar los nombres y la CA

**En la VM**, abrir el archivo de resolución de nombres:

~~~bash
sudoedit /etc/hosts
~~~

Añadir:

~~~text
192.168.56.1 es01 fleet-server
~~~

Copiar el certificado público certs/ca.crt del anfitrión a ~/soc-ca.crt en
la VM. Instalarlo en la ruta que utiliza el output de Fleet:

~~~bash
sudo install -d -m 755 /etc/elastic/certs
sudo install -m 644 ~/soc-ca.crt /etc/elastic/certs/ca.crt
~~~

Comprobar las conexiones:

~~~bash
curl --cacert /etc/elastic/certs/ca.crt https://fleet-server:8220/api/status
curl --cacert /etc/elastic/certs/ca.crt https://es01:9200
~~~

**Resultado esperado:** Fleet Server responde con su estado y Elasticsearch
devuelve HTTP 401 al recibir una petición sin credenciales. Ambas conexiones
verifican TLS con la CA del SOC.

## 4. Crear la política en Kibana

1. Abrir **Management → Fleet → Agent policies → Create agent policy**.
2. Crear **Linux-Practicas**, con namespace **linuxlab**.
3. Conservar la integración **System** y activar los logs de autenticación.
4. Añadir **Elastic Defend** a la misma política.
5. Guardar la configuración con estos valores:

| Integración | Campo | Valor |
| --- | --- | --- |
| System | Authentication logs · Paths | /var/log/auth.log |
| Elastic Defend | Environment | Traditional Endpoints |
| Elastic Defend | Linux · Event collection · Process | Activado |
| Elastic Defend | Linux · Event collection · File | Activado |

La recogida de procesos incluye sus eventos de finalización, utilizados en LAB03.
Usar las versiones de las integraciones compatibles con el Kibana del SOC.

## 5. Instalar Elastic Agent

1. En **Fleet → Agents → Add agent**, seleccionar **Linux-Practicas**.
2. Elegir Linux y la arquitectura de la VM.
3. Descargar y descomprimir Elastic Agent con la misma versión que el SOC.
4. Copiar el enrollment token de esa política.

**En la VM**, entrar en el directorio descomprimido y ejecutar:

~~~bash
read -r -s -p "Enrollment token de Linux-Practicas: " ENROLLMENT_TOKEN
printf '\n'
sudo ./elastic-agent install \
  --url=https://fleet-server:8220 \
  --enrollment-token="$ENROLLMENT_TOKEN" \
  --certificate-authorities=/etc/elastic/certs/ca.crt
unset ENROLLMENT_TOKEN
sudo elastic-agent status
~~~

**Resultado esperado:** el agente aparece como **Healthy** en **Fleet → Agents**
y la VM aparece en **Security → Endpoints**.

## 6. Comprobar la recogida de datos

**En la VM:**

~~~bash
ssh "$USER"@127.0.0.1 true
/usr/bin/id
printf 'Comprobación de telemetría\n' > /tmp/linuxlab-telemetry
~~~

En **Discover**, seleccionar **logs-***, un intervalo de **Últimos 15 minutos**
y añadir un filtro por el host.id de la VM. Ejecutar estas consultas:

| Datos | Consulta KQL |
| --- | --- |
| Autenticación | event.dataset : "system.auth" and process.name : "sshd" |
| Procesos | event.dataset : "endpoint.events.process" |
| Archivos | event.dataset : "endpoint.events.file" and file.path : "/tmp/linuxlab-telemetry" |

**Resultado esperado:** aparecen el acceso SSH, eventos de procesos y la
creación del archivo. Anotar el host.id y utilizarlo como filtro en las prácticas.

Retirar el archivo de comprobación:

~~~bash
rm -- /tmp/linuxlab-telemetry
~~~

## 7. Continuar con los laboratorios

Realizar [LAB02](../lab02/README.md), [LAB03](../lab03/README.md) y
[LAB04](../lab04/README.md) con esta misma VM y política. Cada guía de
detección indica qué regla nativa habilitar y cómo gestionar su caso.

## Referencias

- [Matriz de compatibilidad de Elastic](https://www.elastic.co/support/matrix/).
- [Integración Elastic Defend](https://www.elastic.co/docs/reference/integrations/endpoint).
