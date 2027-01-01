# Boots the very image that is uploaded to AWS, with nothing added to it. Outside the
# virtual machine are the two things it finds on EC2: metadata and a database.
{
  curl,
  jq,
  pkgs,
  postgresql_16,
  qemu_kvm,
  runCommand,
  ami,
}:
let
  # From the tests of NixOS itself.
  metadataServer = import "${pkgs.path}/nixos/tests/common/imds-server.nix" { inherit pkgs; };
in
runCommand "revenue-booking-ami-test"
  {
    nativeBuildInputs = [
      curl
      jq
      metadataServer
      postgresql_16
      qemu_kvm
    ];
    requiredSystemFeatures = [ "kvm" ];
  }
  ''
    # The tool that uploads the image finds it through this description.
    image=$(jq --raw-output .file ${ami}/nix-support/image-info.json)

    initdb --pgdata=database --username=booking --auth=trust > /dev/null
    pg_ctl --pgdata=database --options="-k $PWD" --log=database.log --wait start
    createdb --host=localhost --username=booking revenue_booking

    mkdir -p metadata/latest/api metadata/1.0/meta-data
    echo token > metadata/latest/api/token
    echo i-0123456789abcdef0 > metadata/1.0/meta-data/instance-id
    echo ip-10-0-0-1 > metadata/1.0/meta-data/hostname
    # Inside the virtual machine, this machine is called 169.0.0.2.
    echo "DATABASE_URL=postgres://booking@169.0.0.2/revenue_booking?application_name=ami&connect_timeout=5" > metadata/latest/user-data

    # A new instance: an empty disk on top of the image, connected like a disk on EC2.
    # The network is 169.0.0.0/8, because the address of the metadata has to be in it.
    launch() {
      qemu-img create -q -f qcow2 -F raw -b $image "$1.qcow2" 10G
      qemu-kvm -machine accel=kvm:tcg -cpu max -m 1024 -nographic -pidfile "$1.pid" \
        -drive file="$1.qcow2",if=none,id=disk -device nvme,drive=disk,serial=vol0123456789 \
        -device virtio-net-pci,netdev=network \
        -netdev "user,id=network,net=169.0.0.0/8,host=169.0.0.2,hostfwd=tcp:127.0.0.1:8000-:80,guestfwd=tcp:169.254.169.254:80-cmd:$(type -p imds-server) $PWD/metadata" \
        < /dev/null 2>&1 | sed --unbuffered "s/^/$1: /" &
      for attempt in $(seq 300); do
        curl --silent --fail --max-time 5 http://localhost:8000/api/companies > companies && return
        sleep 2
      done
      cat database.log
      exit 1
    }

    launch first
    grep "Quickstep Systems" companies
    curl --silent --fail http://localhost:8000/companies/3/revenue/2025 | grep "Revenue booking"
    curl --silent --fail http://localhost:8000/api/companies --json '{
      "name": "Kept", "about": "", "jurisdiction": "US", "kind": "Corporation",
      "startedIn": 2024, "wants": "CashBasis", "prepayments": "Defer"
    }'

    # The instance is lost, disk and all. A new one goes on with the same data.
    kill $(cat first.pid)
    wait
    launch second
    grep "Kept" companies

    touch $out
  ''
