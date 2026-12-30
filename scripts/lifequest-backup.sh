#!/usr/bin/env bash
# Copia diaria de la base de datos de LifeQuest (se guardan las 14 últimas).
# Va en la carpeta scripts/ de la Raspberry Pi, junto a docker-compose.yml.
#
# Para recuperar una copia:
#   docker compose stop lifequest-api
#   gunzip -c ~/lifequest-backups/lifequest-FECHA.db.gz |
#     docker compose run --rm -T --no-deps lifequest-api \
#     sh -c 'rm -f /data/lifequest.db-journal; cat > /data/lifequest.db'
#   docker compose up -d lifequest-api
set -euo pipefail
cd "$(dirname "$0")/.."
dest="${LIFEQUEST_BACKUPS:-$HOME/lifequest-backups}"
keep="${LIFEQUEST_BACKUPS_KEEP:-14}"
umask 077
mkdir -p "$dest"
name="$dest/lifequest-$(date +%Y%m%d-%H%M%S).db.gz"
trap 'rm -f "$name.part"' EXIT
docker compose exec -T lifequest-api python backup.py | gzip > "$name.part"
gzip -t "$name.part"
mv "$name.part" "$name"
# Solo se borran copias con este nombre; las demás cosas de la carpeta no.
ls -1 "$dest"/lifequest-*.db.gz | sort -r | tail -n +"$((keep + 1))" | xargs -r rm --
# Las copias a mano que se hacen antes de actualizar duran lo mismo (14 días),
# para que una cuenta borrada no se quede guardada para siempre.
find "$HOME" -maxdepth 1 -type f -name 'lifequest-antes-*.db' -mtime +13 -delete
echo "$(date -Is) copia hecha: $name"
