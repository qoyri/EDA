# No connection pooling in the test suite.
#
# Bypass listens with SO_REUSEPORT, so a test's server can end up sharing a port with a
# previous test's server that is still shutting down. A keep-alive connection kept in
# hackney's pool is then reused for the new test's request and lands on the old server,
# whose routes are gone, and comes back as a bare 404 — failing an innocent REST test about
# one run in ten. It surfaced with hackney 4, which pools more eagerly than 1.x.
#
# This is a property of running many local servers on shared ports, not of production: EDA
# only ever talks to discord.com, where reusing connections is exactly what should happen.
# So pooling is switched off here and nowhere else. hackney reads this on every request.
Application.put_env(:hackney, :use_default_pool, false)

# A test's base URL names 127.0.0.1, never localhost.
#
# Bypass listens on 127.0.0.1 alone, and `localhost` is `::1` first. The client tries that
# address before the IPv4 one, and normally finds nothing there. But the port is one the OS
# picked, and any other program on the machine may be listening on `[::1]` under the same
# number: the request then goes to it, and comes back as `:closed` or
# `{:bad_response, :not_http}`, or Bypass reports that no request arrived. With five such
# listeners on a development machine that is one request in about five thousand, so an
# innocent REST test failed one run in eight. It does not depend on the HTTP client's version.

ExUnit.start()
