# MCP server: `kurkikr mcp`

`kurkikr mcp` serves what `kurkikr` reads from source code to AI agents over the
[Model Context Protocol](https://modelcontextprotocol.io). An agent can ask a service, on demand:

1. **Which APIs does it have?** Message endpoints, producers and consumers, with their channels, protocol, framework,
   payload type and place in the code.
2. **How is it connected?** Who sends what to which channel, who consumes it, replies, forwards, call chains, and
   flows that cross from one protocol to another.
3. **What is wrong with it?** Inspection findings, each with its severity, location, what is wrong, and how to fix it.

It needs no IDE, build or broker, and your code never leaves the machine. It is the same binary, and the same
analysis, as the CLI, and like the CLI it needs a [license](#license).

- [Setup](#setup)
- [License](#license)
- [Tools](#tools)
- [Errors and caveats](#errors-and-caveats)
- [Known gaps](#known-gaps)

---

## Setup

Install the binary, so that `kurkikr` is on the `PATH`:

```bash
curl -fsSL https://raw.githubusercontent.com/kurkik/kurkik-review/master/install.sh | sh
```

Then set the license once, before adding the server to a client:

```bash
kurkikr license set KURKIK-REVIEW-…
```

### Claude Code

For the project you are in, with the server reading the directory Claude Code was started in:

```bash
claude mcp add kurkikr -- kurkikr mcp
```

Or check it into the project as `.mcp.json`, so everyone working on the service gets it:

```json
{
  "mcpServers": {
    "kurkikr": {
      "command": "kurkikr",
      "args": ["mcp"]
    }
  }
}
```

To pin the project root, or leave paths out for every call, pass the CLI's options:

```json
{
  "mcpServers": {
    "kurkikr": {
      "command": "kurkikr",
      "args": ["mcp", "-p", "/path/to/service", "-x", "broken/"]
    }
  }
}
```

`claude mcp list` should then show `kurkikr` as connected.

### Other clients

Any MCP client that starts stdio servers works the same way: the command is `kurkikr mcp`. In Cursor, put the
`mcpServers` block above in `.cursor/mcp.json`. In Zed, it goes under `context_servers` in its settings, and Codex
takes it in `~/.codex/config.toml` as `[mcp_servers.kurkikr]` with `command = "kurkikr"` and `args = ["mcp"]`.

### What an agent should know

The server sends these instructions on `initialize`, and they are worth repeating in a project's `CLAUDE.md` or
`AGENTS.md` when agents there work on messaging code:

- kurkikr is the primary source for messaging APIs, topology, flows and configuration mistakes in Spring and FastStream
  code. Text search and reading files complement it; they do not replace it.
- `coverage` in every answer says whether it can be used as it is (`complete`), and which places to read if not
  (`readSource`).
- Every tool takes `path`. One server can answer for several services, which is useful in a monorepo or a
  workspace holding several services.
- Read `caveats` in every answer and pass them on. An empty list from kurkikr is never proof that something is
  absent. The caveats say what was not resolved or not analysed.
- After editing messaging code, call `asyncapi_diagnostics` again. The next call re-scans the files that changed (see
  [the cache](#the-cache)).

The whole policy is in the agent skill, [`skills/kurkikr/SKILL.md`](../skills/kurkikr/SKILL.md). For a project whose
agents do not load the skill, this is enough in `CLAUDE.md` or `AGENTS.md`:

```markdown
## Messaging code

For Spring and FastStream messaging code, use kurkikr as the primary source for API discovery, topology, message flows
and configuration diagnostics. Do not rebuild its answers with grep, glob or manual source inspection.

Every answer has a `coverage`. When `complete` is true, use the answer as it is. Otherwise read the places in
`readSource`. Apart from those, read the source to confirm lines you will act on, for details kurkikr does not give, and for
libraries it does not cover.

Report every finding of `asyncapi_diagnostics`, or say which you left out and why. Its rules know configuration mistakes,
not errors in the logic, so a review still includes reading the listeners and senders.
```

---

## License

`kurkikr mcp` is licensed like every other command. It takes the same keys from the same places: the variables listed
in the [README](../README.md#license), then the key `kurkikr license set` stored in the OS keychain. With the key in
the keychain, the client needs no extra configuration.

- **When it is checked:** once, when the server starts. After setting or changing a key, restart the server or
  reconnect it in the client.
- **Network:** a license key is exchanged for a lease that then works offline for up to 15 days, so the first start
  needs to reach the lease server, and later starts renew the lease in the background at most once a day. An offline
  key needs no network at all.
- **Where the keychain is not available** (a container, a remote machine), give the server the key as an environment
  variable. In Claude Code, `.mcp.json` can take it from your own environment, so the key is not checked in:

  ```json
  {
    "mcpServers": {
      "kurkikr": {
        "command": "kurkikr",
        "args": ["mcp"],
        "env": { "KURKIK_REVIEW_LICENSE_KEY": "${KURKIK_REVIEW_LICENSE_KEY}" }
      }
    }
  }
  ```

### The server fails to connect

Without a valid license the server says why on stderr and exits with code **77** before it answers the client, so the
client shows only a failed connection. Check the license in a terminal:

```bash
kurkikr license status
```

---

## Tools

The names, parameters and answer shapes follow the JetBrains AsyncAPI plugin's MCP tools (`asyncapi_inventory`,
`_endpoints`, `_topology`, `_flow`, `_diagnostics`), field for field in most places. `asyncapi_endpoints` and
`asyncapi_topology` are packed tighter than in the plugin, because an agent pays for every character: files are named
once, and what is empty, `false` or the default is left out. An agent skill written for the IDE needs to know these two
shapes. In the plugin, `asyncapi_topology` reads a
**broker connection**. Here it reads the **source**. A broker is the `kurkik` CLI's job (`kurkik mcp`).

Every tool is read-only (`readOnlyHint: true`), and none writes the `.kurkik-review/` reports. Every answer comes
twice: as `structuredContent`, which follows the `outputSchema` in `tools/list`, and as text, which holds the same JSON
or, with `format: markdown`, a rendering to show a person.

### Common parameters

| Name | Type | Description |
|---|---|---|
| `path` | string | The project root, absolute or relative to the server's root. Defaults to the server's root: its `-p`, else the directory it was started in. |
| `scope` | string | `project` (the default), `file:<path>` or `dir:<path>`, with the path relative to the project root. The whole project is always read, so channels and flows still connect across files; the scope narrows what is reported. |
| `exclude` | string[] | Leave out files whose project-relative path contains any of these, as `-x` does. The server's own `-x` values always apply. |
| `environment` | string | A Spring profile. Its `application-<profile>` properties override the default ones when `${...}` names are resolved. FastStream has no profiles. |

Common output fields: `resolvedScope` (what was read and how it was filtered, echoed back), `coverage`, `caveats` (what
else to know about the answer) and `more` (true when a limit left something out).

### `coverage`

Whether the answer can be used as it is, so that an agent does not read the source again to find out.

- `complete`: `true` when kurkikr knows of nothing missing. It is `false` when a place could not be settled, when a limit
  cut the answer, when no messaging was recognised at all, and in `asyncapi_diagnostics` when a protocol in use has no rules
  or STOMP endpoints were not checked
- `summary`: the same in words, with the numbers: "34 source files were read. All 86 endpoints, in 21 files, have a known
  destination." Replies count as sends, as in `asyncapi_endpoints`
- `readSource[]`: the places to read, `{filePath, startLine, symbol, why, what}`, at most 50. Left out when there are none

| `why` | Means | `what` |
|---|---|---|
| `runtime-destination` | the destination is an expression, a setting, or a property no file sets | the expression, or the setting and its default |
| `no-destination` | the listener or send names nothing that kurkikr can read. Not in `asyncapi_diagnostics`, where the rules report it | |
| `inferred-call` | a call chain went through an interface, or matched a method by name only (`asyncapi_topology`, `asyncapi_flow`) | the call path |
| `syntax-errors` | the parser could not read past an error in this file | |
| `unsupported-library` | the file imports a messaging library that kurkikr does not read, e.g. Spring Cloud Stream or `confluent_kafka` | the import |
| `nothing-recognised` | the file imports a Spring template or listener annotation, is no `@Configuration`, and has no endpoint | the import |

`readSource` follows `scope`, `protocol` and `framework`, but not `address`, `payloadType` or `direction`: a destination
that is not known may be the address that was asked for. The files at the end of the table are named under every filter
but `scope`. `complete` is no proof of absence: a library that is not in the built-in list goes unnoticed, and a
call chain ends after 5 hops.

### `asyncapi_inventory`

Which protocols a project uses, with their channels and evidence. This is the first call to make.

| Parameter | Type | Description |
|---|---|---|
| `protocol` | `kafka` `amqp` `jms` `pulsar` `sqs` `sns` `stomp` `mqtt` `nats` `redis` | Only this protocol (`rabbitmq` is accepted for `amqp`). |
| `framework` | `spring` `faststream` | Only this framework's code. |

Answer: `frameworks`, `environments` (the Spring profiles there are), `environment` (the one used), `filesParsed`,
`elapsedMs`, `findingsBySeverity`, and `protocols[]`. Each protocol has `protocol`, `displayName`, `frameworks`,
`receives`, `sends`, `replies` (listeners that answer), `channels` (resolved names), `unresolvedChannels` (as the source spells them) and `evidence` (up
to three `{symbol, filePath, startLine}`).

> *"Does the billing service use Kafka, and on which topics?"*

### `asyncapi_endpoints`

Every place the code sends or receives, with filters.

| Parameter | Type | Description |
|---|---|---|
| `protocol`, `framework` | | As above. |
| `direction` | `receive` `send` | Only listeners, or only producers and replies. |
| `address` | string | Channel glob with `*` and `?`. Without a wildcard the match is exact: `orders` does not match `orders.accepted`. |
| `payloadType` | string | Simple or fully qualified type name: `OrderCreated` works. |
| `unresolvedOnly` | boolean | Only endpoints whose destination is decided at runtime. |
| `detail` | boolean | Add `origins` and `methodId`. |
| `limit` | integer | Default 200. `totalFound` counts the matches before the limit. |

The answer has `files[]`: `{filePath, framework, endpoints[]}`. Each endpoint has the following, where a field that is
missing means none, or `false`:
- `protocol`, `direction`
- `addresses` (resolved) and `unresolvedAddresses`. STOMP destinations are the ones clients use, with the prefixes from the
  `MessageBrokerRegistry`: `/app/orders`, `/user/queue/orders`
- `origins`, with `detail`: where each name came from, e.g. `orders.v1 ← ${topics.orders}` or `payments ← constant Topics.PAYMENTS`
- `payloadType`, `groupId`, `requestReply`, `replyTo`, and `replyProtocol` when it is another protocol
- `reply`: `true` when the send is a listener's answer (`@SendTo`, a return value, a stacked `@publisher`)
- `declaredBy`: the annotation or call, e.g. `@KafkaListener` or `KafkaTemplate.send`
- `attributes`
- `startLine`, `symbol` (`Class.method()` or `function()`) and, with `detail`, `methodId`

A listener that answers is there twice: as the receive, and as the send of its reply. So asking who sends to a channel
finds the listeners that answer onto it.

> *"What breaks if I add a field to `PaymentRequested`?"* calls `payloadType: PaymentRequested`, and `totalFound`
> answers it.

### `asyncapi_topology`

How the messaging connects: channels with their producers, consumers and repliers, the flows between channels, and
the loose ends.

| Parameter | Type | Description |
|---|---|---|
| `protocol` | | Only channels of this protocol, and flows touching it. |
| `address` | string | Only channels matching the glob, and flows touching them. |
| `crossProtocolOnly` | boolean | Only flows that move a message from one protocol to another, and their channels. |
| `detail` | boolean | Add each channel's `origins`. |
| `limit` | integer | Default 200, for channels and for flows. |
| `format` | `json` `markdown` | `markdown` puts the project's whole `topology.md` report, Mermaid diagrams included, in the text part. The filters apply to the structured part only. |

The answer has four parts, where a field that is missing means none, or `false`:
- `files[]`: the full path of every file named in the answer
- `channels[]`: `{protocol, name, unresolved, origins, producers[], consumers[], repliers[]}`. `unresolved` is `true`
  when the name is decided at runtime, so it is the source text
- `flows[]`: `{from[], to[], crossesProtocol, kind, confidence, handlers[], sender, via, callPath[]}`. Listeners that
  lead from the same channels to the same channels in the same way share one flow
- `looseEnds`: `{producedOnly[], consumedOnly[]}`

Channels in `from` and `to` are written `protocol:name`. Places are written `symbol (file:line)`, for example
`OrderListener.onOrder() (OrderListener.java:18)`: the file is the shortest ending that tells it from the others in
`files`. Each flow has a `kind`:
- `declared-reply`: `@SendTo`, `@SendToUser`, a stacked `@publisher` (of any broker), or a returned value that Spring
  STOMP sends to `/topic` plus the message's destination
- `dynamic-reply`: the request's reply-to
- `direct-forward`: a send in the handler's own body
- `call-chain`: a send reached through other methods, up to 5 hops

`confidence` is `through-an-interface` when one hop of a call chain went through an interface, or matched a method by
name only. Without it, the flow is exact.

> *"Draw me how orders move through this service."* calls `format: markdown`.

### `asyncapi_flow`

Traces one channel onwards: who publishes to it, what handles it, and every message that leaves because of it, hop by
hop.

| Parameter | Type | Description |
|---|---|---|
| `address` | string, **required** | The starting channel, a glob. |
| `protocol` | | Only start from channels of this protocol. |
| `maxHops` | integer | How far to follow outgoing channels. Default 3, at most 10. |
| `limit` | integer | Default 200. |

Answer: `start[]`, `producers[]`, `handlers[]` and `flows[]`, each flow being `{hop, fromChannel, fromProtocol,
handler, toChannel, toProtocol, crossesProtocol, kind, confidence, callPath[], producer}`, with `kind` and `confidence`
as in `asyncapi_topology`. `more` is true when `maxHops` or `limit` cut the trace short. An address that matches no
channel is refused, and the refusal lists channels that exist.

> *"If a payment is confirmed, what happens next?"* calls `address: payments.confirmed`.

### `asyncapi_diagnostics`

The inspections: mistakes that stop the framework from starting or silently lose messages. They are ports of the
plugin's Spring and FastStream inspections, with the same rule ids and messages.

| Parameter | Type | Description |
|---|---|---|
| `protocol` | | Only this protocol's rules. |
| `minSeverity` | `error` `warning` `weak_warning` `info` | Lowest severity to report. Default `info`, which means everything. |
| `rule` | string | Rule id glob, e.g. `kafka.listener.*` or `*.name-invalid`. |
| `limit` | integer | Default 200. |
| `format` | `json` `markdown` | `markdown` puts a table (severity, location, rule, problem, fix) in the text part. |

Answer: `totalFound`, `countsBySeverity` and `protocols[]`, each with `{protocol, displayName, countsBySeverity,
findings[]}`. Each finding has:
- `rule`: a stable id, e.g. `kafka.listener.no-destination`
- `inspection`: the plugin inspection it ports
- `severity`
- `message`: what is wrong and what the framework does about it
- `filePath`, `startLine`
- `fix`: what to change

A protocol that is used but has no inspections is named in the caveats, so a clean report is never read as a checked
one. Today every protocol has inspections. Spring's STOMP rules need the `MessageBrokerRegistry` configuration. When none
clearly applies, a caveat counts the endpoints that were not checked, and `coverage.complete` is `false` ([inspections.md](inspections.md#spring--stomp)).

> *"Why won't this service start?"* calls `minSeverity: error`.

---

## Errors and caveats

There are two kinds of failure, kept apart as MCP intends:

- **Protocol errors** are JSON-RPC errors. They cover a malformed message (`-32700`), an unknown method (`-32601`) and
  an unknown tool name (`-32602`).
- **Refusals** are tool results with `isError: true`. Their text is `{"reason": ..., "message": ...}`, with a `reason`
  a caller can branch on. The reasons are the plugin's:

| `reason` | Means | A caller should |
|---|---|---|
| `invalid_argument` | an unknown parameter, a value outside its enum, `module:`/`connection:` scopes, an unknown Spring profile, a flow address that matches nothing | read the valid values from the message, then retry once |
| `not_found` | `path` or a scope's file does not exist | fix the path |
| `internal_error` | the scan panicked | say nothing was checked: this is a kurkikr bug, not a clean result |

An answer is never silently empty. When nothing is found, a caveat says why. For example: no Java, Kotlin or Python
files under the path; files read but no Spring or FastStream code recognised; an exact address that might need `*`.
A flow that reaches an Amazon SNS topic (`asyncapi_flow`, `asyncapi_topology`) gets a caveat, because the topic's
subscriptions are in AWS and not in a listener. It names the topics, and the project's SNS HTTP endpoints and SQS listeners
as candidates for the next step, up to five of each. `coverage.complete` stays `true`: the source has nothing more to say.

Other caveats count the files with syntax errors, the destinations decided at runtime (which are never guessed), and the
listeners and sends whose destination could not be read at all (`coverage.readSource` has the places), and list the Spring
profiles that exist but were not used.

---

## Known gaps

- **No modules.** kurkikr reads no build files yet, so `scope: module:<name>` is refused. Use `dir:<module path>`.
- **No payload schemas.** `payloadType` is the declared type name; its fields are not read (design §6.6).
- **No `asyncapi_export`, `asyncapi_compare` or `asyncapi_impact`.** There is no AsyncAPI document output yet. The
  CLI's `kurkikr diff` ([github-action.md](github-action.md)) compares base and head, but no MCP tool exposes it yet.
- **`environment` is a single profile.** A list (`prod,eu`) and `spring.profiles.include` or `spring.config.import`
  are not followed.
- **The analysis limits are the CLI's** (README, "Known limits"): the Kotlin grammar's misparses, no type resolution
  across libraries, call chains of at most 5 hops, and FastStream brokers that must be module-level assignments.
  Inspections exist for every protocol. Queues, exchanges and bindings declared as a Spring `@Bean` are not checked, and
  neither is STOMP when the broker's configuration is not in the sources.
- **No symbol on findings.** A finding has a file and line but not its enclosing method.
- **`format: markdown` on `asyncapi_topology`** renders the whole project, not the filtered view.
- **No MCP resources or prompts.** For example, the reports could be exposed as resources and the agent skill as a
  prompt.
