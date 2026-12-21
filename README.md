# Helpdesk AI Agent (n8n)

An n8n reference implementation of a customer support agent. It answers new helpdesk tickets from a knowledge base built out of previously resolved tickets, and hands anything risky to a human group.

Stack: n8n, OpenAI, Qdrant, Freshdesk, Supabase (Postgres).

## What it does

- Receives a webhook when a ticket is created and loads the full ticket.
- Classifies the ticket (type, automated message, legal or compliance topic) before any reply is written.
- Routes by rules. Automated messages, legal topics and accounts handled by a person never reach the agent.
- Runs a support agent that must search the knowledge base first and returns a structured result (`answer`, `if_human_needed`, `summary`).
- Sends the answer and resolves the ticket, or sends a short holding reply and assigns the ticket to the right human group.
- Logs every outcome for analytics.
- Rebuilds the knowledge base every week from resolved tickets.
- Logs failures and retries a failed run once.

## Architecture

```mermaid
flowchart TD
    A[Ticket created webhook] --> B[Get ticket]
    B --> C[Classify ticket]
    C --> D[Route ticket]
    D --> E{Needs a human now?}
    E -- yes --> H[Assign to human group]
    E -- no --> F[Load conversation history]
    F --> G[Support agent + knowledge base search]
    G --> I{Agent needs a human?}
    I -- yes --> J[Holding reply] --> H
    I -- no --> K[Send answer] --> L[Mark resolved] --> M[(Log outcome)]
    H --> N[(Log escalation)]
```

```mermaid
flowchart LR
    S[Weekly schedule] --> T[Tickets updated since last sync]
    T --> U[Keep resolved tickets with a real reply]
    U --> V[Build one document per ticket]
    V --> W[Delete old vectors for the ticket]
    W --> X[Chunk, embed, store in Qdrant]
    X --> Y[Save watermark]
```

## Workflows

| File | Purpose |
| --- | --- |
| `workflows/01-new-ticket-agent.json` | Webhook, classification, routing, agent, reply or hand off, logging |
| `workflows/02-knowledge-base-sync.json` | Weekly knowledge base refresh with a watermark and retry list |
| `workflows/03-error-handler.json` | Stores failures and retries a failed execution once |

## Design decisions

- **Rules before AI.** Cheap deterministic checks and a small classification step decide whether the agent should answer at all. The agent is never asked to decide whether a legal question is safe to answer.
- **Retrieval is mandatory.** The agent prompt requires a knowledge base search first, and the answer must come from what the search returns. No clear answer means a human takes over.
- **Structured output.** The agent returns JSON, so the workflow branches on a boolean instead of parsing prose.
- **Human hand off is a first class path.** Escalation sends a holding reply, assigns the ticket to a group and logs the reason.
- **Idempotent knowledge base sync.** Old vectors for a ticket are deleted before the new chunks are written, so reruns do not create duplicates. Tickets that fail to load are retried next run.
- **Observability.** Every ticket gets an outcome row, and failures are stored with the failing node.

## Setup

1. Create the tables with `sql/schema.sql`.
2. Create a Qdrant collection named `support_kb` (1536 dimensions for `text-embedding-3-small`, cosine).
3. Set the variables from `.env.example` in n8n. On n8n Cloud, where `$env` is not available, replace those expressions with fixed values.
4. Import the three workflows. Create credentials for OpenAI, Qdrant, Freshdesk (API key as basic auth, key as user, `X` as password) and Supabase, then attach them in each node.
5. In `Route Ticket`, fill in your helpdesk group ids and the ticket type mapping.
6. Run `02-knowledge-base-sync` once manually to build the first knowledge base. Set `03-error-handler` as the error workflow of the other two.
7. In the helpdesk, add an automation rule that calls the webhook of `01-new-ticket-agent` when a ticket is created, sending `ticket_id` in the body.

## Prompts

The prompts live in `prompts/` and are embedded in the workflows. Edit them to match your product and tone.

## Notes

- All names, ids and addresses in this repository are placeholders.
- Test with a sandbox helpdesk first. Start with the agent replying as an internal note until you trust the output.
- Node parameters can differ slightly between n8n versions. If a node shows a warning after import, open it and save once.

## License

MIT
