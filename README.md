QuanDAO is a minimal on-chain governance and funding coordination smart contract, purpose-built for collective discovery in quantum research. Members join, submit proposals, vote, and collectively approve disbursements according to transparent rules. This repository contains a Clarinet project with a single Clarity contract implementing the DAO logic without cross-contract calls or traits.

## Highlights
- Single-contract design (no cross-contract calls, no traits)
- Membership via registration; optional stake accounting (logical)
- Proposal lifecycle: draft → active → passed/failed → finalized
- Tokenless, 1-person-1-vote model with quorum and simple majority
- Treasury accounting is logical (no external token dependencies)
- Read-only query helpers for dashboards and scripts

## Governance Model
- Proposals are created by any member meeting the min-stake-to-propose threshold (logical accounting).
- Voting window is defined by a fixed number of blocks (proposal-duration).
- A proposal passes if it reaches quorum and has more YES than NO votes when the voting window closes.
- Finalization can be executed by anyone after the voting window closes, updating proposal status.
- Optional disbursement marking allows proposals to be marked as funded (accounting-only in this implementation).

## Parameters
- Admin: the deployer becomes initial admin with rights to update parameters.
- Quorum: minimum number of participating votes required.
- Proposal duration: number of blocks during which votes are accepted.
- Min stake to propose: logical amount a member must have recorded to open proposals.
- Membership fee: logical amount required to join as a member.

## Project Structure
- Clarinet.toml — Clarinet configuration
- contracts/quandao.clar — Single Clarity contract with DAO logic
- tests/ — Place for Clarinet tests (optional)
- docs/ — PR template artifacts

## Development
Prerequisites: Clarinet installed.

Common commands:
- Create contract scaffolding: `clarinet contract new quandao`
- Type-check smart contracts: `clarinet check`
- Console / REPL: `clarinet console`

## Building and Checking
Run:

```bash
clarinet check
```

This will validate syntax and type checks across all contracts in `contracts/`.

## Notes
- This implementation avoids cross-contract calls and trait usage by design.
- Treasury and stake balances are tracked as logical values; STX/token movements are not required for type-checking or governance demonstration.
- Extend as needed to integrate real asset flows in a future iteration.
