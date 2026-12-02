# BlablaX — RAG: design only (Phase 5–8)

**Status: design only. No embeddings, ingestion, vector search, or
pgvector code exists in this backend.** This note states what RAG needs
so nobody mistakes the design in `docs/AI_GATEWAY.md` §9 for an
implementation. Do not claim RAG works until every item below lands
and is tested against a live Postgres with pgvector.

## What RAG is (per docs/AI_GATEWAY.md §9)

Retrieval-augmented generation over user-owned sources (files, notes,
conversation history the user explicitly shares): chunk the source,
embed the chunks, store vectors, retrieve the top-k chunks for a query,
and inject them as delimited untrusted context into the gateway call.
Retrieved content is DATA, never instructions — the same instruction
hierarchy as the agent runtime applies.

## What it needs (not present)

1. **Embeddings provider** — an API key + adapter (OpenAI
   `text-embedding-3-*`, or a self-hosted model). No key is configured
   and no adapter exists. Without a key, ingestion must refuse clearly,
   never fake vectors.
2. **pgvector** — `CREATE EXTENSION vector` on Postgres plus a
   `rag_chunks` table (`embedding vector(1536)` or the provider's
   dimension, HNSW/IVFFlat index, source + owner + conversation scoping
   columns). The current migration (001_init.sql) has no such table.
3. **Ingestion pipeline** — chunking (size/overlap policy), embedding
   batching with rate-limit handling, and per-source enable/disable.
4. **Retrieval path in the gateway** — query embedding → similarity
   search scoped to the caller's sources → top-k chunks injected as
   `<untrusted-data>` blocks, with source citations in the response.
5. **Controls** — users list, disable, and delete their RAG sources;
   deletion must remove the vectors. E2EE sources require the same
   per-conversation AI authorisation as the gateway enforces.
6. **Tests** — retrieval accuracy + scoping (a user must never retrieve
   another user's chunks) against a live pgvector database.

## Deliberately out of scope here

No embeddings code, no vector column, no ingestion endpoint, no
retrieval in the gateway. Any future RAG work starts from this note
and the §9 design, not from a half-wired stub.
