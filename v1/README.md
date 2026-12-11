# GALcredentials v1

Agent Passport / spending guard for AI agents on Gno.land.

Live on Onyx testnet:
https://onyx.testnets.gno.land/r/g1c6cxrg6h5uzhza9pant7nmn8qak023f2wznqls/galcredentials/v1

Realm path:
`gno.land/r/g1c6cxrg6h5uzhza9pant7nmn8qak023f2wznqls/galcredentials/v1`

## Why

Autonomous agents that can spend need more than a wallet key. Owners
need hard limits, visibility, and a kill switch — enforced on-chain,
not by trusting the agent's own code.

## What v1 adds over v0

- **Public audit log** — every spend decision (allowed, denied,
  needs-approval, approved, rejected) is recorded on-chain with agent,
  recipient, category, amount, reason, block height and time.
  Read it at `:audit` on the realm page, or via `GetAudit`/`AuditCount`.
- **Recipient allowlist** — switch a credential to allowlist-only and
  the agent can only spend to recipients the owner approved
  (`SetAllowlistOnly`, `SetRecipientAllowed`, `AuthorizeSpendTo`).
- **Per-category daily caps** — e.g. `api` 50/day, `compute` 2000/day,
  enforced on top of the overall daily limit (`SetCategoryLimit`).
- **Expiry + renewal** — passports expire (`MintWithExpiry`); the
  owner renews (`Renew`). Expired credentials cannot spend.
- **Live dashboard** — `Render` shows public stats (credentials,
  active count, lifetime authorized spend, pending approvals, audit
  entries), all credentials, recent audit entries, and a per-agent
  detail page with controls and audit trail.

Kept from v0: minting, per-transaction + daily limits, approval gate
for over-limit spends (re-checked at approve time, expires after 1000
blocks), suspend/reactivate/revoke kill switch, human-proof hash +
signature record, and the v0-compatible `AuthorizeSpend` seam.

Amounts are plain int64 units chosen by the owner; the realm
authorizes and accounts, it does not custody funds.

## Demo already executed on testnet

Minted a demo credential (per-tx 100, daily 1000, 30-day expiry),
enabled allowlist-only with one approved recipient, set an `api`
category cap of 50, then:

- spend 40 to the approved recipient `[api]` → `allowed`
- spend 10 to a non-allowlisted recipient → `denied`
  ("recipient not on allowlist")
- spend 500 `[compute]` → `needs_approval`, owner approved →
  counted, audit entry `approved`

All four decisions are visible in the realm's public audit log.

## Tests

7 tests covering mint + audited allowed spend, allowlist enforcement
(including non-owner rejection), category caps, expiry + renewal,
approval flow, kill switch, stats and Render. Run:

```sh
gno test -v .
gno lint .
```
