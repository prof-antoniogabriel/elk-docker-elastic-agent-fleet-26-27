# Arquitectura del laboratorio

Este documento describe los componentes y las conexiones que se utilizan en
la [guía de preparación del SOC](../README.md).

## Componentes

| Componente | Función |
| --- | --- |
| Elasticsearch | Almacenar eventos, métricas y estado de Fleet |
| Kibana | Configurar integraciones, investigar, crear reglas y gestionar casos |
| Caddy | Publicar Kibana mediante HTTPS y gestionar su certificado |
| Fleet Server | Registrar agentes y distribuir sus políticas |
| Elastic Agent | Recoger datos y enviarlos a Elasticsearch |
| Nginx de LAB00 y LAB01 | Generar logs y métricas para las primeras prácticas |
| VM Linux | Generar autenticaciones, procesos y archivos para LAB02–04 |
| Nginx de LAB03 | Servir el script de prácticas que descarga la VM |

## Recorrido de los datos

~~~mermaid
flowchart LR
  U[Alumno] -->|HTTPS 443| C[Caddy]
  C -->|HTTPS 5601| K[Kibana / Fleet]
  K --> E[(Elasticsearch)]
  F[Fleet Server] <--> E
  N[Nginx LAB00 / LAB01] --> V[(Logs compartidos)]
  V --> A[Elastic Agent en Docker]
  A -->|Métricas HTTP| N
  A <-->|Políticas y estado: HTTPS 8220| F
  A -->|Eventos y métricas: HTTPS 9200| E
  L[VM Linux: SSH, procesos y cron] --> H[Elastic Agent nativo]
  H <-->|HTTPS 8220 por red privada| F
  H -->|HTTPS 9200 por red privada| E
  L -->|HTTP 8083| W[Nginx LAB03: script de prácticas]
~~~

Los agentes envían los eventos directamente a Elasticsearch. Fleet Server
se ocupa del registro, las políticas y el estado de los agentes.

## Organización y conexiones

El [Compose del SOC](../compose.yml) contiene Elasticsearch, Kibana,
Fleet Server y Caddy. LAB00, LAB01 y el servidor de LAB03 tienen sus propios
proyectos Compose.

El SOC y LAB00/LAB01 comparten la red Docker elastic-lab-net. Nginx escribe
en /var/log/lab y su agente lee esos archivos mediante un volumen compartido.
Los agentes conservan su identidad en volúmenes propios.

LAB02–04 comparten una VM con System y Elastic Defend. En esa VM, los nombres
es01 y fleet-server apuntan a la IP privada del anfitrión.

| Servicio | Puerto | Configuración de acceso |
| --- | --- | --- |
| Kibana mediante Caddy | 443 | KIBANA_HOST y CADDY_BIND |
| Redirección HTTP de Caddy | 80 | CADDY_BIND |
| Elasticsearch | 9200 | SOC_BIND_IP |
| Fleet Server | 8220 | SOC_BIND_IP |
| Nginx LAB00 | 8080 | HTTP_PORT en LAB00 |
| Nginx LAB01 | 8081 | HTTP_PORT en LAB01 |
| Servidor LAB03 | 8083 | HTTP_BIND y HTTP_PORT en LAB03 |

## Certificados y persistencia

| Material | Uso |
| --- | --- |
| certs/caddy-root.crt | Confianza del navegador en el acceso local a Kibana |
| certs/ca.crt | Confianza de los agentes en Elasticsearch y Fleet Server |
| Certificado y clave de cada servicio | Identidad TLS de ese servicio |
| Clave privada de la CA del SOC | Firma de certificados; se conserva en el volumen certs |

Elasticsearch utiliza un nodo. Los volúmenes conservan datos, configuración
e identidades al detener y recrear los contenedores.

## Código de apoyo

| Archivo | Función |
| --- | --- |
| [setup-certs.sh](../scripts/setup-certs.sh) | Crear o reutilizar la CA, preparar certificados y exportar las copias con sus permisos |
| [generate-traffic.sh](../lab01/scripts/generate-traffic.sh) | Enviar peticiones HTTP y comprobar sus respuestas |
| [ssh-test.sh](../lab02/scripts/ssh-test.sh) | Generar la secuencia local de autenticación de LAB02 |
| [lab03.sh](../lab03/www/lab03.sh) | Crear el marcador de ejecución de LAB03 |
| [cron-test.sh](../lab04/scripts/cron-test.sh) | Crear o retirar la tarea de LAB04 |

Los scripts se ejecutan manualmente. Las integraciones, reglas y casos se
configuran desde Kibana siguiendo la guía de cada práctica.
