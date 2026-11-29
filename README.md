# <img src="internal/webmail/assets/logo.svg" alt="" width="40" height="40"> Mailarky

**Mailarky is a standards-compliant SMTP and IMAP server built for automated testing.** Test everything your application does with email, including what happens when things go wrong.

Test how your application sends emails, receives messages, and synchronises mailboxes, without relying on external email providers.

Create test inboxes, populate them with messages, inspect outgoing emails, and simulate problems such as failed logins, rejected messages, rate limits, and dropped connections.

### What can you test?

1. **Outgoing email:** Verify recipients, content, and attachments.
2. **Incoming email:** Simulate customer replies and verify how your application processes them.
3. **Mailbox synchronisation:** Test against realistic inboxes with folders, flags, attachments, and imported email history.
4. **Error handling and recovery:** Simulate failures and verify retries, reconnections, and rate limit handling.
5. **Client behaviour:** Inspect SMTP and IMAP command history to verify exactly how your application interacts with the server.

### Explore your test mailboxes

Mailarky can launch the [Alps](https://github.com/migadu/alps) webmail client, allowing you to browse and inspect messages using a real email client.

An account picker makes it easy to see all mail accounts created by your test suite and quickly switch between them. This is particularly useful when debugging integration tests or inspecting the results of a CI test run.

**Run reliable, repeatable email integration tests locally or in CI.**

> [!WARNING]
> Mailarky is a test service. Its HTTP control API is unauthenticated by
> default, the default password is public, and the bundled TLS key is a public
> fixture. Do not expose it to untrusted networks. See [SECURITY.md](SECURITY.md).

Mailarky is pre-1.0. The HTTP API, configuration, and fault rule schema may
change between minor versions; release notes call out breaking changes.

## Quick start

```sh
docker run -d --name mailarky \
  -e MAILARKY_SMTP_TLS_MODE=starttls \
  -p "127.0.0.1:${MAILARKY_SMTP_PORT:-1025}:1025" \
  -p "127.0.0.1:${MAILARKY_IMAP_PORT:-1993}:1993" \
  -p "127.0.0.1:${MAILARKY_HTTP_PORT:-8026}:8026" \
  ghcr.io/johlo/mailarky:latest
```

To build from source instead, see [run from source](docs/how-to/run-and-test.md#start-locally).

| Interface | Default address |
| --- | --- |
| SMTP | `localhost:1025`, with STARTTLS |
| IMAP | `localhost:1993`, implicit TLS |
| HTTP control API | `http://localhost:8026/api/v1` |

Download the test certificate and trust it in your test clients:

```sh
curl -fsS -o mailarky.crt "http://localhost:${MAILARKY_HTTP_PORT:-8026}/api/v1/certificate"
```

The default credentials are `user@example.test` / `local-imap-only`, or use a
test account's generated credentials. To inspect messages in a browser, use
[Alps webmail](#inspect-mail-with-alps).

All published ports bind to loopback. Set `MAILARKY_SMTP_PORT`,
`MAILARKY_IMAP_PORT`, and `MAILARKY_HTTP_PORT` to change them in the command
above. See [configuration](docs/reference/configuration.md) for listener settings.
Pin an image tag such as `ghcr.io/johlo/mailarky:v0.9.0` in CI;
`latest` follows stable releases. Stop and remove the container with
`docker stop mailarky` and `docker rm mailarky`.

To use `go install` or a standalone binary, follow
[run without Docker](docs/how-to/run-and-test.md#run-without-docker), including
the local TLS certificate setup. Use `mailarky --help` for flags and
`mailarky --version` to identify the installed build.

## Inspect mail with Alps

Use [Alps](https://github.com/migadu/alps) to browse captured and seeded mail,
read message bodies, open attachments, and compose test messages. Choose the
Compose setup to run Mailarky together with Alps:

```sh
git clone https://github.com/johlo/mailarky.git
cd mailarky
docker compose --profile webmail up -d --build --wait
```

The first run builds both services, including a pinned Alps version. Open
<http://localhost:8027> to see the default account and accounts created by your
tests. Search by name or username, then select **Open inbox** to sign in
immediately. The list refreshes automatically; there is no need to copy a test
account's password. Browse **Sent** for captured SMTP submissions and **INBOX**
for incoming fixtures. Each login sees only that account's mail.

Use **Profile options → Sign Out** in Alps to return to the account picker,
or open <http://localhost:8027> to choose another account. The picker uses a
temporary credential without changing the test's password. Password login is
also available through **Sign in with a password**, using the credentials from
account creation or `user@example.test` / `local-imap-only` for the default account.

After the initial build, start the existing images without rebuilding:

```sh
docker compose --profile webmail up -d --no-build --wait
```

Use `--build` again after changing or updating the source checkout.

Alps connects through TLS IMAP and SMTP STARTTLS. It is a real mail client:
opening mail can mark it read, and its commands appear in command history and
count toward account limits. Use the HTTP API for inspection that leaves read
flags unchanged.

Set `MAILARKY_WEBMAIL_PORT` to change the browser port. Stop the stack with
`docker compose --profile webmail down`. See
[browser setup and testing](docs/how-to/run-and-test.md#view-mail-in-a-browser)
for configuration and verification details.

## An account per test

```sh
# Create an account; keep its id, username, password and api_base.
curl -fsS http://localhost:8026/api/v1/accounts \
  -H 'Content-Type: application/json' -d '{}'

# Seed history in that account's INBOX.
curl -fsS http://localhost:8026/api/v1/accounts/ACCOUNT_ID/messages \
  -H 'Content-Type: application/json' \
  -d '{"from":"alice@customer.test","to":["app@example.test"],"subject":"Earlier reply","date":"2020-01-02T03:04:05Z","body":"Hello"}'

# Configure the application with the returned credentials for SMTP and IMAP.
# After it sends mail, inspect the account without marking anything as read.
curl -fsS 'http://localhost:8026/api/v1/accounts/ACCOUNT_ID/messages?query=folder:Sent'

# Clean up after the test.
curl -fsS -X DELETE http://localhost:8026/api/v1/accounts/ACCOUNT_ID
```

Authenticated SMTP stores one copy in the authenticated account's `Sent`
folder, regardless of the recipient addresses. Anonymous SMTP routes by the
account's registered recipient addresses, delivering one copy per account in
a multi-recipient transaction. Unclaimed addresses go to `default`.

The [first-account tutorial](docs/tutorials/first-mailbox.md) includes working
SMTP, HTTP, and IMAP clients.

## Programmable failures

Every fault has a **trigger**, optional **filter**, and typed **action**:

```json
{
  "name": "temporary-submit-error",
  "trigger": {"protocol": "smtp", "command": "DATA", "phase": "content"},
  "filter": {"message": {"headers": {"X-Test-ID": "retry-case"}}},
  "action": {"type": "reject", "code": 451, "enhanced_code": "4.3.0"},
  "max_hits": 1
}
```

POST this to `/api/v1/accounts/ACCOUNT_ID/faults`. Server-wide faults use a
separate registry at `/api/v1/faults`. Rules support delays, disconnects,
rejections, malformed replies, capability changes, lost acknowledgements,
UIDVALIDITY resets, selected IMAP content changes, timed IDLE disconnects, and
dropped IDLE notifications. A `sequence` such as `["pass","pass","apply"]`
fails only the third matching event, and `"repeat":true` repeats the pattern.
Inspect match and hit counts, disable rules, or bound them by expiry, maximum
hits, or probability. See [inject failures](docs/how-to/fault-injection.md).

For **latency, bandwidth limits, TCP resets, and connection outages**, combine
Mailarky with [Toxiproxy](https://github.com/Shopify/toxiproxy). Keep the HTTP
control API directly accessible while SMTP or IMAP connections are failing.

## Test rate limits

Give each test account separate SMTP and IMAP command allowances to check
whether your client handles provider throttling. For example, allow 10 SMTP
commands and 20 IMAP commands per second:

```sh
curl -fsS http://localhost:8026/api/v1/accounts \
  -H 'Content-Type: application/json' -d '{
    "limits": {
      "smtp_commands": 10,
      "smtp_command_window": "1s",
      "imap_commands": 20,
      "imap_command_window": "1s"
    }
  }'
```

Authenticate with the returned credentials. Excess commands receive SMTP
`451 4.7.0` or IMAP `NO [LIMIT]`; requests can succeed again after the window
expires. Connections share the account's allowance, so reconnecting does not
reset it. Other accounts have independent limits, and HTTP fixture setup and
inspection stay available during overload. Limits are opt-in and apply after
authentication.

Use the [rate-limit testing guide](docs/how-to/test-rate-limits.md) for a runnable
SMTP/IMAP example and checks for pacing, backoff, and concurrent connections.

## Inspect command history

Each account keeps its last 1,000 completed SMTP/IMAP commands in memory,
including timestamps, connection IDs, and response codes. Read the history to
assert what your client did after a rate limit or injected failure:

```sh
curl -fsS 'http://localhost:8026/api/v1/accounts/ACCOUNT_ID/history?protocol=imap&command=NOOP'

# Clear history before the next scenario; limits and fault counters stay intact.
curl -fsS -X DELETE http://localhost:8026/api/v1/accounts/ACCOUNT_ID/history
```

Commands on authenticated connections and authentication attempts identifying
an existing account are recorded. Credentials, message contents, and free-form
replies are omitted. Filter by protocol, command, or connection, and use cursors
to read successive pages. See [assert client behaviour](docs/how-to/inspect-client-behavior.md)
for retry assertions and [history reference](docs/reference/http-api.md#command-history)
for fields, retention, and coverage.

## Enforced limits

Limits reject excess work the way a provider would, without any fault rules:
recipients per transaction, authenticated connections per account, SMTP/IMAP
command rates, successful SMTP submissions, and per-account storage quotas.
Use them to test how a client adapts its batching, concurrency, and retries. See
[enforced limits](docs/reference/configuration.md#enforced-limits).

## Test OAuth

Give an account test tokens and authenticate with **XOAUTH2** on SMTP and IMAP,
as with Gmail or Microsoft 365. Tokens can be valid, expired, or rejected, and
can be replaced while the application runs to test refresh. Mailarky doesn't
issue tokens; stub your application's token endpoint separately. See
[test OAuth authentication](docs/how-to/integrate-with-application.md#test-oauth-authentication).

## Use with coding agents

The [`skills/mailarky`](skills/mailarky/SKILL.md) skill teaches coding agents
to write tests against Mailarky: one account per test, authenticated SMTP,
assertions that don't change read state, and valid fault rules. It follows the
[Agent Skills](https://agentskills.io) standard, so the same folder works in
Claude Code, Codex and other compatible agents. Only the install location
differs:

| Agent | One project | All projects |
| --- | --- | --- |
| Claude Code | `.claude/skills/` | `~/.claude/skills/` |
| Codex | `.agents/skills/` | `~/.agents/skills/` |

For example, to add it to a project for Claude Code (use `.agents/skills` for
Codex):

```sh
mkdir -p .claude/skills
curl -fsSL https://github.com/johlo/mailarky/archive/refs/heads/main.tar.gz |
  tar -xz -C .claude/skills --strip-components=2 mailarky-main/skills/mailarky
```

Release archives include the skill for that version.

## Documentation

| Task | Guide |
| --- | --- |
| Connect an application | [Integration](docs/how-to/integrate-with-application.md) |
| Isolate parallel tests | [Accounts](docs/how-to/separate-mailboxes.md) |
| Seed history or raw MIME | [Fixtures](docs/how-to/seed-test-scenarios.md) |
| Load an exported mailbox | [Import](docs/how-to/import-mailbox-export.md) |
| Test rate limits and client backoff | [Rate-limit testing](docs/how-to/test-rate-limits.md) |
| Assert retries and connection behaviour | [Command history](docs/how-to/inspect-client-behavior.md) |
| Run, persist, or browse mail | [Run and test](docs/how-to/run-and-test.md) |
| Look up API and settings | [HTTP API](docs/reference/http-api.md), [OpenAPI](openapi.yaml), [configuration](docs/reference/configuration.md) |
| Understand protocol behavior | [IMAP](docs/reference/imap-behavior.md), [capabilities](docs/reference/capabilities.md) |
| Understand the implementation | [Architecture](docs/explanation/architecture.md), [design](docs/explanation/design.md) |
| Diagnose a problem | [Troubleshooting](docs/how-to/troubleshoot.md) |

## Development

`make test` runs Go tests with the race detector and then `go vet`. Tests cover
real SMTP/IMAP sockets, account isolation, persistence, API behavior, fault
recovery, command rate limits, IMAP updates, and concurrent mutation.
`scripts/smoke.py` exercises the Docker service using Python's independent SMTP
and IMAP clients.

See [CONTRIBUTING.md](CONTRIBUTING.md) for building, testing, updating the
protocol forks, and publishing releases.

## Acknowledgements

Mailarky's protocol implementations are built on
[emersion/go-imap v2](https://github.com/emersion/go-imap/tree/v2) and
[emersion/go-smtp](https://github.com/emersion/go-smtp). Mailarky imports public
[IMAP](https://github.com/johlo/go-imap/tree/imap-v2-protocol-hooks) and
[SMTP](https://github.com/johlo/go-smtp/tree/smtp-protocol-hooks) forks that add
the hooks needed for protocol fault injection. They use their own module paths,
so `go.mod` pins exact revisions without `replace` directives. Each fork keeps
its upstream license and tests and runs its own CI.

go-imap v2 is still in development upstream, so Mailarky keeps independent
protocol tests around its session backend and fault hooks. The listener
advertises IMAP4rev1; IMAP4rev2 features are not enabled.

## License

Mailarky is licensed under the [MIT License](LICENSE).
