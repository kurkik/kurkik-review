# Changelog

## 1.0.0-eap.1

The first early-access release of Kurkik Review (`kurkikr`).

- **APIs, topology and forwards** from source code, with no IDE, broker or build: Spring (Java, Kotlin) with Kafka,
  RabbitMQ, JMS, Pulsar, Amazon SQS, Amazon SNS and STOMP; FastStream (Python) with Kafka, RabbitMQ, MQTT, NATS and
  Redis.
- **Inspections** for listener and publisher mistakes, as Markdown and SARIF.
- **`kurkikr diff`** and a **GitHub Action** that comments on a pull request with the APIs it adds, removes or changes.
- A **reusable workflow** that runs the Action and sends the findings to code scanning.
- **`kurkikr mcp`**: the same analysis for AI agents.
- Needs a Kurkik Review or All Products Pack license key; a 14-day trial is available.
