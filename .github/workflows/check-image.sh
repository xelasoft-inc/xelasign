#!/bin/sh
# Run on a throwaway DB accessible only over a Docker socket volume.
set -eu
image=${1:?expected local image}
rev=$(git rev-parse HEAD)
volume=$(docker volume create)
cleanup() {
  if [ -n "${db:-}" ]; then docker rm -f "$db" >/dev/null; fi
  docker volume rm "$volume" >/dev/null
}
trap cleanup EXIT
db=$(docker run -d --rm --network none -v "$volume:/var/run/postgresql" \
     -e POSTGRES_HOST_AUTH_METHOD=trust -e POSTGRES_DB=smoke postgres:17-alpine@sha256:84962f84a57fd2e6333de040999ad81cb6497e10bbf428579955fec06c5db325 -c listen_addresses=)
for attempt in $(seq 1 60); do
  if docker exec "$db" sh -c 'test "$(cat /proc/1/comm)" = postgres && pg_isready -q -U postgres -d smoke'; then break; fi
  if [ "$attempt" = 60 ]; then exit 1; fi
  sleep 1
done
docker run --rm -i --network none -w /app --user 2000:2000 \
  -v "$volume:/pgsocket:ro" --tmpfs /data/docuseal:uid=2000,gid=2000 \
  -e DATABASE_HOST=/pgsocket -e DATABASE_USER=postgres -e DATABASE_NAME=smoke -e DATABASE_PORT=5432 \
  -e RUN_MIGRATIONS=false -e APP_URL=https://example.invalid -e XELASIGN_SOURCE_REVISION="$rev" \
  -e REDIS_URL=redis://127.0.0.1:1/0 --entrypoint /bin/sh "$image" -ec '
    SECRET_KEY_BASE=$(ruby -rsecurerandom -e "print SecureRandom.hex(64)")
    ENCRYPTION_SECRET=$(ruby -rsecurerandom -e "print SecureRandom.hex(32)")
    export SECRET_KEY_BASE ENCRYPTION_SECRET
    bundle exec rails db:migrate >/tmp/migrate.log
    bundle exec ruby -' < .github/workflows/check_preparation.rb
