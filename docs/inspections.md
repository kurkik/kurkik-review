# Inspection catalog

Every inspection `kurkikr` implements: 125 rule ids, under 19 inspection names.

- [Frameworks and protocols](#frameworks-and-protocols)
- [How to read an entry](#how-to-read-an-entry)
- [Spring](#spring): [Kafka](#spring--apache-kafka), [RabbitMQ](#spring--rabbitmq-amqp), [JMS](#spring--jms), [Pulsar](#spring--apache-pulsar), [SNS](#spring--amazon-sns), [SQS](#spring--amazon-sqs), [STOMP](#spring--stomp)
- [Every protocol](#every-protocol): [listener loops](#listener-loops), [routers and brokers that nothing starts](#routers-and-brokers-that-nothing-starts), [manual acknowledgement](#manual-acknowledgement)
- [FastStream](#faststream): [Kafka](#faststream--apache-kafka), [RabbitMQ](#faststream--rabbitmq), [MQTT](#faststream--mqtt), [NATS](#faststream--nats), [Redis](#faststream--redis)

## Frameworks and protocols

Detection (APIs, topology) covers more than the inspections do.

| Framework | Languages | Protocol | Detected | Inspection names | Rules |
|---|---|---|---|---|---:|
| Spring | Java, Kotlin | Apache Kafka | yes | `KafkaListener` | 16 |
| Spring | Java, Kotlin | RabbitMQ (AMQP) | yes | `RabbitListener`, `RabbitSend` | 25 |
| Spring | Java, Kotlin | JMS | yes | `JmsListener`, `JmsSend` | 4 |
| Spring | Java, Kotlin | Apache Pulsar | yes | `PulsarListener` | 8 |
| Spring | Java, Kotlin | Amazon SNS | yes | `AmazonSns` | 6 |
| Spring | Java, Kotlin | Amazon SQS | yes | `AmazonSqsListener`, `AmazonSqsSend` | 14 |
| Spring | Java, Kotlin | STOMP | yes | `StompMapping`, `StompSend`, `StompBroker` | 10 |
| FastStream | Python | Apache Kafka | yes | `FastStreamKafka` | 3 (same ids as Spring) |
| FastStream | Python | RabbitMQ (AMQP) | yes | `FastStreamRabbit` | 6 (5 with the same ids as Spring) |
| FastStream | Python | MQTT | yes | `FastStreamMqtt` | 8 |
| FastStream | Python | NATS | yes | `FastStreamNats` | 7 |
| FastStream | Python | Redis | yes | `FastStreamRedis` | 4 |

Spring has 83 rule ids and FastStream 28 entries. Three Kafka ids and five RabbitMQ ids appear under both, so there are
103 distinct ids.

Four more rules are shared by several protocols and are not in the table: manual acknowledgement (4 ids, reported under
`KafkaListener`, `AmazonSqsListener`, `PulsarListener` and `RabbitListener`), `SelfLoop` (8 ids, in Spring and FastStream)
and `FastStreamLifecycle` (2 rules for 5 protocols, 10 ids). See [Every protocol](#every-protocol). That makes 125 ids.

## How to read an entry

- **Heading**: the rule id, exactly as reported.
- **Severity and inspection**: `ERROR` or `WARNING`. No inspection uses `WEAK WARNING` or `INFO`, although
  `Severity` has both.
- **Quote**: the message from the code. `{name}` stands for a value the code fills in; `{who}` is `Class.method()`.
- **Examples**: the first block reports the rule, the block after "Fixed" reports nothing. A Java or Kotlin snippet
  with no class stands for members of any class.

What holds for all entries:

- There are no display names or long descriptions in `kurkikr`: the message is the only description text.
- Spring inspections match annotations by simple name. Imports are not needed for a finding.
- A send is recognised by the declared type of its receiver (`JmsTemplate`, `SqsTemplate`, ...), also through
  `ObjectProvider`, `ObjectFactory`, `Provider` or `Supplier`.
- Values holding `${...}` are resolved at startup and are not judged. SpEL (`#{...}`) is judged only when it reads one
  constant, `#{T(pkg.Class).CONST}`, and then by that constant's value.
- Spring inspections judge a value as detection resolves a destination: a literal, or a constant (`Topics.ORDERS`, a
  Java `static final` field, a Kotlin `const val` or `val` in an object, a companion or at top level, and
  concatenations of these). A message shows a constant's value with what it was read from: `'orders' (the value of
  Topics.ORDERS)`. A value that does not resolve is not judged, so the rule stays silent.
- FastStream inspections follow module-level constants, but not settings fields or f-strings. They check a channel
  with its router's prefix in front (see [FastStream](#faststream)).
- Test sources are not scanned (`src/test/`, `tests/`, `test_*.py`, `*_test.py`, `conftest.py`).

## Spring

### Spring · Apache Kafka

Inspection `KafkaListener` (the plugin's display name: "Problems with a @KafkaListener or @KafkaHandler").

#### `kafka.listener.no-destination`
ERROR · `KafkaListener`
> This listener names no topic through topics, topicPattern or topicPartitions, so the application will not start. Spring for Apache Kafka requires exactly one of them.

**Triggers:** a `@KafkaListener` with no non-empty `topics`, `topicPattern` or `topicPartitions`.

```java
@KafkaListener(id = "orders")
void onOrder(String payload) {}
```
Fixed:
```java
@KafkaListener(id = "orders", topics = "orders")
void onOrder(String payload) {}
```

#### `kafka.listener.multiple-destination-kinds`
ERROR · `KafkaListener`
> @KafkaListener accepts only one of topics, topicPattern or topicPartitions, and this one declares more than one ({kinds}). Spring for Apache Kafka refuses this at startup - keep the one your topic is actually named by and delete the rest.

**Triggers:** a `@KafkaListener` with two or more of `topics`, `topicPattern` and `topicPartitions` non-empty.

```java
@KafkaListener(topics = "orders", topicPattern = "orders\\..*")
void onOrder(String payload) {}
```
Fixed:
```java
@KafkaListener(topics = "orders")
void onOrder(String payload) {}
```

#### `kafka.topic.name-invalid`
ERROR · `KafkaListener`
> {shown} is not a topic name Apache Kafka accepts: at most 249 ASCII letters, digits, '.', '_' or '-', and never the literal name '.' or '..'

`{shown}` is `'{name}'`, or `'{value}' (the value of {expression})` for a constant or SpEL. The same holds for every
Spring message below that quotes a value.

**Triggers:** a name in `topics` or in `@TopicPartition(topic = ...)` that is longer than 249 characters, holds another
character, or is `.` or `..`. A constant, and SpEL of the form `#{T(pkg.Class).CONST}`, is judged by the constant's
value.

```java
@KafkaListener(topics = "broken orders!")
void onOrder(String payload) {}
```
```java
class Topics { static final String BAD = "messages public"; }
class Listener {
    @KafkaListener(topics = "#{T(Topics).BAD}")
    void onMessage(String payload) {}

    @KafkaListener(topics = Topics.BAD)
    void onOther(String payload) {}
}
```
```kotlin
@KafkaListener(topicPartitions = [TopicPartition(topic = "..", partitions = ["0"])])
fun onOrder(payload: String) {}
```
Fixed:
```java
@KafkaListener(topics = "broken.orders")
void onOrder(String payload) {}
```

#### `kafka.listener.concurrency-not-an-integer`
ERROR · `KafkaListener`
> {shown} is not a number, so Spring for Apache Kafka cannot read concurrency. Write a number, or a property placeholder that resolves to one at startup.

**Triggers:** a `concurrency` that does not parse as an integer.

```java
@KafkaListener(topics = "orders", concurrency = "many")
void onOrder(String payload) {}
```
Fixed:
```java
@KafkaListener(topics = "orders", concurrency = "${app.concurrency:3}")
void onOrder(String payload) {}
```

#### `kafka.listener.concurrency-not-positive`
ERROR · `KafkaListener`
> Spring for Apache Kafka requires concurrency greater than 0 - a listener with {n} would run no consumer at all and never receive anything.

**Triggers:** a `concurrency` of 0 or less. The message says "0" also for a negative value.

```java
@KafkaListener(topics = "orders", concurrency = "0")
void onOrder(String payload) {}
```
Fixed:
```java
@KafkaListener(topics = "orders", concurrency = "1")
void onOrder(String payload) {}
```

#### `kafka.listener.non-unique-group-id`
WARNING · `KafkaListener`
> Another @KafkaListener also subscribes to one of these topics with the same group id ('{group}'). Consumers sharing a group id split a topic's partitions between them rather than each receiving every message - if both listeners are meant to independently process everything, give them different group ids.

**Triggers:** two method-level listeners anywhere in the project with a `groupId` in common and a topic in `topics` in
common (by value, or by placeholder for `${...}`). Each one is reported. Class-level listeners are not counted.

```java
@KafkaListener(topics = "orders", groupId = "shop")
void bill(String payload) {}

@KafkaListener(topics = "orders", groupId = "shop")
void ship(String payload) {}
```
Fixed:
```java
@KafkaListener(topics = "orders", groupId = "billing")
void bill(String payload) {}

@KafkaListener(topics = "orders", groupId = "shipping")
void ship(String payload) {}
```

#### `kafka.listeners.empty`
WARNING · `KafkaListener`
> @KafkaListeners declares no @KafkaListener inside it, so this subscribes to nothing. Spring Kafka does not reject this - it simply never registers a listener here, and no message will ever reach this method.

**Triggers:** an empty `@KafkaListeners` on a method or a class.

```java
@KafkaListeners({})
void onOrder(String payload) {}
```
Fixed:
```java
@KafkaListeners({@KafkaListener(topics = "orders")})
void onOrder(String payload) {}
```

#### `kafka.listener.class-without-handlers`
ERROR · `KafkaListener`
> '{class}' subscribes to a topic but declares no @KafkaHandler method, so Spring Kafka refuses to start: "No Kafka listener methods in bean". Add a @KafkaHandler method, or move @KafkaListener onto the method that should receive.

**Triggers:** a class-level `@KafkaListener` and no `@KafkaHandler` method in the class.

```java
@KafkaListener(topics = "orders")
class OrderListener {
    void handle(String payload) {}
}
```
Fixed:
```java
@KafkaListener(topics = "orders")
class OrderListener {
    @KafkaHandler
    void handle(String payload) {}
}
```

#### `kafka.handler.without-listener`
ERROR · `KafkaListener`
> This handler belongs to no subscription: its class declares no class-level @KafkaListener, so Spring Kafka never scans for @KafkaHandler methods here and this one is never invoked.

**Triggers:** a `@KafkaHandler` in a class with no class-level `@KafkaListener`.

```java
class OrderListener {
    @KafkaHandler
    void handle(String payload) {}
}
```
Fixed:
```java
@KafkaListener(topics = "orders")
class OrderListener {
    @KafkaHandler
    void handle(String payload) {}
}
```

#### `kafka.handler.duplicate-default`
ERROR · `KafkaListener`
> '{class}' declares more than one default @KafkaHandler. Spring Kafka does not reject this - it silently keeps only the last one it processes and ignores every earlier one, which usually is not the one you meant to keep.

**Triggers:** a listener class with several `@KafkaHandler(isDefault = true)`; every one but the last is reported.

```java
@KafkaListener(topics = "orders")
class OrderListener {
    @KafkaHandler(isDefault = true)
    void first(String payload) {}

    @KafkaHandler(isDefault = true)
    void second(Integer payload) {}
}
```
Fixed:
```java
@KafkaListener(topics = "orders")
class OrderListener {
    @KafkaHandler
    void first(String payload) {}

    @KafkaHandler(isDefault = true)
    void second(Integer payload) {}
}
```

#### `kafka.handler.ambiguous-payload-type`
ERROR · `KafkaListener`
> Two or more @KafkaHandler methods in '{class}' take a {type} payload. The first message of that type to arrive throws "Ambiguous methods for payload type" - Spring Kafka cannot tell these methods apart, since only the erased parameter type is compared, not its generic arguments.

**Triggers:** two handlers of one class-level listener whose payload parameters erase to the same type. `Message<T>` and
`ConsumerRecord<K, V>` count as `T` and `V`. Default handlers are included. Each method is reported.

```java
@KafkaListener(topics = "orders")
class OrderListener {
    @KafkaHandler
    void names(List<String> payload) {}

    @KafkaHandler
    void numbers(List<Integer> payload) {}
}
```
Fixed:
```java
@KafkaListener(topics = "orders")
class OrderListener {
    @KafkaHandler
    void names(String payload) {}

    @KafkaHandler
    void numbers(Integer payload) {}
}
```

#### `kafka.reply.void-method`
ERROR · `KafkaListener`
> This @SendTo can never send anything: the method returns nothing, and with no errorHandler configured, nothing else can supply a result to send either. (@SendTo on a void method is fine when paired with an errorHandler that itself returns the reply on failure.)

**Triggers:** `@SendTo` on a `void` listener method with no `errorHandler`; or a class-level `@SendTo`, reported once
for each `void` method it covers.

```java
@KafkaListener(topics = "orders")
@SendTo("orders.results")
void onOrder(String payload) {}
```
```kotlin
@KafkaListener(topics = ["orders"])
@SendTo("orders.results")
fun onOrder(payload: String) {}
```
Fixed:
```java
@KafkaListener(topics = "orders")
@SendTo("orders.results")
String onOrder(String payload) { return payload; }
```

#### `kafka.listener.no-parameters`
ERROR · `KafkaListener`
> Listener {who} receives nothing: it declares no parameters

**Triggers:** a method-level listener with no parameters.

```java
@KafkaListener(topics = "orders")
void onOrder() {}
```
Fixed:
```java
@KafkaListener(topics = "orders")
void onOrder(String payload) {}
```

#### `kafka.listener.headers-only-parameter`
ERROR · `KafkaListener`
> Listener {who} receives headers but no payload: its only parameter carries header values

**Triggers:** the only parameter is `@Header` or `@Headers`.

```java
@KafkaListener(topics = "orders")
void onOrder(@Header("kafka_receivedMessageKey") String key) {}
```
Fixed:
```java
@KafkaListener(topics = "orders")
void onOrder(String payload, @Header("kafka_receivedMessageKey") String key) {}
```

#### `kafka.listener.no-payload-parameter`
ERROR · `KafkaListener`
> Listener {who} receives no payload: every parameter carries headers or framework objects

> Listener {who} has {count} parameters that could be the payload and none is annotated @Payload

**Triggers:** with no `@Payload` parameter, zero or several candidates are left after headers and framework types
(`Acknowledgment`, `Consumer`, `ConsumerRecordMetadata`, `MessageHeaders`, `Headers`, `Channel`, `Session`,
`Continuation`). `ConsumerRecord` is a candidate.

```java
@KafkaListener(topics = "orders")
void onOrder(String first, String second) {}
```
```java
@KafkaListener(topics = "orders")
void onOrder(@Header("kafka_receivedMessageKey") String key, Acknowledgment acknowledgment) {}
```
Fixed:
```java
@KafkaListener(topics = "orders")
void onOrder(@Payload String first, String second) {}
```

#### `kafka.consumer-record.missing-type-arguments`
ERROR · `KafkaListener`
> Listener {who} declares a raw ConsumerRecord, so neither the key nor the payload type can be read

**Triggers:** a parameter typed `ConsumerRecord` with no type arguments.

```java
@KafkaListener(topics = "orders")
void onOrder(ConsumerRecord record) {}
```
Fixed:
```java
@KafkaListener(topics = "orders")
void onOrder(ConsumerRecord<String, String> record) {}
```

The last four rules look at method-level listeners only, not at `@KafkaHandler` methods.

### Spring · RabbitMQ (AMQP)

These rules are `kurkikr`'s own: the plugin has none for
Spring RabbitMQ. They follow the [Spring AMQP reference](https://docs.spring.io/spring-amqp/reference/amqp.html), and what
Spring and the broker do was read in the sources of Spring AMQP 4.0 and of the RabbitMQ server.

Inspections `RabbitListener` (`@RabbitListener`, `@RabbitHandler` and what they declare) and `RabbitSend` (sends through
`AmqpTemplate` and its implementations). Queues, exchanges and bindings that are declared as a `@Bean` are not checked.
Listeners inside `@RabbitListeners` are. See also [listener loops](#listener-loops) and
[manual acknowledgement](#manual-acknowledgement).

A listener method without a payload parameter is not reported, unlike for Kafka: Spring AMQP calls it.

#### `amqp.listener.multiple-destination-kinds`
ERROR · `RabbitListener`
> @RabbitListener takes only one of queues, queuesToDeclare or bindings, and this one has {kinds}. The application does not start.

**Triggers:** a `@RabbitListener` with two or three of `queues`, `queuesToDeclare` and `bindings`.
```java
@RabbitListener(queues = "orders", queuesToDeclare = @Queue("orders"))
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(queuesToDeclare = @Queue("orders"))
void onOrder(String payload) {}
```

#### `amqp.listener.no-queues`
WARNING · `RabbitListener`
> This listener names no queue through queues, queuesToDeclare or bindings. Spring AMQP starts it anyway, and it receives nothing.

**Triggers:** a `@RabbitListener` with no `queues`, `queuesToDeclare` or `bindings`, and no `id`: with an `id`, code can add queues to the container later.
```java
@RabbitListener(concurrency = "2")
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(queues = "orders", concurrency = "2")
void onOrder(String payload) {}
```

#### `amqp.listener.concurrency-invalid`
ERROR · `RabbitListener`
> {shown} is not a concurrency Spring AMQP accepts: write a number ("5") or a range ("3-5"), without spaces, or a placeholder that resolves to one.

**Triggers:** `concurrency` that is not a number or a range, is below 1, or has its bounds swapped. Also a range on a listener in a direct container: `spring.rabbitmq.listener.type=direct`, or a factory `@Bean` that returns `DirectRabbitListenerContainerFactory`.
```java
@RabbitListener(queues = "orders", concurrency = "3 - 5")
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(queues = "orders", concurrency = "3-5")
void onOrder(String payload) {}
```

#### `amqp.listener.exclusive-with-concurrency`
ERROR · `RabbitListener`
> An exclusive listener is the only consumer of its queue, so Spring AMQP refuses more than one: "When the consumer is exclusive, the concurrency must be 1".

**Triggers:** `exclusive = true` with a concurrency, or an upper bound, above 1. A concurrency set on the container factory is not seen.
```java
@RabbitListener(queues = "orders", exclusive = true, concurrency = "2")
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(queues = "orders", exclusive = true)
void onOrder(String payload) {}
```

#### `amqp.listener.priority-not-an-integer`
ERROR · `RabbitListener`
> {shown} is not a consumer priority: Spring AMQP reads it as an integer, and the application does not start.

**Triggers:** `priority` that is not a whole number.
```java
@RabbitListener(queues = "orders", priority = "high")
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(queues = "orders", priority = "10")
void onOrder(String payload) {}
```

#### `amqp.listener.unknown-ack-mode`
ERROR · `RabbitListener`
> {shown} is not an acknowledge mode. Spring AMQP has NONE, MANUAL and AUTO, in capitals, and does not start with anything else.

**Triggers:** a `@RabbitListener` whose `ackMode` is not a mode Spring AMQP knows, also one in lower case.
```java
@RabbitListener(queues = "orders", ackMode = "auto")
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(queues = "orders", ackMode = "AUTO")
void onOrder(String payload) {}
```

#### `amqp.listener.batch-without-list-parameter`
ERROR · `RabbitListener`
> This listener takes a batch, but its parameter is {type}. Spring AMQP refuses that: "a batch listener must consume a List<?> or Collection<?>".

**Triggers:** `batch = "true"` and a payload parameter that is no `List` or `Collection`. A batch listener set up on the container factory is not seen.
```java
@RabbitListener(queues = "orders", batch = "true")
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(queues = "orders", batch = "true")
void onOrders(List<String> payloads) {}
```

#### `amqp.listener.class-without-handlers`
ERROR · `RabbitListener`
> '{class}' has a class-level @RabbitListener but no @RabbitHandler method. Spring AMQP does not reject this: it registers no listener for the class, and nothing reads the queue.

**Triggers:** a class-level `@RabbitListener` with no `@RabbitHandler` method in the class or its base classes.
```java
@RabbitListener(queues = "orders")
class Orders {
    void onOrder(String payload) {}
}
```
Fixed:
```java
@RabbitListener(queues = "orders")
class Orders {
    @RabbitHandler void onOrder(String payload) {}
}
```

#### `amqp.handler.without-listener`
ERROR · `RabbitListener`
> This handler belongs to no listener: its class has no class-level @RabbitListener, and Spring AMQP looks for @RabbitHandler methods only in classes that have one. This method is never called.

**Triggers:** a `@RabbitHandler` in a class with no class-level `@RabbitListener`, none on a base class and none on a subclass.
```java
@RabbitHandler
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(queues = "orders")
void onOrder(String payload) {}
```

#### `amqp.handler.duplicate-default`
ERROR · `RabbitListener`
> '{class}' has more than one default @RabbitHandler, so the application does not start: "Only one @RabbitHandler can be marked 'isDefault'".

**Triggers:** a listener class with several default `@RabbitHandler` methods; each one after the first is reported.
```java
@RabbitListener(queues = "orders")
class Orders {
    @RabbitHandler(isDefault = true) void onOrder(Order order) {}
    @RabbitHandler(isDefault = true) void onOther(Object other) {}
}
```
Fixed:
```java
@RabbitListener(queues = "orders")
class Orders {
    @RabbitHandler void onOrder(Order order) {}
    @RabbitHandler(isDefault = true) void onOther(Object other) {}
}
```

#### `amqp.handler.no-payload-parameter`
ERROR · `RabbitListener`
> {who} is never called: Spring AMQP chooses a @RabbitHandler by the parameter that takes the converted payload, and this one has none. For the raw Message, put @RabbitListener on the method instead.

**Triggers:** a handler that is not the default one, whose parameters are all `@Header`, `Message`, `MessageProperties`, `MessageHeaders` or `Channel`.
```java
@RabbitListener(queues = "orders")
class Orders {
    @RabbitHandler void onOrder(Message message) {}
}
```
Fixed:
```java
@RabbitListener(queues = "orders")
class Orders {
    @RabbitHandler void onOrder(Order order) {}
}
```

#### `amqp.handler.ambiguous-payload-type`
ERROR · `RabbitListener`
> This @RabbitHandler is one of several that take a {type} payload in '{class}'. The first message that fits two of them fails with "Ambiguous methods for payload type"; only the erased class is compared.

**Triggers:** two handlers, neither the default one, with the same erased payload type; or one that takes `Object` (Kotlin's `Any`) next to another.
```java
@RabbitListener(queues = "orders")
class Orders {
    @RabbitHandler void onOrder(Order order) {}
    @RabbitHandler void onOther(Object other) {}
}
```
Fixed:
```java
@RabbitListener(queues = "orders")
class Orders {
    @RabbitHandler void onOrder(Order order) {}
    @RabbitHandler(isDefault = true) void onOther(Object other) {}
}
```

#### `amqp.reply.void-method`
ERROR · `RabbitListener`
> This @SendTo can never send anything: the method returns nothing, and no errorHandler or returnExceptions is set that could supply a reply instead.

**Triggers:** `@SendTo` on a listener or handler method that returns nothing.
```java
@RabbitListener(queues = "orders")
@SendTo("status")
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(queues = "orders")
@SendTo("status")
String onOrder(String payload) { return "ok"; }
```

#### `amqp.reply.multiple-destinations`
ERROR · `RabbitListener`
> @SendTo names {n} destinations. Spring AMQP sends a reply to one address and refuses more: "one destination must be set".

**Triggers:** more than one value in `@SendTo` on a listener.
```java
@RabbitListener(queues = "orders")
@SendTo({"status", "audit"})
String onOrder(String payload) { return "ok"; }
```
Fixed:
```java
@RabbitListener(queues = "orders")
@SendTo("replies/status")
String onOrder(String payload) { return "ok"; }
```

#### `amqp.queue.name-reserved`
ERROR · `RabbitListener`
> Queue {shown} starts with 'amq.', which RabbitMQ keeps for itself. Spring's RabbitAdmin skips such a queue without a warning, so it is never created and the listener has nothing to read.

**Triggers:** a `@Queue` whose name starts with `amq.`, unless `declare = "false"`. A name in `queues` declares nothing and is not checked.
```java
@RabbitListener(queuesToDeclare = @Queue("amq.orders"))
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(queuesToDeclare = @Queue("orders"))
void onOrder(String payload) {}
```

#### `amqp.queue.durable-required`
ERROR · `RabbitListener`
> A {kind} queue is always durable, shared and kept, and this one is declared {properties}. RabbitMQ refuses it with PRECONDITION_FAILED.

**Triggers:** `x-queue-type` is `quorum` or `stream`, and the queue is not durable, exclusive or auto-delete. A `@Queue` without a name is all three by default.
```java
@RabbitListener(queuesToDeclare = @Queue(name = "orders", durable = "false",
        arguments = @Argument(name = "x-queue-type", value = "quorum")))
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(queuesToDeclare = @Queue(name = "orders",
        arguments = @Argument(name = "x-queue-type", value = "quorum")))
void onOrder(String payload) {}
```

#### `amqp.queue.argument-invalid`
ERROR · `RabbitListener`
> RabbitMQ takes {name} only as an integer, and this @Argument sends it as java.lang.String, the default type. The queue is refused with PRECONDITION_FAILED. Set type = "java.lang.Integer".

**Triggers:** an argument that RabbitMQ takes only as a number (`x-message-ttl`, `x-expires`, `x-max-length`, `x-max-priority`...) or as a boolean (`x-single-active-consumer`), sent as another type; an unknown `x-overflow`; `x-dead-letter-routing-key` without `x-dead-letter-exchange`.
```java
@RabbitListener(queuesToDeclare = @Queue(name = "orders",
        arguments = @Argument(name = "x-message-ttl", value = "60000")))
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(queuesToDeclare = @Queue(name = "orders",
        arguments = @Argument(name = "x-message-ttl", value = "60000", type = "java.lang.Integer")))
void onOrder(String payload) {}
```

#### `amqp.exchange.name-missing`
ERROR · `RabbitListener`
> This binding's exchange has no name, so the application does not start: "Exchange name required". The default exchange needs no binding: use queuesToDeclare.

**Triggers:** an `@Exchange` with no name or a blank one.
```java
@RabbitListener(bindings = @QueueBinding(value = @Queue("orders"), exchange = @Exchange(type = "topic"), key = "orders.*"))
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(bindings = @QueueBinding(value = @Queue("orders"), exchange = @Exchange(value = "shop", type = "topic"), key = "orders.*"))
void onOrder(String payload) {}
```

#### `amqp.exchange.name-reserved`
ERROR · `RabbitListener`
> Exchange {shown} starts with 'amq.', which RabbitMQ keeps for its own exchanges: declaring it fails with ACCESS_REFUSED.

**Triggers:** an `@Exchange` whose name starts with `amq.` and is not one that RabbitMQ has from the start, unless `declare = "false"`.
```java
@RabbitListener(bindings = @QueueBinding(value = @Queue("orders"), exchange = @Exchange("amq.shop"), key = "orders"))
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(bindings = @QueueBinding(value = @Queue("orders"), exchange = @Exchange("amq.direct"), key = "orders"))
void onOrder(String payload) {}
```

#### `amqp.exchange.type-unknown`
ERROR · `RabbitListener`
> RabbitMQ writes exchange types in lower case and knows no type {shown}: declaring the exchange fails with "unknown exchange type". Write "{type}".

**Triggers:** an exchange type that is a known one in the wrong case, such as `DIRECT` or `Topic`. Other names may be a plugin's type and are not judged.
```java
@RabbitListener(bindings = @QueueBinding(value = @Queue("orders"), exchange = @Exchange(value = "shop", type = "TOPIC"), key = "orders.*"))
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(bindings = @QueueBinding(value = @Queue("orders"), exchange = @Exchange(value = "shop", type = ExchangeTypes.TOPIC), key = "orders.*"))
void onOrder(String payload) {}
```

#### `amqp.binding.routing-key-ignored`
WARNING · `RabbitListener`
> A {kind} exchange does not route by key, so this routing key changes nothing. Remove it, or use a direct or topic exchange if the key should select messages.

**Triggers:** a `key` on a binding to a fanout or headers exchange.
```java
@RabbitListener(bindings = @QueueBinding(value = @Queue("orders"), exchange = @Exchange(value = "shop", type = ExchangeTypes.FANOUT), key = "orders"))
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(bindings = @QueueBinding(value = @Queue("orders"), exchange = @Exchange(value = "shop", type = ExchangeTypes.FANOUT)))
void onOrder(String payload) {}
```

#### `amqp.binding.routing-key-missing`
WARNING · `RabbitListener`
> This binds the queue to a {kind} exchange without a key, so only messages sent with an empty routing key reach it.

**Triggers:** no `key` on a binding to a direct or topic exchange. An `@Exchange` is direct unless it says otherwise.
```java
@RabbitListener(bindings = @QueueBinding(value = @Queue("orders"), exchange = @Exchange("shop")))
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(bindings = @QueueBinding(value = @Queue("orders"), exchange = @Exchange("shop"), key = "orders"))
void onOrder(String payload) {}
```

#### `amqp.binding.wildcard-not-matched`
WARNING · `RabbitListener`
> Routing key {shown} has a wildcard, but the exchange is direct, the type an @Exchange has by default: it compares keys as they are, so only a message sent with exactly this key arrives. Wildcards need type = "topic".

**Triggers:** `*` or `#` in the key of a direct exchange; or, on a topic exchange, as a part of a word (`orders*`).
```java
@RabbitListener(bindings = @QueueBinding(value = @Queue("orders"), exchange = @Exchange("shop"), key = "orders.*"))
void onOrder(String payload) {}
```
Fixed:
```java
@RabbitListener(bindings = @QueueBinding(value = @Queue("orders"), exchange = @Exchange(value = "shop", type = "topic"), key = "orders.*"))
void onOrder(String payload) {}
```

#### `amqp.name.too-long`
ERROR · `RabbitListener`, `RabbitSend`
> This {what} is {bytes} bytes long; AMQP carries queue names, exchange names and routing keys as short strings of at most 255 bytes, so it cannot be sent to RabbitMQ.

**Triggers:** a queue, an exchange or a routing key, listened to, declared or sent to, of more than 255 bytes.

#### `amqp.send.wildcard-in-routing-key`
WARNING · `RabbitSend`
> This sends with routing key {shown}. Wildcards work only in a binding: in a sent message '*' and '#' are ordinary characters, so bindings for concrete keys do not match it.

**Triggers:** a send through `AmqpTemplate`, `RabbitTemplate`, `RabbitOperations` or `AsyncRabbitTemplate` whose routing key has `*` or `#` as a whole word.
```java
class Sender {
    private AmqpTemplate amqp;
    void send(Order order) { amqp.convertAndSend("shop", "orders.*", order); }
}
```
Fixed:
```java
class Sender {
    private AmqpTemplate amqp;
    void send(Order order) { amqp.convertAndSend("shop", "orders.created", order); }
}
```

### Spring · JMS

Inspections `JmsListener` ("Problems with a @JmsListener") and `JmsSend` ("Problems with a JMS send").

#### `jms.listener.no-destination`
ERROR · `JmsListener`
> This listener names no destination, so it has no queue or topic to receive from. Give it one through destination.

**Triggers:** a `@JmsListener` whose `destination` is absent or blank.

```java
@JmsListener(destination = "")
void onOrder(String payload) {}
```
Fixed:
```java
@JmsListener(destination = "orders")
void onOrder(String payload) {}
```

#### `jms.listener.selector-invalid`
ERROR · `JmsListener`
> {shown} is not a valid JMS message selector: its quotes or parentheses do not balance, which the provider's selector parser will refuse with an InvalidSelectorException.

**Triggers:** a `selector` with an unclosed quote or unbalanced parentheses.

```java
@JmsListener(destination = "orders", selector = "type = 'express")
void onOrder(String payload) {}
```
Fixed:
```java
@JmsListener(destination = "orders", selector = "(type = 'it''s') AND urgent = TRUE")
void onOrder(String payload) {}
```

#### `jms.listener.concurrency-invalid`
ERROR, or WARNING for a range with the lower bound above the upper one · `JmsListener`
> {shown} is not a concurrency Spring JMS accepts: write a number ('5') or a range ('5-10'), or a property placeholder that resolves to one.

> Spring JMS requires concurrency greater than 0 and refuses to start a listener with {n}.

> The lower bound of concurrency ({lo}) is greater than its upper bound ({hi}). Spring JMS does not refuse this: its default container ignores the upper bound and always runs {lo} consumers.

**Triggers:** a `concurrency` that is neither a number nor a range; a number of 0 or less, or a range with a
bound of 0; a range with the lower bound above the upper one.

```java
@JmsListener(destination = "orders", concurrency = "many")
void onText(String payload) {}
```
```java
@JmsListener(destination = "orders", concurrency = "0")
void onZero(String payload) {}
```
```java
@JmsListener(destination = "orders", concurrency = "10-5")
void onRange(String payload) {}
```
Fixed:
```java
@JmsListener(destination = "orders", concurrency = "5-10")
void onOrder(String payload) {}
```

#### `jms.send.no-destination`
ERROR · `JmsSend`
> This send names a blank destination, which the JMS provider refuses before the message is ever delivered.

**Triggers:** `convertAndSend`, `send`, `convertSendAndReceive` or `sendAndReceive` with two or more arguments, on a
`JmsTemplate`, `JmsMessagingTemplate` or `JmsOperations`, whose first argument is blank: a literal, a constant or an injected `@Value`.

```java
class Notifier {
    private JmsTemplate jms;
    void send(String order) { jms.convertAndSend("", order); }
}
```
```kotlin
class Notifier(private val jms: JmsTemplate) {
    fun send(order: String) { jms.convertAndSend("  ", order) }
}
```
Fixed:
```java
class Notifier {
    private JmsTemplate jms;
    void send(String order) { jms.convertAndSend("orders", order); }
}
```

### Spring · Apache Pulsar

Inspection `PulsarListener` ("Problems with a @PulsarListener or @PulsarReader").

#### `pulsar.listener.batch-without-list-parameter`
ERROR · `PulsarListener`
> batch = true hands this method a list, but its parameter is not a List or Messages - it can never receive what batch mode delivers

**Triggers:** `batch = true` and the payload parameter is neither `List` nor `Messages`.

```java
@PulsarListener(topics = "orders", batch = true)
void onOrders(String payload) {}
```
Fixed:
```java
@PulsarListener(topics = "orders", batch = true)
void onOrders(List<String> payloads) {}
```

#### `pulsar.listener.concurrency-not-an-integer`
ERROR · `PulsarListener`
> {shown} is not a number, so Spring for Apache Pulsar cannot read concurrency. Write a number, or a property placeholder that resolves to one.

**Triggers:** a `concurrency` that does not parse as an integer.

```java
@PulsarListener(topics = "orders", concurrency = "many")
void onOrder(String payload) {}
```
Fixed:
```java
@PulsarListener(topics = "orders", concurrency = "${app.concurrency}")
void onOrder(String payload) {}
```

#### `pulsar.listener.concurrency-on-exclusive-subscription`
ERROR · `PulsarListener`
> A listener with concurrency {n} needs a non-exclusive subscription - Failover, Shared or Key_Shared - since an exclusive one only ever holds one consumer

**Triggers:** `concurrency` above 1 with `subscriptionType` absent or `Exclusive`.

```java
@PulsarListener(topics = "orders", concurrency = "3")
void onOrder(String payload) {}
```
Fixed:
```java
@PulsarListener(topics = "orders", concurrency = "3", subscriptionType = SubscriptionType.Shared)
void onOrder(String payload) {}
```

#### `pulsar.listener.dead-letter-policy-on-unsupported-subscription`
ERROR · `PulsarListener`
> Apache Pulsar's dead letter topic only works on a Shared or Key_Shared subscription, and this one is {type}

**Triggers:** `deadLetterPolicy` with a `subscriptionType` other than `Shared` or `Key_Shared` (absent counts as
`Exclusive`). Pulsar redelivers to a dead letter topic on those two types only.

```java
@PulsarListener(topics = "orders", deadLetterPolicy = "deadLetters")
void onOrder(String payload) {}
```
Fixed:
```java
@PulsarListener(topics = "orders", deadLetterPolicy = "deadLetters", subscriptionType = SubscriptionType.Shared)
void onOrder(String payload) {}
```

#### `pulsar.listener.properties-entry-malformed`
ERROR · `PulsarListener`
> {shown} is not a key=value native Pulsar property

**Triggers:** a `properties` entry without `=`.

```java
@PulsarListener(topics = "orders", properties = "receiverQueueSize")
void onOrder(String payload) {}
```
Fixed:
```java
@PulsarListener(topics = "orders", properties = "receiverQueueSize=100")
void onOrder(String payload) {}
```

#### `pulsar.reader.no-topics`
ERROR · `PulsarListener`
> This reader names no topic, so it will not start. Give it one through topics.

**Triggers:** a `@PulsarReader` with neither `topics` nor `value`.

```java
@PulsarReader(startMessageId = "earliest")
void read(String payload) {}
```
Fixed:
```java
@PulsarReader(topics = "orders", startMessageId = "earliest")
void read(String payload) {}
```

#### `pulsar.reader.no-start-message-id`
ERROR · `PulsarListener`
> This reader names no starting message and no readerCustomizer, so it will not start. Set startMessageId to earliest or latest, or supply a readerCustomizer.

**Triggers:** no `startMessageId` and no `readerCustomizer`. A `startMessageId` that is given is never reported here,
even when it cannot be resolved (a placeholder, or a constant outside the scanned sources).

```java
@PulsarReader(topics = "orders")
void read(String payload) {}
```
Fixed:
```java
@PulsarReader(topics = "orders", readerCustomizer = "readerCustomizer")
void read(String payload) {}
```
```java
class Start { static final String FROM = "earliest"; }
class Reader {
    @PulsarReader(topics = "orders", startMessageId = Start.FROM)
    void read(String payload) {}
}
```

#### `pulsar.reader.start-message-id-invalid`
ERROR · `PulsarListener`
> {shown} is not a starting message id Spring for Apache Pulsar accepts: use earliest or latest, or a readerCustomizer for anything else

**Triggers:** a `startMessageId` other than `earliest` or `latest`, ignoring case; a constant is judged by its value.

```java
@PulsarReader(topics = "orders", startMessageId = "yesterday")
void read(String payload) {}
```
```kotlin
class Reader {
    companion object { const val FROM = "yesterday" }

    @PulsarReader(topics = ["orders"], startMessageId = FROM)
    fun read(payload: String) {}
}
```
Fixed:
```java
@PulsarReader(topics = "orders", startMessageId = "latest")
void read(String payload) {}
```

### Spring · Amazon SNS

Inspection `AmazonSns` ("Problems with Amazon SNS"). Publish rules look at `sendNotification`, `convertAndSend` and
`send` with two or more arguments on an `SnsTemplate` or `SnsOperations`.

#### `sns.topic.name-invalid`
ERROR · `AmazonSns`
> {shown} is not a topic name Amazon SNS accepts: at most 256 characters of letters, digits, hyphens and underscores, optionally ending .fifo

**Triggers:** a topic, not an ARN, with another character or a name over 251 characters before an optional
`.fifo`.

```java
class Publisher {
    private SnsTemplate sns;
    void publish(String order) { sns.sendNotification("broken topic", order, "Subject"); }
}
```
Fixed:
```java
class Publisher {
    private SnsTemplate sns;
    void publish(String order) { sns.sendNotification("orders", order, "Subject"); }
}
```

#### `sns.subject.too-long`
ERROR · `AmazonSns`
> Amazon SNS accepts a subject of at most 100 characters, and this one is {length}

**Triggers:** a subject over 100 characters: the third argument of `sendNotification`, or `.subject("...")` in
the second argument.

```java
class Publisher {
    private SnsTemplate sns;
    void publish(String order) {
        sns.sendNotification("orders", order, "This subject keeps going on and on until it is well past the hundred characters that Amazon SNS allows it");
    }
}
```
Fixed:
```java
class Publisher {
    private SnsTemplate sns;
    void publish(String order) { sns.sendNotification("orders", order, "Order shipped"); }
}
```

#### `sns.subject.invalid`
ERROR · `AmazonSns`
> Amazon SNS accepts a subject without line breaks or control characters, and this one has one

**Triggers:** a subject that holds a line break or another control character. Any other UTF-8 text is fine
([SNS Publish](https://docs.aws.amazon.com/sns/latest/api/API_Publish.html)).

```java
class Publisher {
    private SnsTemplate sns;
    void publish(String order) { sns.sendNotification("orders", SnsNotification.builder(order).subject("Order\nshipped").build()); }
}
```
Fixed:
```java
class Publisher {
    private SnsTemplate sns;
    void publish(String order) { sns.sendNotification("orders", SnsNotification.builder(order).subject("Order shipped").build()); }
}
```

#### `sns.fifo.attribute-on-standard-topic`
ERROR · `AmazonSns`
> Amazon SNS accepts a deduplication id only on a FIFO topic, and '{name}' is not one - its name would have to end .fifo

**Triggers:** a topic (name or ARN) without `.fifo`, and `.deduplicationId(` in the second argument. A message
group is fine: SNS passes it to standard SQS queues, where it turns on
[fair queues](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-fair-queues.html).

```java
class Publisher {
    private SnsTemplate sns;
    void publish(String order) { sns.sendNotification("orders", SnsNotification.builder(order).deduplicationId("id").build()); }
}
```
Fixed:
```java
class Publisher {
    private SnsTemplate sns;
    void publish(String order) { sns.sendNotification("orders.fifo", SnsNotification.builder(order).groupId("g").deduplicationId("id").build()); }
}
```

#### `sns.endpoint.outside-controller`
ERROR · `AmazonSns`
> This endpoint is not on a controller, so its notification parameters never bind and nothing reaches it

**Triggers:** `@NotificationMessageMapping`, `@NotificationSubscriptionMapping` or
`@NotificationUnsubscribeConfirmationMapping` in a class without `@Controller` or `@RestController`.

```java
@Component
class Endpoint {
    @NotificationMessageMapping(path = "/orders")
    void onMessage(@NotificationMessage String payload) {}
}
```
Fixed:
```java
@RestController
class Endpoint {
    @NotificationMessageMapping(path = "/orders")
    void onMessage(@NotificationMessage String payload) {}
}
```

#### `sns.subscription.without-status`
ERROR · `AmazonSns`
> This endpoint confirms nothing: without a NotificationStatus parameter it cannot call confirmSubscription()

**Triggers:** a `@NotificationSubscriptionMapping` method on a controller with no `NotificationStatus` parameter.

```java
@RestController
class Endpoint {
    @NotificationSubscriptionMapping
    void subscribe() {}
}
```
```kotlin
@RestController
class Endpoint {
    @NotificationSubscriptionMapping
    fun subscribe() {}
}
```
Fixed:
```java
@RestController
class Endpoint {
    @NotificationSubscriptionMapping
    void subscribe(NotificationStatus status) { status.confirmSubscription(); }
}
```

### Spring · Amazon SQS

Inspections `AmazonSqsListener` ("Problems with an @SqsListener") and `AmazonSqsSend` ("Problems with an Amazon SQS
send"). The attribute rules apply to method-level and class-level `@SqsListener`.

#### `sqs.listener.no-queues`
ERROR · `AmazonSqsListener`
> This listener names no queue, so the application will not start. Give it a queue through value or queueNames.

**Triggers:** neither `value` nor `queueNames` is non-empty.

```java
@SqsListener
void onOrder(String payload) {}
```
Fixed:
```java
@SqsListener("orders")
void onOrder(String payload) {}
```

#### `sqs.queue.name-invalid`
ERROR · `AmazonSqsListener`
> {shown} is not a queue name Amazon SQS accepts: at most 80 characters of letters, digits, hyphens and underscores, optionally ending .fifo

**Triggers:** a queue name over 80 characters or with another character. Values starting with `http` or `arn:`
are accepted.

```java
@SqsListener("broken queue!")
void onOrder(String payload) {}
```
Fixed:
```java
@SqsListener("orders.fifo")
void onOrder(String payload) {}
```

#### `sqs.listener.attribute-not-an-integer`
ERROR · `AmazonSqsListener`
> {shown} is not a number, so Spring Cloud AWS cannot read {attribute}. Write a number, or a property placeholder that resolves to one.

**Triggers:** a `maxConcurrentMessages`, `maxMessagesPerPoll`, `pollTimeoutSeconds` or
`messageVisibilitySeconds` that does not parse as an integer.

```java
@SqsListener(value = "orders", pollTimeoutSeconds = "ten")
void onOrder(String payload) {}
```
Fixed:
```java
@SqsListener(value = "orders", pollTimeoutSeconds = "10")
void onOrder(String payload) {}
```

#### `sqs.listener.max-concurrent-messages-not-positive`
ERROR · `AmazonSqsListener`
> A listener holding {n} messages at once can never receive anything

**Triggers:** `maxConcurrentMessages` of 0 or less.

```java
@SqsListener(value = "orders", maxConcurrentMessages = "0")
void onOrder(String payload) {}
```
Fixed:
```java
@SqsListener(value = "orders", maxConcurrentMessages = "10")
void onOrder(String payload) {}
```

#### `sqs.listener.max-messages-per-poll-above-limit`
ERROR · `AmazonSqsListener`
> Amazon SQS returns at most 10 messages from one poll, and this asks for {n}

**Triggers:** `maxMessagesPerPoll` above 10.

```java
@SqsListener(value = "orders", maxMessagesPerPoll = "20")
void onOrder(String payload) {}
```
Fixed:
```java
@SqsListener(value = "orders", maxMessagesPerPoll = "10")
void onOrder(String payload) {}
```

#### `sqs.listener.max-messages-per-poll-above-concurrency`
ERROR · `AmazonSqsListener`
> This polls for {perPoll} messages while holding only {concurrency} at once, which Spring Cloud AWS refuses to build

**Triggers:** `maxMessagesPerPoll` above a positive `maxConcurrentMessages`, both resolved.

```java
@SqsListener(value = "orders", maxConcurrentMessages = "5", maxMessagesPerPoll = "10")
void onOrder(String payload) {}
```
Fixed:
```java
@SqsListener(value = "orders", maxConcurrentMessages = "20", maxMessagesPerPoll = "10")
void onOrder(String payload) {}
```

#### `sqs.listener.poll-timeout-above-limit`
ERROR · `AmazonSqsListener`
> Amazon SQS polls for at most 20 seconds, and this asks for {n}

**Triggers:** `pollTimeoutSeconds` above 20.

```java
@SqsListener(value = "orders", pollTimeoutSeconds = "30")
void onOrder(String payload) {}
```
Fixed:
```java
@SqsListener(value = "orders", pollTimeoutSeconds = "20")
void onOrder(String payload) {}
```

#### `sqs.listener.message-visibility-above-limit`
ERROR · `AmazonSqsListener`
> Amazon SQS hides a message for at most 43200 seconds - twelve hours - and this asks for {n}

**Triggers:** `messageVisibilitySeconds` above 43200.

```java
@SqsListener(value = "orders", messageVisibilitySeconds = "50000")
void onOrder(String payload) {}
```
Fixed:
```java
@SqsListener(value = "orders", messageVisibilitySeconds = "43200")
void onOrder(String payload) {}
```

#### `sqs.listener.unknown-acknowledgement-mode`
ERROR · `AmazonSqsListener`
> {shown} is not an acknowledgement mode. Spring Cloud AWS accepts ON_SUCCESS, ALWAYS, MANUAL.

**Triggers:** an `@SqsListener` whose `acknowledgementMode` is not one Spring Cloud AWS knows.

```java
@SqsListener(value = "orders", acknowledgementMode = "SOMETIMES")
void onOrder(String payload) {}
```
Fixed:
```java
@SqsListener(value = "orders", acknowledgementMode = "ALWAYS")
void onOrder(String payload) {}
```

#### `sqs.listener.class-without-handlers`
ERROR · `AmazonSqsListener`
> '{class}' subscribes to a queue but declares no @SqsHandler method, so the application will not start

**Triggers:** a class-level `@SqsListener` and no `@SqsHandler` method.

```java
@SqsListener("orders")
class OrderListener {
    void handle(String payload) {}
}
```
Fixed:
```java
@SqsListener("orders")
class OrderListener {
    @SqsHandler
    void handle(String payload) {}
}
```

#### `sqs.handler.duplicate-default`
ERROR · `AmazonSqsListener`
> '{class}' declares more than one default @SqsHandler, and Spring Cloud AWS accepts only one

**Triggers:** a listener class with several `@SqsHandler(isDefault = true)`; every one but the first is reported.

```java
@SqsListener("orders")
class OrderListener {
    @SqsHandler(isDefault = true)
    void first(String payload) {}

    @SqsHandler(isDefault = true)
    void second(Integer payload) {}
}
```
Fixed:
```java
@SqsListener("orders")
class OrderListener {
    @SqsHandler(isDefault = true)
    void first(String payload) {}

    @SqsHandler
    void second(Integer payload) {}
}
```

#### `sqs.handler.without-listener`
ERROR · `AmazonSqsListener`
> This handler belongs to no subscription: its class declares no @SqsListener, so nothing reaches it

**Triggers:** an `@SqsHandler` in a class with no class-level `@SqsListener`.

```java
class OrderListener {
    @SqsHandler
    void handle(String payload) {}
}
```
Fixed:
```java
@SqsListener("orders")
class OrderListener {
    @SqsHandler
    void handle(String payload) {}
}
```

#### `sqs.fifo.attribute-on-standard-queue`
ERROR · `AmazonSqsSend`
> Amazon SQS accepts messageDeduplicationId only on a FIFO queue, and '{queue}' is not one - its name would have to end .fifo

**Triggers:** the one-argument `send(lambda)` on an `SqsTemplate`, `SqsOperations` or `SqsAsyncOperations`, with a
`queue` without `.fifo` and `messageDeduplicationId`. `messageGroupId` is fine: on a standard queue it turns on
[fair queues](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-fair-queues.html).

```java
class Sender {
    private SqsTemplate sqs;
    void send(String order) { sqs.send(to -> to.queue("orders").payload(order).messageDeduplicationId("id")); }
}
```
```kotlin
class Sender(private val sqs: SqsTemplate) {
    fun send(order: String) {
        sqs.send<String> { to -> to.queue("orders").payload(order).messageDeduplicationId("id") }
    }
}
```
Fixed:
```java
class Sender {
    private SqsTemplate sqs;
    void send(String order) { sqs.send(to -> to.queue("orders").payload(order)); }
}
```

#### `sqs.fifo.missing-message-group-id`
WARNING · `AmazonSqsSend`
> '{queue}' is a FIFO queue, and this send sets no message group id. SqsTemplate then gives every message a random one, so their order is lost. Set one with messageGroupId, unless it is already being set through a header.

**Triggers:** a send through an SQS template to a `.fifo` queue with no `messageGroupId`.

```java
class Sender {
    private SqsTemplate sqs;
    void send(String order) { sqs.send(to -> to.queue("orders.fifo").payload(order)); }
}
```
Fixed:
```java
class Sender {
    private SqsTemplate sqs;
    void send(String order) { sqs.send(to -> to.queue("orders.fifo").payload(order).messageGroupId("g")); }
}
```

### Spring · STOMP

These rules are `kurkikr`'s own: the plugin has none for
STOMP. They follow the [Spring Framework reference](https://docs.spring.io/spring-framework/reference/web/websocket/stomp/handle-annotations.html),
and what Spring does was read in the sources of Spring Framework 7.0.

Inspections `StompMapping` (`@MessageMapping`, `@SubscribeMapping` and their methods), `StompSend` (where messages and
replies go) and `StompBroker` (the `MessageBrokerRegistry`).

**Only a project whose `MessageBrokerRegistry` configuration is found is judged**, module by module. Without one, for
example when it is in XML or in a library, a `@MessageMapping` may be RSocket's, and every rule here is silent. `asyncapi_diagnostics` then
says how many endpoints were not checked. The examples assume `enableSimpleBroker("/topic", "/queue")` and `setApplicationDestinationPrefixes("/app")`.

#### `stomp.mapping.outside-controller`
ERROR · `StompMapping`
> '{class}' is not a @Controller, and Spring looks for @{annotation} methods only in those. This one is never called.

**Triggers:** `@MessageMapping` or `@SubscribeMapping` in a `@Component`, `@Service`, `@Repository` or `@Configuration`. A class with none of these may get `@Controller` from an annotation of its own or a subclass, and is not reported.
```java
@Service
class Orders {
    @MessageMapping("/orders") void onOrder(String payload) {}
}
```
Fixed:
```java
@Controller
class Orders {
    @MessageMapping("/orders") void onOrder(String payload) {}
}
```

#### `stomp.mapping.duplicate`
ERROR · `StompMapping`
> {who} already has the mapping {shown}, so the application does not start: "Ambiguous mapping found".

**Triggers:** two methods in the controllers of one module with the same annotation and the same destinations. A class with `@Profile` or `@Conditional...` is not counted.
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    @MessageMapping("/orders") void onOrder(String payload) {}
    @MessageMapping("orders") void onOther(Order order) {}
}
```
Fixed:
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    @MessageMapping("/orders") void onOrder(String payload) {}
    @MessageMapping("/others") void onOther(Order order) {}
}
```

#### `stomp.mapping.subscribe-ignored`
WARNING · `StompMapping`
> {who} has both @MessageMapping and @SubscribeMapping. Spring registers only the first of them, so a subscription never calls this method. Use two methods.

**Triggers:** a method with both `@MessageMapping` and `@SubscribeMapping`.
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    @MessageMapping("/orders") @SubscribeMapping("/orders") void onOrder(String payload) {}
}
```
Fixed:
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    @MessageMapping("/orders") void onOrder(String payload) {}
}
```

#### `stomp.mapping.includes-prefix`
WARNING · `StompMapping`
> This mapping, '{mapping}', begins with the application prefix. Spring removes that prefix before it looks for a method, so clients reach this one only at '{destination}'. Write it without the prefix.

**Triggers:** a mapping that begins with the application prefix; or a `@SubscribeMapping` that begins with a broker prefix, whose subscriptions go to the broker and not to the method. A `@MessageMapping("/queue/orders")` for clients that send to `/app/queue/orders` works and is not reported.
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    @MessageMapping("/app/orders") void onOrder(String payload) {}
}
```
Fixed:
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    @MessageMapping("/orders") void onOrder(String payload) {}
}
```

#### `stomp.destination-variable.unknown`
ERROR · `StompMapping`
> {who} reads the destination variable '{name}', but its mapping '{mapping}' has only {variables}. Every message fails with "Missing path template variable '{name}'".

**Triggers:** a `@DestinationVariable` whose name is in no `{variable}` of the class's and the method's mapping. One that may be absent (`Optional`, `@Nullable`, Kotlin's `?`) is not reported.
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    @MessageMapping("/orders/{id}") void onOrder(@DestinationVariable String orderId) {}
}
```
Fixed:
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    @MessageMapping("/orders/{id}") void onOrder(@DestinationVariable("id") String orderId) {}
}
```

#### `stomp.reply.void-method`
ERROR · `StompMapping`
> This @{annotation} can never send anything: {who} returns nothing.

**Triggers:** `@SendTo` or `@SendToUser` on a mapped method that returns nothing.
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    @MessageMapping("/orders") @SendTo("/topic/orders") void onOrder(String payload) {}
}
```
Fixed:
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    @MessageMapping("/orders") @SendTo("/topic/orders") String onOrder(String payload) { return payload; }
}
```

#### `stomp.send.unhandled-destination`
ERROR · `StompSend`
> {what} is sent to {shown}, and nobody receives it. The broker handles only destinations that begin with {prefixes}.

**Triggers:** a `convertAndSend`, a `convertAndSendToUser`, a `@SendTo` or a `@SendToUser` whose destination begins with none of the broker's prefixes; also a returned value without an annotation, which goes to `/topic` and the mapping. Under the user prefix, `/user/{name}/queue/x`, the part after the name counts. Silent when the broker has no prefixes, or one that does not resolve.
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    void send(Order order) { template.convertAndSend("/orders", order); }
}
```
Fixed:
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    void send(Order order) { template.convertAndSend("/topic/orders", order); }
}
```

#### `stomp.send.user-prefix-repeated`
ERROR · `StompSend`
> {what} is sent to a user at {shown}, and Spring adds the user prefix by itself, so no client gets it. Write '{destination}'; clients subscribe to it with the prefix.

**Triggers:** the destination of a `convertAndSendToUser` or `@SendToUser` begins with the user prefix.
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    void send(Order order) { template.convertAndSendToUser("bob", "/user/queue/orders", order); }
}
```
Fixed:
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    void send(Order order) { template.convertAndSendToUser("bob", "/queue/orders", order); }
}
```

#### `stomp.send.no-destination`
ERROR · `StompSend`
> This send names no destination, and nothing in the project gives the template a default one, so it fails with "No 'defaultDestination' configured".

**Triggers:** `convertAndSend(payload)` on a `SimpMessagingTemplate`, when no code in the project calls `setDefaultDestination`.
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    void send(Order order) { template.convertAndSend(order); }
}
```
Fixed:
```java
@Controller
class Orders {
    private SimpMessagingTemplate template;
    void send(Order order) { template.convertAndSend("/topic/orders", order); }
}
```

#### `stomp.broker.prefix-overlap`
WARNING · `StompBroker`
> The broker prefix {shown} and the application prefix '{prefix}' overlap, so a message that a client sends there goes both to @MessageMapping methods and, unprocessed, to every subscriber. Give them separate prefixes.

**Triggers:** a prefix of `enableSimpleBroker` or `enableStompBrokerRelay` that covers, or is covered by, the application prefix or the user prefix.
```java
registry.setApplicationDestinationPrefixes("/app");
registry.enableSimpleBroker("/topic", "/app");
```
Fixed:
```java
registry.setApplicationDestinationPrefixes("/app");
registry.enableSimpleBroker("/topic", "/queue");
```

## Every protocol

These rules are `kurkikr`'s own; the plugin has none of them. The id starts with the protocol: `kafka.listener.self-loop`,
`nats.listener.self-loop`. All are a `WARNING`.

### Listener loops


#### `<protocol>.listener.self-loop`
WARNING · `SelfLoop`
> {who} sends to '{destination}' by {how}, which it also listens to. It receives its own message and sends it again, so one message is processed without end unless a condition in the code stops it.

**Triggers:** a listener whose reply, whose send in the body, or whose send further down the call chain goes to a
destination it listens to. One finding per listener. Wildcards are matched as the broker does: NATS `*` and `>`, MQTT
`+` and `#`, Redis patterns, the binding key of a RabbitMQ topic exchange (FastStream), Spring's `topicPattern` and
FastStream's `pattern=`.
```java
@KafkaListener(topics = "partner.sync")
void onMessage(String payload) {
    kafkaTemplate.send("partner.sync", payload);
}
```
```python
@nats.subscriber("partner.stock.*")
@nats.publisher("partner.stock.levels")
async def on_message(body: dict) -> dict: ...
```
Fixed:
```java
@KafkaListener(topics = "partner.sync")
void onMessage(String payload) {
    kafkaTemplate.send("partner.sync.done", payload);
}
```

**Not reported:** a name that does not resolve; a hop that was only inferred through an interface; two different
FastStream broker objects, because a bridge between clusters may keep the name; two listeners that feed each other;
`template.receive()`, which reads once; STOMP and SNS. A Spring RabbitMQ send to an exchange is not followed through its
bindings, so only a send to the queue's own name is found. A condition that ends the loop cannot be seen, which is why
this is a warning.

### Routers and brokers that nothing starts

FastStream only: Kafka, RabbitMQ, MQTT, NATS
and Redis.

#### `<protocol>.router.not-included`
WARNING · `FastStreamLifecycle`
> No broker includes this {class}, so FastStream never starts what is declared on it. Its subscribers never receive a message, and nothing reports that.

For a router from `faststream.<broker>.fastapi`: "No application includes this {class}, so the broker inside it is never
started."

**Triggers:** a module-level router with something declared on it, that no code hands to anything.
```python
router = KafkaRouter()

@router.subscriber("orders")
async def on_order(body: str): ...
```
Fixed:
```python
broker.include_router(router)
```

#### `<protocol>.broker.not-started`
WARNING · `FastStreamLifecycle`
> Nothing starts this {class}: no application is given it, and nothing calls its start(). Publishing through it fails, because it is not connected.

**Triggers:** a module-level broker that is used, that no code hands to anything or starts.
```python
app = FastStream(broker)
legacy = KafkaBroker("old:9092")

async def send():
    await legacy.publish("body", "orders")  # IncorrectState: please connect broker first
```
Fixed:
```python
app = FastStream(broker, legacy)
```

**When both stay silent:** code can start a broker in many ways, so any use other than declaring, publishing, including
into it and stopping counts as one that may start it: `start()`, `connect()`, `async with`, an argument, a list, a
`return`. So does a use of the same name that cannot be followed, such as `module.router` or a parameter called `router`.
A project with no `FastStream`, `AsgiFastStream`, `FastAPI` or `start()` is taken for a library, whose users include its
routers. When an unincluded router includes others, only the outer one is reported.

### Manual acknowledgement

Spring only: Kafka, SQS, Pulsar and RabbitMQ.

#### `<protocol>.listener.manual-ack-without-parameter`
WARNING · `KafkaListener`, `AmazonSqsListener`, `PulsarListener` or `RabbitListener`
> Acknowledgement is manual here ({where it is set}), but {who} takes no Acknowledgement, so it cannot acknowledge anything. The messages are never deleted from the queue, so each is delivered again when its visibility timeout ends.

The last sentence is SQS's. Kafka: the offsets are never committed, so the group reads the same records again after a
restart or a rebalance. Pulsar: the messages stay in the subscription's backlog. RabbitMQ: they stay
unacknowledged, so the broker stops sending at the prefetch limit and delivers them again after a reconnect. There the
parameter to take is a `Channel`.

**Triggers:** a listener method, or a `@KafkaHandler`, `@SqsHandler` or `@RabbitHandler` method, whose mode is manual and that takes nothing
to acknowledge with. The mode is looked for in this order:

1. The annotation: `acknowledgementMode` on `@SqsListener`, `ackMode` on `@PulsarListener` and
   `@RabbitListener`.
2. The `@Bean` method of the container factory it names, or of the default one: `setAckMode(...)`, Kotlin's
   `ackMode = ...`, `acknowledgementMode(...)` for SQS, or `setAcknowledgeMode(...)` for RabbitMQ.
3. `spring.kafka.listener.ack-mode`, or `spring.rabbitmq.listener.simple.acknowledge-mode` (`direct` for a direct
   container), in the default profile, when Spring Boot makes the factory or its configurer
   is applied to it.
```java
@SqsListener(value = "orders", acknowledgementMode = "MANUAL")
void onOrder(String payload) {}
```
Fixed:
```java
@SqsListener(value = "orders", acknowledgementMode = "MANUAL")
void onOrder(String payload, Acknowledgement acknowledgement) {
    acknowledgement.acknowledge();
}
```

**Not reported:** a method that takes a `Consumer`, or (Kafka and SQS) a `Message`, `MessageHeaders` or the
acknowledgement header, because it can acknowledge through them; a Kafka or RabbitMQ method that is `suspend` or returns a `Mono` or a
`Future`, which the framework acknowledges; a transactional Kafka container; a mode that is a placeholder; a factory that
is not found or is set up elsewhere. A parameter that is there but never used is not noticed.

## FastStream


A call is checked when its receiver is a module-level broker or router, followed through imports. `RabbitQueue`,
`RabbitExchange` and `StreamSub` are checked where they are constructed, and so are `MQTTRoute`, `NatsRoute`,
`MQTTPublisher` and `NatsPublisher`. Publisher objects (`pub = broker.publisher(...)`) are checked where declared; for
MQTT and NATS, the topic or subject `pub.publish(message, ...)` overrides it with is checked too, as written. An empty
one there means the publisher's own and is not reported.

A channel is checked as FastStream subscribes or publishes it. A subscriber's or publisher's channel on a router gets
the router's `prefix=`, after any prefix the router is included with (`broker.include_router(router, prefix=...)`).
A `RabbitQueue` gets the prefix of each router it is subscribed or published on, and a route or a publisher object in
a router's `handlers=` gets that router's prefix. `broker.publish(...)` sends where it says, with no prefix. A
FastAPI router's `prefix=` is an HTTP path and prefixes no channel. A channel on a router whose prefix is not a
literal or a module-level constant, or that is included with different prefixes, is not checked.

### FastStream · Apache Kafka

Inspection `FastStreamKafka` ("Problems with a FastStream Kafka subscriber or publisher"). The examples assume:

<!-- preamble -->
```python
from faststream.kafka import KafkaBroker

kafka = KafkaBroker()
```

#### `kafka.listener.no-destination`
ERROR · `FastStreamKafka`
> This subscriber names no topic: pass topics, pattern= or partitions=. FastStream refuses it at startup ("You should provide either `topics` or `partitions` or `pattern`").

**Triggers:** `subscriber(...)` with no positional topic, no `pattern=` and no `partitions=`.

```python
@kafka.subscriber(group_id="shop")
async def on_order(body: str): ...
```
Fixed:
```python
@kafka.subscriber("orders", group_id="shop")
async def on_order(body: str): ...
```

#### `kafka.listener.multiple-destination-kinds`
ERROR · `FastStreamKafka`
> A subscriber takes only one of topics, pattern= or partitions=, and this one declares more than one ({kinds}). FastStream refuses this at startup - keep the one your topic is actually named by and delete the rest.

**Triggers:** a Kafka `subscriber(...)` with two or more of topics, `pattern=` and `partitions=`.

```python
@kafka.subscriber("orders", pattern="orders-.*")
async def on_order(body: str): ...
```
Fixed:
```python
@kafka.subscriber(pattern="orders-.*")
async def on_order(body: str): ...
```

#### `kafka.topic.name-invalid`
ERROR · `FastStreamKafka`
> '{name}' is not a topic name Apache Kafka accepts: at most 249 ASCII letters, digits, '.', '_' or '-', and never the literal name '.' or '..'

**Triggers:** an invalid literal or constant topic in `subscriber`, `publisher` or `publish`, the empty string
included, after the router's prefix: `KafkaRouter(prefix="shop.")` with `subscriber("")` subscribes to `shop.`, which
is valid.

```python
@kafka.subscriber("broken orders")
async def on_order(body: str): ...
```
```python
invoices = kafka.publisher("broken/invoices")
```
```python
async def send():
    await kafka.publish("body", "..")
```
```python
from faststream.kafka import KafkaRouter

router = KafkaRouter(prefix="my shop.")

@router.subscriber("orders")  # 'my shop.orders'
async def on_order(body: str): ...
```
Fixed:
```python
async def send():
    await kafka.publish("body", "orders.ok_1-a")
```

### FastStream · RabbitMQ

Inspection `FastStreamRabbit` ("Problems with a FastStream RabbitMQ queue, exchange, subscriber or publisher"). The
examples assume:

<!-- preamble -->
```python
from faststream.rabbit import ExchangeType, QueueType, RabbitBroker, RabbitExchange, RabbitQueue

rabbit = RabbitBroker()
```

#### `amqp.queue.name-reserved`
ERROR · `FastStreamRabbit`
> Queue '{name}' starts with 'amq.', which RabbitMQ reserves for itself: declaring it fails with ACCESS_REFUSED. Choose another name, or pass declare=False to use a queue that already exists.

**Triggers:** `RabbitQueue("amq...")` without `declare=False` or `passive=True`. A queue subscribed or published on a
router is checked with the router's prefix in front, as FastStream declares it: on `RabbitRouter(prefix="app.")`,
`RabbitQueue("amq.mine")` is `app.amq.mine`, which is not reserved.

```python
queue = RabbitQueue("amq.mine")
```
Fixed:
```python
queue = RabbitQueue("amq.mine", declare=False)
```

#### `amqp.exchange.name-reserved`
ERROR · `FastStreamRabbit`
> Exchange '{name}' starts with 'amq.', which RabbitMQ reserves for its own exchanges: declaring it fails with ACCESS_REFUSED. Choose another name, or pass declare=False to use an exchange that already exists.

**Triggers:** `RabbitExchange("amq...")` without `declare=False` or `passive=True`, other than `amq.direct`,
`amq.fanout`, `amq.topic`, `amq.headers`, `amq.match`, `amq.rabbitmq.trace`.

```python
events = RabbitExchange("amq.mine")
```
Fixed:
```python
events = RabbitExchange("amq.topic")
```

#### `amqp.name.too-long`
ERROR · `FastStreamRabbit`
> This name is {bytes} bytes long; AMQP carries queue names, exchange names and routing keys as short strings of at most 255 bytes, so RabbitMQ refuses it.

**Triggers:** a queue name, queue `routing_key` or exchange name over 255 bytes in `RabbitQueue` or `RabbitExchange`.
A queue's name and routing key count the prefix of each router it is used on.

```python
queue = RabbitQueue("a…a")  # 256 bytes
```
Fixed:
```python
queue = RabbitQueue("orders")
```

#### `amqp.queue.durable-required`
ERROR · `FastStreamRabbit`
> A {kind} queue is always durable: FastStream refuses durable=False for it at startup (SetupError). Remove durable=False, or use a classic queue.

`{kind}` is `quorum` or `stream`.

**Triggers:** `queue_type=QueueType.QUORUM` or `STREAM` with `durable=False`, both as keywords.

```python
jobs = RabbitQueue("jobs", queue_type=QueueType.QUORUM, durable=False)
```
Fixed:
```python
jobs = RabbitQueue("jobs", queue_type=QueueType.QUORUM, durable=True)
```

#### `amqp.exchange.routing-key-without-binding`
WARNING · `FastStreamRabbit`
> This routing key binds the exchange to another exchange, and there is none: pass bind_to=, or remove routing_key. FastStream warns about this and ignores the key.

**Triggers:** `RabbitExchange(..., routing_key=...)` without `bind_to=`.

```python
events = RabbitExchange("events", routing_key="orders.*")
```
Fixed:
```python
events = RabbitExchange("events")
```

#### `amqp.binding.routing-key-ignored`
WARNING · `FastStreamRabbit`
> A {kind} exchange does not route by key, so RabbitMQ ignores this routing key. Remove it, or use a direct or topic exchange if the key should select queues.

`{kind}` is `fanout` or `headers`.

**Triggers:** a routing key sent to, or bound on, a `FANOUT` or `HEADERS` exchange: `routing_key=` on `publisher` or
`publish`, or the queue's `routing_key` on `subscriber`.

```python
audit = RabbitExchange("audit", type=ExchangeType.FANOUT)

async def send():
    await rabbit.publish("body", exchange=audit, routing_key="orders")
```
Fixed:
```python
audit = RabbitExchange("audit", type=ExchangeType.FANOUT)

async def send():
    await rabbit.publish("body", exchange=audit)
```

### FastStream · MQTT

Inspection `FastStreamMqtt` ("Problems with a FastStream MQTT topic, subscriber or publisher"). The examples assume:

<!-- preamble -->
```python
from faststream.mqtt import MQTTBroker

mqtt = MQTTBroker()
```

A subscription's filter and a publisher's topic are checked with the router's prefix in front; see
[FastStream](#faststream).

#### `mqtt.topic.empty`
ERROR · `FastStreamMqtt`
> An MQTT topic must be at least one character long: the broker refuses an empty one.

**Triggers:** an empty topic in `subscriber`, `publisher`, `publish`, `MQTTRoute` or `MQTTPublisher`, after the
router's prefix. `pub.publish(body, "")` is not reported: it sends to the publisher's own topic.

```python
@mqtt.subscriber("")
async def on_message(body: str): ...
```
Fixed:
```python
@mqtt.subscriber("sensors/temp")
async def on_message(body: str): ...
```

#### `mqtt.topic.too-long`
ERROR · `FastStreamMqtt`
> This topic is {bytes} bytes long; MQTT carries topics as UTF-8 strings of at most 65535 bytes.

**Triggers:** a topic over 65535 bytes.

```python
report = mqtt.publisher("a…a")  # 65536 bytes
```
Fixed:
```python
report = mqtt.publisher("sensors/report")
```

#### `mqtt.topic.wildcard-not-whole-level`
ERROR · `FastStreamMqtt`
> Level '{level}' of '{topic}' mixes a wildcard with other characters. '+' and '#' must each be a whole level - 'sensors/+/temp', 'sensors/#' - or the broker rejects the subscription.

**Triggers:** a subscription level that holds `+` or `#` and anything else, in `subscriber` or `MQTTRoute`.

```python
@mqtt.subscriber("sensors/temp+")
async def on_message(body: str): ...
```
```python
from faststream.mqtt import MQTTRoute, MQTTRouter

async def on_message(body: str): ...

router = MQTTRouter(prefix="line/", handlers=[MQTTRoute(on_message, "sensors/temp+")])
```
Fixed:
```python
@mqtt.subscriber("sensors/+")
async def on_message(body: str): ...
```

#### `mqtt.topic.multi-level-wildcard-not-last`
ERROR · `FastStreamMqtt`
> '#' matches every remaining level, so it must be the last level of '{topic}'; the broker rejects the subscription otherwise.

**Triggers:** `#` before the last level of a subscription, the router's prefix included.

```python
@mqtt.subscriber("sensors/#/temp")
async def on_message(body: str): ...
```
```python
from faststream.mqtt import MQTTRouter

router = MQTTRouter(prefix="plant/#/")

@router.subscriber("temp")  # 'plant/#/temp'
async def on_message(body: str): ...
```
Fixed:
```python
@mqtt.subscriber("sensors/#")
async def on_message(body: str): ...
```

#### `mqtt.topic.parameter-not-whole-level`
ERROR · `FastStreamMqtt`
> Path parameter in level '{level}' of '{topic}' shares the level with other text. FastStream subscribes a parameter as '+', so it must be a whole level, and raises SetupError at startup otherwise.

**Triggers:** a subscription level with `{` that is not exactly `{identifier}`.

```python
@mqtt.subscriber("sensors/room-{id}")
async def on_message(body: str): ...
```
Fixed:
```python
@mqtt.subscriber("sensors/{id}")
async def on_message(body: str): ...
```

#### `mqtt.topic.wildcard-in-name`
ERROR · `FastStreamMqtt`
> '{topic}' contains a wildcard. Wildcards belong in subscription filters only: a message must be published to one concrete topic, and the broker disconnects a client that publishes to a filter.

**Triggers:** `+` or `#` in a `publisher`, `publish` or `MQTTPublisher` topic, or in the topic `pub.publish(...)`
sends to.

```python
async def send():
    await mqtt.publish("body", "sensors/#")
```
```python
from faststream.mqtt import MQTTPublisher

alerts = MQTTPublisher("alerts/#")
```
```python
readings = mqtt.publisher("sensors/temp")

async def send():
    await readings.publish("body", "sensors/+")
```
Fixed:
```python
async def send():
    await mqtt.publish("body", "sensors/temp")
```

#### `mqtt.share.group-invalid`
ERROR · `FastStreamMqtt`
> Shared subscription group '{group}' contains '/', '+' or '#', which MQTT forbids in a share name: the broker rejects $share/{group}/... .

**Triggers:** an MQTT `shared=` group name that holds `/`, `+` or `#`.

```python
@mqtt.subscriber("sensors/temp", shared="a/b")
async def on_message(body: str): ...
```
Fixed:
```python
@mqtt.subscriber("sensors/temp", shared="workers")
async def on_message(body: str): ...
```

#### `mqtt.headers.mqtt5-required`
ERROR · `FastStreamMqtt`
> This broker connects with MQTT 3.1.1, which has no user properties: FastStream refuses to publish headers. Use version="5.0", or drop the headers.

**Triggers:** `headers=` on `publisher` or `publish` of a broker declared with a `version` starting with `3`.

```python
legacy = MQTTBroker(version="3.1.1")

async def send():
    await legacy.publish("body", "sensors/temp", headers={"trace": "1"})
```
Fixed:
```python
legacy = MQTTBroker(version="5.0")

async def send():
    await legacy.publish("body", "sensors/temp", headers={"trace": "1"})
```

### FastStream · NATS

Inspection `FastStreamNats` ("Problems with a FastStream NATS subject, subscriber or publisher"). The examples assume:

<!-- preamble -->
```python
from faststream.nats import NatsBroker

nats = NatsBroker()
```

A subject is checked with the router's prefix in front; see [FastStream](#faststream).

#### `nats.subject.empty`
ERROR · `FastStreamNats`
> A NATS subject must have at least one token: nats-py refuses to publish to an empty subject, and FastStream refuses a subscriber with neither a subject nor a consumer config.

**Triggers:** an empty subject in `subscriber`, `publisher`, `publish`, `NatsRoute` or `NatsPublisher`, with or without
`config=`. On a router with a prefix the subject is the prefix alone, which `nats.subject.empty-token` reports.
`pub.publish(body, subject="")` is not reported: it sends to the publisher's own subject.

```python
@nats.subscriber("")
async def on_message(body: str): ...
```
Fixed:
```python
@nats.subscriber("orders.created")
async def on_message(body: str): ...
```

#### `nats.subject.whitespace`
ERROR · `FastStreamNats`
> '{subject}' contains whitespace. The NATS protocol separates a command's arguments with whitespace, so a subject cannot hold any.

**Triggers:** whitespace in a subject.

```python
@nats.subscriber("orders created")
async def on_message(body: str): ...
```
Fixed:
```python
@nats.subscriber("orders.created")
async def on_message(body: str): ...
```

#### `nats.subject.empty-token`
ERROR · `FastStreamNats`
> '{subject}' has an empty token. Tokens are separated by single dots, with none at the start or the end: NATS rejects 'orders..created', '.orders' and 'orders.'.

**Triggers:** a leading, trailing or doubled dot, the router's prefix included.

```python
@nats.subscriber("orders..created")
async def on_message(body: str): ...
```
```python
from faststream.nats import NatsRouter

router = NatsRouter(prefix="warehouse.")

@router.subscriber("")  # 'warehouse.'
async def on_message(body: str): ...
```
Fixed:
```python
@nats.subscriber("orders.created")
async def on_message(body: str): ...
```

#### `nats.subject.full-wildcard-not-last`
ERROR · `FastStreamNats`
> '>' matches every remaining token, so it must be the last token of '{subject}'; NATS rejects the subscription otherwise.

**Triggers:** `>` before the last token of a subscription.

```python
@nats.subscriber("orders.>.created")
async def on_message(body: str): ...
```
Fixed:
```python
@nats.subscriber("orders.>")
async def on_message(body: str): ...
```

#### `nats.subject.wildcard-in-name`
ERROR · `FastStreamNats`
> '{subject}' contains a wildcard token. '*' and '>' belong in subscriptions only: a message is published to one concrete subject.

**Triggers:** a `*` or `>` token in a `publisher`, `publish` or `NatsPublisher` subject, or in the subject
`pub.publish(...)` sends to.

```python
async def send():
    await nats.publish("body", "orders.*")
```
```python
from faststream.nats import NatsPublisher

audit = NatsPublisher("audit.>")
```
Fixed:
```python
async def send():
    await nats.publish("body", "orders.created")
```

#### `nats.subscriber.pull-without-stream`
ERROR · `FastStreamNats`
> A JetStream pull subscriber needs stream=: FastStream raises SetupError at startup otherwise.

**Triggers:** `pull_sub=True` without `stream=`.

```python
@nats.subscriber("orders.created", pull_sub=True)
async def on_message(body: str): ...
```
Fixed:
```python
@nats.subscriber("orders.created", pull_sub=True, stream="orders")
async def on_message(body: str): ...
```

#### `nats.subscriber.options-conflict`
ERROR · `FastStreamNats`
> stream= and {other}= cannot be used together on one subscriber: FastStream raises SetupError at startup.

`{other}` is `kv_watch` or `obj_watch`.

**Triggers:** `stream=` together with `kv_watch=` or `obj_watch=`.

```python
@nats.subscriber("orders", stream="orders", kv_watch="bucket")
async def on_message(body: str): ...
```
Fixed:
```python
@nats.subscriber("orders", kv_watch="bucket")
async def on_message(body: str): ...
```

### FastStream · Redis

Inspection `FastStreamRedis` ("Problems with a FastStream Redis channel, list, stream or publisher"). The examples
assume:

<!-- preamble -->
```python
from faststream.redis import PubSub, RedisBroker, StreamSub

redis = RedisBroker()
```

#### `redis.destination.missing`
ERROR · `FastStreamRedis`
> Name a channel, a list= or a stream=: FastStream raises SetupError ("You have to specify channel, list or stream") otherwise.

**Triggers:** a Redis `subscriber` or `publisher` with no channel, `list=` or `stream=`. `publish` is not checked.

```python
@redis.subscriber()
async def on_message(body: str): ...
```
Fixed:
```python
@redis.subscriber("orders")
async def on_message(body: str): ...
```

#### `redis.destination.conflict`
ERROR · `FastStreamRedis`
> {kinds} cannot be used together: a Redis subscriber or publisher reads or writes one place, and FastStream raises SetupError at startup.

> {kinds} are both given, but a message goes to one place: FastStream publishes to the {first} and ignores {rest}.

`{kinds}` joins `channel`, `list=` and `stream=` with "and".

**Triggers:** a Redis subscriber or publisher with more than one of channel, `list=` and `stream=`; the second message is for `publish`.

```python
@redis.subscriber("orders", list="jobs")
async def on_message(body: str): ...
```
```python
async def send():
    await redis.publish("body", list="jobs", stream="log")
```
Fixed:
```python
@redis.subscriber(list="jobs")
async def on_message(body: str): ...
```

#### `redis.stream.group-without-consumer`
ERROR · `FastStreamRedis`
> A stream consumer group needs a consumer name: FastStream raises SetupError ("You should specify group and consumer both") without consumer=.

> A stream consumer name needs its consumer group: FastStream raises SetupError ("You should specify group and consumer both") without group=.

**Triggers:** `StreamSub` with `group=` or `consumer=` but not both.

```python
jobs = StreamSub("jobs", group="workers")
```
```python
logs = StreamSub("logs", consumer="one")
```
Fixed:
```python
jobs = StreamSub("jobs", group="workers", consumer="one")
```

#### `redis.channel.pattern-in-published`
ERROR · `FastStreamRedis`
> pattern=True means nothing where messages are published: Redis PUBLISH sends to one channel and matches no pattern. Pattern subscribers receive what is published to the channels their pattern matches.

> '{channel}' has a path parameter, which only a subscription fills in: FastStream publishes it as '*', and Redis PUBLISH sends to the channel literally called that.

**Triggers:** `publisher` or `publish` to a `PubSub(..., pattern=True)` or to a channel holding `{...}`, the router's
prefix included.

```python
events = redis.publisher(PubSub("orders.*", pattern=True))
```
```python
async def send():
    await redis.publish("body", "orders.{id}")
```
Fixed:
```python
events = redis.publisher("orders.created")
```
