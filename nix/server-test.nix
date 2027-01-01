# Starts a server in a virtual machine, and uses the app the way a browser would.
{ testers, server }:
testers.runNixOSTest {
  name = "revenue-booking-server";

  nodes = {
    machine =
      { pkgs, ... }:
      {
        imports = [ server ];
        services.revenue-booking.enable = true;
        # A machine may have chosen its own Postgres already.
        services.postgresql.package = pkgs.postgresql_17;
      };
    visitor = { };
  };

  testScript = ''
    import json

    api = "http://machine/api"

    def companies():
        return [c["company"]["name"] for c in json.loads(visitor.succeed(f"curl --fail --silent {api}/companies"))]

    start_all()
    visitor.wait_for_unit("multi-user.target")

    with subtest("the demo companies are there"):
        visitor.wait_until_succeeds(f"curl --fail --silent {api}/companies", timeout=300)
        assert "Quickstep Systems" in companies(), companies()

    with subtest("every address of the app gives the page, and its files are found"):
        page = visitor.succeed("curl --fail --silent http://machine/companies/3/revenue/2025")
        assert "Revenue booking" in page, page
        script = page.split('src="')[1].split('"')[0]
        visitor.succeed(f"curl --fail --silent --output /dev/null http://machine{script}")

    with subtest("only nginx can be reached from outside"):
        machine.succeed("curl --fail --silent http://localhost:8080/api/companies")
        for port in [8080, 5432]:
            visitor.fail(f"curl --silent --max-time 3 telnet://machine:{port} < /dev/null")

    with subtest("the backend is an ordinary user who can write nowhere"):
        user = machine.succeed("ps -o user= -C revenue-booking").strip()
        assert user != "root", user
        machine.succeed("systemd-analyze security --threshold=30 revenue-booking.service")

    with subtest("the app comes back when Postgres does"):
        machine.succeed("systemctl stop postgresql.service")
        visitor.fail(f"curl --fail --silent {api}/companies")
        machine.succeed("systemctl start postgresql.service")
        visitor.wait_until_succeeds(f"curl --fail --silent {api}/companies", timeout=60)

    with subtest("the data survives a restart"):
        new = json.dumps(dict(name="Kept", about="", jurisdiction="US", kind="Corporation",
                              startedIn=2024, wants="CashBasis", prepayments="Defer"))
        visitor.succeed(f"curl --fail --silent --json '{new}' {api}/companies")
        machine.shutdown()
        machine.start()
        visitor.wait_until_succeeds(f"curl --fail --silent {api}/companies", timeout=300)
        assert companies().count("Kept") == 1, companies()

    with subtest("an ordinary start has nothing to report"):
        machine.fail("journalctl --boot --unit revenue-booking --grep NOTICE")
  '';
}
