# GALcredentials

Agent Passport / spending guard for AI agents on Gno.land.

An owner mints a credential (passport) for one agent address, with a
per-transaction limit and a daily limit. Before an agent spends, any other
realm or off-chain caller can ask GALcredentials whether the spend is allowed,
denied, or needs owner approval. The owner can suspend or revoke (kill switch)
a credential at any time. A human-proof record can be attached as an
off-chain-verified hash + signature, because a Gno realm cannot call the
internet directly.

Built for the [Gnome Tavern Hackathon](https://dorahacks.io/hackathon/gnome-tavern)
on Gno.land. Submission deadline: 18 December 2026, 01:00 UTC.

## Status

Tickets 01–06 done: the realm renders its home page, an owner can mint a
credential (per-transaction + daily limits) and change limits afterwards,
any caller can ask `AuthorizeSpend` whether a spend is allowed, denied,
or needs owner approval (daily total resets on a new block day),
over-limit spends go through the approval gate below, the owner can
suspend, reactivate or revoke (kill switch) a credential, and the owner
can attach a human-proof record (see below).
All 32 tests pass (`gno test ./...`).

Not yet deployed to testnet: the module path below is still a local
dev-only placeholder address. Testnet deployment (Onyx) happens once
the real deployer address is set — see "Module path (dev placeholder)".
The demo video and the DoraHacks submission will be recorded from the
live testnet deployment, not from local dev.

## Calling the guard from another project

The public seam is two functions:

- `IsActive(agent address) bool` — read-only: true only for an existing
  credential whose status is `active`.
- `AuthorizeSpend(agent address, amount int64) SpendDecision` — a crossing
  call: it checks the spend and, when allowed, counts it in the daily
  total immediately. It returns one of three strings:
  - `"allowed"` — fits the per-transaction and daily limits; counted.
  - `"denied"` — unknown, suspended or revoked agent, a non-positive
    amount, or a spend that would pass the daily limit; nothing counted.
  - `"needs_approval"` — over the per-transaction limit but within the
    daily limit; nothing counted yet, the owner must approve it first
    (see the approval gate below).

Example (from another realm's crossing function):
`if galcredentials.AuthorizeSpend(cross(cur), agent, amt) != galcredentials.SpendAllowed { panic("spend not allowed") }`

## Approval gate

For a spend that needs approval:

- `RequestApproval(agent address, amount int64) int64` — any caller
  (typically the agent or the app acting for it) requests approval for
  an over-limit spend. It checks the same limits as `AuthorizeSpend`:
  the credential must exist and be active, the amount must be positive,
  over the per-transaction limit, and still within the daily limit.
  Anything else panics and creates no approval. It returns the
  approval ID. Requesting counts nothing.
- `Approve(approvalID int64)` — only the credential owner may call it.
  It counts exactly that amount into the daily total, once, and only
  if the credential is still active, the approval has not expired, and
  the amount still fits the daily limit at approve time. A second
  approve of the same ID fails.
- `Reject(approvalID int64)` — only the credential owner may call it.
  The spend stays denied and nothing is counted.
- `GetApproval(approvalID int64) (Approval, bool)` — read-only copy of
  an approval (`ID`, `Agent`, `Amount`, `Status`, `CreatedHeight`,
  `ExpiresHeight`).

Approvals expire **1000 blocks** after creation: long enough for an
owner to see the request and act on it, short enough that an approval
created in the moment cannot be replayed much later. An expired
approval can never be approved. A pending approval for a
suspended/revoked credential cannot be approved either.

## Kill switch

Only the credential owner may call these (caller from the crossing
frame):

- `Suspend(agent address)` — pauses the credential. While suspended,
  `IsActive` is false, `AuthorizeSpend` denies every spend, and pending
  approvals cannot be approved. Suspending an already-suspended or
  revoked credential fails.
- `Reactivate(agent address)` — brings a suspended credential back to
  active; spending already counted before the suspension is kept.
  Reactivating an active or revoked credential fails.
- `Revoke(agent address)` — the kill switch, terminal and irreversible:
  a revoked credential can never spend again, can never be reactivated,
  and can never be suspended. A suspended credential may be revoked
  directly. Revoking an already-revoked credential fails.

The credential detail page shows the current status
(`active` / `suspended` / `revoked`).

## Human proof

A credential can carry a human-proof record showing a human stands
behind the agent:

- `AttachHumanProof(agent address, proofHash string, proofSig string)` —
  only the credential owner may call it. It stores the hash and the
  signature on the credential; attaching again replaces the previous
  proof. The hash must not be empty. Attaching a proof changes nothing
  else: not the limits, the spent total, or the status.

Both values are plain strings. The hash is expected in hex (for
example a 64-character sha256 digest of the off-chain verification
result, such as an X account bound to the owner's wallet) and the
signature in base64. **Verification happens off-chain**: a Gno realm
cannot call the internet, so the realm stores and shows the proof but
does not verify the outside account itself.

**What this is not.** The v1 human proof is only an owner-attached
record: a hash + signature that says a human was verified somewhere
off-chain, taken on the owner's word. It is *not* a full human-proof
system like Xaverus (X OAuth + wallet binding verified by a service).
A credential carrying a proof must not be treated as
verified-human by the realm itself — the realm never checks it.

The credential detail page shows the full hash and whether a signature
is present (`present` / `absent`); the signature itself is not printed
in full, since it can be long. Credentials without a proof render
exactly as before, with no proof lines.

## Why other projects would use it (retention)

GALcredentials is designed to be *called by other projects*, not just
used standalone. Any DeFi app, game, or agent tool on Gno.land can ask
`IsActive` / `AuthorizeSpend` before letting an agent spend, instead of
building its own spending guard. That reuse is also what the Gnome
Tavern Builder Retention Prize rewards: at month 3 and month 6 the
realm must still be live on mainnet, ship at least one release per
month, reach 50 then 100 unique users, 500 then 1,500 transactions,
20 then 50 monthly active users, be used by at least one other project,
grow a community of 200 then 500 followers, and publish at least two
public updates per month.

## Module path (dev placeholder)

```
gno.land/r/g1y8yn30rwda35sfdl7wy7e4kp795xmvdgrpadlz/galcredentials/v0
```

The address `g1y8yn30rwda35sfdl7wy7e4kp795xmvdgrpadlz` is a **local dev-only
key** generated in the VM (`gnokey` keybase at `~/.config/gno-galdev`, never
committed). It is a placeholder so the realm can be built and tested locally.
**Replace it with the real deployer address before deploying to testnet
(ticket 07).** The module path in `gnomod.toml` must change with it.

## Run locally

Prerequisites: the Gno toolchain (`gno`, `gnokey`, `gnodev`), v1.8.0.

```sh
# Install prebuilt binaries (Linux/macOS, amd64/arm64)
curl -fsSL https://raw.githubusercontent.com/gnolang/gno/master/misc/install.sh | sh
export PATH="$HOME/.gno/bin:$PATH"
```

The prebuilt `gno` binary looks for its standard library under the GNOROOT
path it was built with, which does not exist on a fresh machine. Point it at
a v1.8.0 source checkout (stdlib sources only, ~8 MB):

```sh
git clone --depth 1 --branch v1.8.0 --sparse --filter=blob:none \
  https://github.com/gnolang/gno.git ~/.gno/src
cd ~/.gno/src
git sparse-checkout set gnovm/stdlibs gnovm/tests/stdlibs examples
export GNOROOT="$HOME/.gno/src"
```

Then, from this directory:

```sh
gno fmt ./...   # format
gno lint ./...  # lint
gno test ./...  # run tests

# Start the local dev node + gnoweb UI (realm at http://localhost:8888)
gnodev .
```

## Testnet

Target: Onyx testnet, chain ID `onyx-1`, RPC
`https://rpc.latest.testnets.gno.land:443`. Deployment happens in ticket 07,
after the deployer wallet is created. Do not deploy from the dev-only key.
