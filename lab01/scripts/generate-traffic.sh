#!/usr/bin/env bash
# Ejecutar a mano; las integraciones y las reglas se configuran en Kibana.
set -euo pipefail # Un fallo de conexión o una respuesta inesperada detiene la prueba.

scenario="${1:-benign}" # Navegación normal por defecto; recon genera reconocimiento.
base_url="${2:-http://127.0.0.1:8081}"

if [[ $# -gt 2 ]]; then
  printf 'Uso: %s [benign|recon] [http://127.0.0.1:8081]\n' "$0" >&2
  exit 2
fi

send_request() {
  local user_agent="$1"
  local request_path="$2"
  local expected_status="$3"
  local actual_status

  # Se descarta el cuerpo para mostrar solo la ruta y el código de respuesta.
  actual_status="$(curl \
    --silent \
    --show-error \
    --connect-timeout 3 \
    --max-time 10 \
    --user-agent "$user_agent" \
    --output /dev/null \
    --write-out '%{http_code}' \
    "$base_url$request_path")"

  printf '%-20s %-20s -> %s\n' "$user_agent" "$request_path" "$actual_status"

  if [[ "$actual_status" != "$expected_status" ]]; then
    printf 'Error: se esperaba HTTP %s y se recibió %s.\n' \
      "$expected_status" "$actual_status" >&2
    return 1
  fi

  sleep 0.1 # Separar ligeramente las peticiones para observarlas en los logs.
}

case "$scenario" in
  benign)
    # Tres visitas a cada página: seis respuestas 200.
    for visit_number in 1 2 3; do
      send_request "Mozilla/5.0" "/" 200
      send_request "Mozilla/5.0" "/index.html" 200
    done
    ;;
  recon)
    # Cuatro rondas de cinco rutas: veinte respuestas 404.
    for round_number in 1 2 3 4; do
      send_request "Nikto/2.5.0" "/phpinfo.php" 404
      send_request "Nmap" "/admin" 404
      send_request "Masscan/1.3" "/.git/config" 404
      send_request "Wfuzz/3.1.0" "/wp-login.php" 404
      send_request "dirbuster" "/backup.zip" 404
    done
    ;;
  *)
    printf 'Escenario desconocido: %s. Usar benign o recon.\n' "$scenario" >&2
    exit 2
    ;;
esac

printf 'Prueba terminada. Revisa los eventos y las alertas en Kibana.\n'
