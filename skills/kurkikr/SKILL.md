---
name: kurkikr
description: Answer questions about a service's messaging code with the kurkikr MCP server - Kafka, RabbitMQ, JMS, Pulsar, SQS, SNS and STOMP in Spring (Java, Kotlin), and Kafka, RabbitMQ, MQTT, NATS and Redis in FastStream (Python). Use for listing topics, queues, listeners and producers, tracing how messages move and are forwarded, finding what a topic or payload change affects, and checking listener or publisher configuration.
---

# Messaging code with kurkikr

kurkikr reads source code, without a build, an IDE or a broker. It resolves what a text search cannot: names behind
constants and `${...}` properties, router prefixes, replies declared by annotations or decorators, and sends that
happen several calls below a listener. It exposes five read-only MCP tools. Depending on the client their names may
carry a prefix, such as `mcp__kurkikr__asyncapi_inventory`; if the client loads tools on demand, load all five at once.

| Tool | Question |
|---|---|
| `asyncapi_inventory` | Which protocols and channels are there, and how many findings? |
| `asyncapi_endpoints` | Where does the code receive or send, on what, with which payload? |
| `asyncapi_topology` | Who produces and consumes each channel, and what is forwarded where? |
| `asyncapi_flow` | What happens after a message arrives on this channel? |
| `asyncapi_diagnostics` | Which listeners and publishers are misconfigured, and how to fix them? |

All take `path` (a project root; default: where the server was started), `scope` (`project`, `file:<path>`,
`dir:<path>`), `exclude` (path fragments) and `environment` (one Spring profile).

## Tool selection policy

For Spring and FastStream messaging code, kurkikr is the primary source for API discovery, topology, message flows and
configuration mistakes. Ask it before you search. Do not rebuild its answers with grep, glob or by reading the source
file by file: a text search does not resolve names or follow calls across files, so it is a complement, not a
replacement.

Every answer has a `coverage`, which decides what comes next:

- **`complete: true`**: kurkikr knows of nothing missing. Use the answer as it is.
- **`complete: false`**: read the places in `readSource`, and only those. If there are none, `summary` says what else
  is missing: a limit to raise, or a protocol without rules.

| `why` in `readSource` | What to do there |
|---|---|
| `runtime-destination` | Follow the expression in `what`: a settings default or an environment variable is usually one step away |
| `no-destination` | See whether the listener really names nothing, which is a mistake, or names it in a way kurkikr cannot read |
| `inferred-call` | Check that the call chain in `what` goes to this implementation |
| `syntax-errors` | Read the file: endpoints may be missing |
| `unsupported-library` | Read the file: it uses the library in `what`, which kurkikr does not read |
| `nothing-recognised` | Read the file: it imports a template or listener annotation, but no endpoint was found |

Beyond those places, read the source for three things only: to confirm a line you will change or report as a mistake, for
details no tool gives (such as the fields of a payload), and for frameworks kurkikr does not cover.

## Which call answers what

One or two calls answer most questions. Do not call every tool: each full answer can be tens of kilobytes.

- **What does this service use?** `asyncapi_inventory`, nothing else.
- **List the APIs.** `asyncapi_endpoints`. On a large service, one call per `protocol`.
- **Who touches this topic?** `asyncapi_endpoints` with `address`. Without a wildcard the match is exact; `orders*`
  matches the family. Both directions come back.
- **What breaks if this message type changes?** `asyncapi_endpoints` with `payloadType` (the simple name is enough), then
  `asyncapi_flow` on the addresses it returns.
- **How do messages move?** `asyncapi_topology`; read `flows`. Add `crossProtocolOnly: true` for bridges only.
- **What happens after X arrives?** `asyncapi_flow` with `address`, and `maxHops: 10` to follow it to the end.
- **Is the configuration right?** `asyncapi_diagnostics`, then see [Reviewing the configuration](#reviewing-the-configuration).
  After editing messaging code, call it again; files that changed are read again by themselves.

Leave `format` alone unless a person asked for a diagram or a table: `markdown` is much larger.

## Reviewing the configuration

This is the one question where reading the code is part of the job, because the rules know configuration mistakes and little else.

1. Call `asyncapi_diagnostics`. **Every finding goes into your report**, also one that looks minor, such as a listener
   that never gets its payload. Each is a separate problem. If you are sure that one is wrong, say so and why; never drop it
   in silence. Compare the number you report with `totalFound`.
2. Do not search again for the mistakes that the rules cover.
3. Read the listeners and senders for what no rule covers: an acknowledgement parameter that is never used, errors in what
   the handlers do, Spring RabbitMQ queues, exchanges and bindings declared as a `@Bean`, and STOMP in a project whose
   `MessageBrokerRegistry` is not in the sources (a caveat says so). `asyncapi_endpoints` says where they are.
4. `*.listener.self-loop` cannot see a condition that ends the loop. Read the listener: a retry that counts its attempts
   is not a mistake, and then say so.

## Reading the answers

- `addresses` are resolved names. `unresolvedAddresses` are expressions as the code spells them, for example
  `settings.orders_topic` or an f-string. A regular expression is there too: it needs no further reading.
- Endpoints are grouped by file, under `files[].endpoints[]`. A field that is missing means none, or `false`.
- An endpoint's own `addresses` are what it receives or sends; `replyTo` is where its return value goes. That reply is
  also listed as a send of its own, with `reply: true`.
- In `asyncapi_topology` a place is written `symbol (file:line)`; `files` has the full paths.
- A class-level listener is listed once for the class and once for each of its handler methods.
- Suffixes in brackets such as `[list]`, `[stream]`, `[exchange]`, `[routing key]` or `[pattern]` tell kinds of address apart. They
  are not part of the name.
- `confidence: through-an-interface` marks a call chain that was inferred. `readSource` has the place to check.
- `coverage` is about the whole scope and protocol, not only what `address` or `payloadType` matched: a destination that is
  decided at runtime may be the address you asked for.
- `caveats` say what else to know, such as Spring profiles that were not used. Pass on what you could not settle.

## What the tools do not cover

`complete` means that kurkikr knows of no gap, within what it reads. Say so in a report when these matter:

- **Links that exist only in the broker** (bindings, subscriptions, bridges) are not in the source, so a flow may go on
  where the tools show its end. For Amazon SNS a caveat names the topic and the project's endpoints and queues that may be
  subscribed to it. They are candidates: do not report one as the next step without finding the subscription.
- **Other libraries.** Quarkus, Micronaut, Spring Cloud Stream and plain client libraries are not read. `readSource` names
  the files that import the common ones, but an empty answer is never proof that something is absent.
- **Long call chains.** A send is followed up to 5 calls below its listener.

## When a call fails

An answer with `isError` has a `reason`:

- `invalid_argument`: the message lists valid values. Correct the call once.
- `not_found`: the path or the scope's file does not exist.
- `internal_error`: nothing was checked. Never report it as a clean result.

If the server does not connect at all, its license is the usual cause: ask the user to run `kurkikr license status` in a
terminal. Until then, search the code directly and say that kurkikr was not used.
