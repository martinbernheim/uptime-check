#!/usr/bin/env bash
# Revisa cada URL de la variable MONITOR_URLS (secreto del repo, una por linea: tipo|url)
# y avisa por Telegram cuando algo cae o se recupera.
# Variables: TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID (secretos del repo). TEST=1 manda un mensaje de prueba.
set -uo pipefail
STATE=estado.json
[ -s "$STATE" ] || echo '{}' > "$STATE"
new='{}'
msgs=()
body=$(mktemp)

enviar() {
  if [ -z "${TELEGRAM_BOT_TOKEN:-}" ] || [ -z "${TELEGRAM_CHAT_ID:-}" ]; then
    echo "Faltan los secretos de Telegram: no se envia el aviso." >&2; return 1
  fi
  local intento c
  for intento in 1 2 3; do
    c=$(curl -s -m 20 -o "$body" -w '%{http_code}' "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
      --data-urlencode "chat_id=${TELEGRAM_CHAT_ID}" --data-urlencode "text=$1" \
      --data-urlencode "disable_web_page_preview=true")
    echo "Telegram respondio: ${c:-000} (intento $intento) $(jq -r '.description // empty' "$body" 2>/dev/null)"
    [ "$c" = "200" ] && return 0
    sleep 4
  done
  return 1
}

if [ "${TEST:-0}" = "1" ]; then enviar "Prueba: el monitoreo de Infinico esta activo."; fi

while IFS='|' read -r tipo url; do
  [[ -z "${tipo// }" || "$tipo" == \#* ]] && continue
  ok=0; detalle=""
  for intento in 1 2 3; do
    code=$(curl -s -L -o "$body" -w '%{http_code}' --max-time 20 "$url" 2>/dev/null); code=${code:-000}
    if [ "$tipo" = "estado" ]; then
      if grep -q 'ESTADO: OK' "$body"; then
        ts=$(grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}Z' "$body" | head -1)
        edad=$(( ( $(date -u +%s) - $(date -u -d "$ts" +%s 2>/dev/null || echo 0) ) / 60 ))
        if [ "$edad" -gt 40 ] || [ "$edad" -lt 0 ]; then detalle="el chequeo del servidor no se actualiza hace ${edad} min"; else ok=1; fi
      elif grep -q 'ESTADO: PROBLEMA' "$body"; then
        # Categorias que el servidor agrega despues de la fecha (disco, contenedores, respaldos, publicacion).
        cats=$(sed -nE 's/^.*ESTADO: PROBLEMA [0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}Z[[:space:]]*([a-z,]*).*$/\1/p' "$body" | head -1)
        detalle="el servidor reporta PROBLEMA${cats:+ [$cats]}"
        case ",$cats," in *,publicacion,*) detalle="$detalle; un sitio web NO se publico (quedo la version anterior)";; esac
      else detalle="sin estado valido (codigo $code)"; fi
    else
      if [ "$code" -ge 200 ] && [ "$code" -lt 400 ]; then ok=1; else detalle="codigo $code"; fi
    fi
    [ "$ok" = 1 ] && break
    sleep 5
  done

  k=$(printf "%s" "$url" | sha1sum | cut -c1-10)
  prev_f=$(jq -r --arg u "$k" '.[$u].f // 0' "$STATE")
  prev_a=$(jq -r --arg u "$k" '.[$u].a // false' "$STATE")
  if [ "$ok" = 1 ]; then
    [ "$prev_a" = "true" ] && msgs+=("RECUPERADO: $url")
    f=0; a=false
  else
    f=$((prev_f + 1)); a=$prev_a
    if [ "$f" -ge 2 ] && [ "$a" = "false" ]; then msgs+=("CAIDO: $url ($detalle)"); a=true
    elif [ "$a" = "true" ] && [ $((f % 72)) -eq 0 ]; then msgs+=("SIGUE CAIDO: $url ($detalle)"); fi
  fi
  n=$((${n:-0}+1)); echo "$([ "$ok" = 1 ] && echo OK || echo FALLA) sitio $n"
  new=$(jq --arg u "$k" --argjson f "$f" --argjson a "$a" '.[$u]={f:$f,a:$a}' <<<"$new")
done < <(printf "%s\n" "${MONITOR_URLS:-}")

if [ "${#msgs[@]}" -gt 0 ]; then
  if enviar "$(printf '%s\n' "${msgs[@]}")"; then
    echo "$new" | jq -S . > "$STATE"
  else
    echo "No se pudo avisar: se conserva el estado anterior para reintentar en la proxima corrida." >&2
  fi
else
  echo "$new" | jq -S . > "$STATE"
fi
exit 0
