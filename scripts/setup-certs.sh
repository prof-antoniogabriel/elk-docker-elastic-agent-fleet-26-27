#!/bin/bash
# Se ejecuta dentro del contenedor setup, no en el anfitrión.
set -euo pipefail # Parar ante errores, variables sin definir o fallos de un pipeline.
umask 027 # Los archivos nuevos solo serán accesibles por su propietario y grupo.

cd /usr/share/elasticsearch

certificates_directory=config/certs # Volumen persistente con los originales.
export_directory=/export # Carpeta que el anfitrión monta en los servicios.
ca_directory="$certificates_directory/ca"
ca_certificate="$ca_directory/ca.crt" # Certificado público de la autoridad.
ca_private_key="$ca_directory/ca.key" # Clave privada que firma los certificados.

# Los ZIP contienen claves privadas; se eliminan al terminar, incluso si hay un error.
temporary_directory="$(mktemp -d "${TMPDIR:-/tmp}/soc-certs.XXXXXX")"

remove_temporary_files() {
  rm -rf -- "$temporary_directory"
}

trap remove_temporary_files EXIT

check_nonempty_file() {
  local file_path="$1"

  if [[ ! -s "$file_path" ]]; then
    printf 'Error: el archivo %s no existe o está vacío.\n' "$file_path" >&2
    printf 'Revisar el material existente antes de intentar regenerarlo.\n' >&2
    exit 1
  fi
}

# 1. Crear la CA solo la primera vez; los agentes ya confían en ella.
if [[ ! -e "$ca_directory" ]]; then
  printf 'Creando la autoridad de certificación del SOC.\n'
  bin/elasticsearch-certutil ca \
    --silent \
    --pem \
    --out "$temporary_directory/ca.zip"

  unzip -q "$temporary_directory/ca.zip" -d "$certificates_directory"
else
  printf 'Reutilizando la autoridad de certificación existente.\n'
fi

check_nonempty_file "$ca_certificate"
check_nonempty_file "$ca_private_key"

# 2. Cada servicio recibe un certificado propio y la CA pública.
for service_name in es01 kibana fleet-server; do
  service_directory="$certificates_directory/$service_name"
  service_certificate="$service_directory/$service_name.crt"
  service_private_key="$service_directory/$service_name.key"
  service_export_directory="$export_directory/$service_name"

  if [[ ! -e "$service_directory" ]]; then
    printf 'Creando el certificado de %s.\n' "$service_name"

    # Los nombres DNS permiten verificar HTTPS dentro de Docker y desde las VMs.
    bin/elasticsearch-certutil cert \
      --silent \
      --pem \
      --name "$service_name" \
      --dns "$service_name,localhost" \
      --ip 127.0.0.1 \
      --ca-cert "$ca_certificate" \
      --ca-key "$ca_private_key" \
      --out "$temporary_directory/$service_name.zip"

    unzip -q "$temporary_directory/$service_name.zip" -d "$certificates_directory"
  else
    printf 'Reutilizando el certificado de %s.\n' "$service_name"
  fi

  # Un directorio existente pero incompleto requiere revisión, no una nueva identidad.
  check_nonempty_file "$service_certificate"
  check_nonempty_file "$service_private_key"

  mkdir -p "$service_export_directory"
  cp "$service_certificate" "$service_private_key" "$service_export_directory/"
  cp "$ca_certificate" "$service_export_directory/ca.crt"

  # Las imágenes de Elasticsearch y Kibana pueden leer archivos del grupo 0.
  chown -R root:root "$service_export_directory"
  chmod 750 "$service_export_directory" # Propietario: rwx; grupo: r-x; otros: sin acceso.
  chmod 640 "$service_export_directory/$service_name.crt" \
    "$service_export_directory/$service_name.key" \
    "$service_export_directory/ca.crt" # Propietario: rw-; grupo: r--; otros: sin acceso.

  chmod 750 "$service_directory"
  chmod 640 "$service_certificate" "$service_private_key"
done

# 3. Exportar la CA pública para los agentes; su clave nunca sale del volumen.
cp "$ca_certificate" "$export_directory/ca.crt"
chmod 644 "$export_directory/ca.crt" # El certificado público se puede distribuir.

# Proteger también los originales que se conservarán para el próximo arranque.
chown -R root:root "$certificates_directory"
chmod 750 "$certificates_directory" "$ca_directory"
chmod 640 "$ca_certificate" "$ca_private_key"

printf 'Certificados preparados. La clave de la CA permanece en el volumen.\n'
