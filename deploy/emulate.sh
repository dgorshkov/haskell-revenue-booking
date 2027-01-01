# Launches the server and its database on an emulator of AWS, uses the app, changes the
# password, which replaces the server, looks for the same data, and removes everything.
#
# `nix run .#emulate`        does all of that
# `nix run .#emulate keep`   waits before it removes anything, to look around

export AWS_ENDPOINT_URL=http://localhost:4566 AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test

say() { printf '\n== %s\n' "$*"; }
emulator() { docker compose --project-name revenue-booking-emulator --file "$FILES/emulator.yaml" "$@"; }

remove() {
  say "Removing everything"
  launch -destroy || true
  emulator down --volumes
  # The emulator leaves the network of its VPC behind.
  docker network ls --quiet --filter label=io.floci.owner=4566 | xargs --no-run-if-empty docker network rm
  rm -rf "$work"
}

# A second run would use the emulator of the first, and then remove it.
if [ -n "$(emulator ps --quiet)" ]; then
  echo "It is running already. Left over from a run that was killed? This removes it:"
  echo "  docker compose --project-name revenue-booking-emulator down --volumes"
  exit 1
fi

# A folder of its own, so that this can never touch the state of a real server.
work=$(mktemp --directory)
cp "$FILES/main.tf" "$work"
cd "$work"
tofu init
launch() { tofu apply -auto-approve -var image=ami-revenue-booking "$@"; }
trap remove EXIT

say "Starting the emulator"
"$IMAGE" 2> /dev/null | docker load
emulator up --detach --wait

# The emulator gives port 80 of the server a port of this machine.
app() {
  docker port "floci-aws-ec2-fwd-$(tofu output -raw server)-80" 80 | head -1 | sed 's|^|http://|'
}
companies() {
  curl --silent --show-error --fail --retry 60 --retry-delay 2 --retry-all-errors "$(app)/api/companies"
}

say "Launching, but breaking off after the database, which takes a minute or two"
launch -target=aws_db_instance.database

say "Launching again"
launch
companies | grep --only-matching "Quickstep Systems"
curl --silent --fail "$(app)/companies/3/revenue/2025" | grep "Revenue booking"

if grep --quiet "$(docker exec "floci-aws-ec2-$(tofu output -raw server)" sed -n 's/^PGPASSWORD="\(.*\)"$/\1/p' /run/revenue-booking.env)" terraform.tfstate; then
  echo "The password of the database is in the state file."
  exit 1
fi

say "Changing the password, which replaces the server and must not lose anything"
curl --silent --fail "$(app)/api/companies" --json '{
  "name": "Kept", "about": "", "jurisdiction": "US", "kind": "Corporation",
  "startedIn": 2024, "wants": "CashBasis", "prepayments": "Defer"
}'
before=$(tofu output -raw server)
launch -var password_version=2
[ "$before" != "$(tofu output -raw server)" ]
companies | grep --only-matching '"Kept"'

say "All of it works"
if [ "${1:-}" = keep ]; then
  read -r -p "It is running at $(app). Press Enter to remove it."
fi
