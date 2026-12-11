# infinico-monitor

Chequea cada 5 minutos (GitHub Actions) una lista de sitios y avisa por Telegram cuando uno cae o se recupera.
Un sitio se da por caido despues de 2 chequeos seguidos con falla. Complementa al monitor de UptimeRobot.

- La lista de sitios vive en el secreto `MONITOR_URLS` (una linea por sitio: `http|https://...`), no en el repositorio.
- `check.sh`: el chequeo. `estado.json`: estado anterior (para no repetir avisos).
- Secretos del repo: `TELEGRAM_BOT_TOKEN`, `TELEGRAM_CHAT_ID`, `MONITOR_URLS`. Nunca van en archivos.
- Probar: pestana Actions > monitor > Run workflow > marcar "prueba".
